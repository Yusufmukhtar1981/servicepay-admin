import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../admin_api_configuration.dart';

typedef ReviewTokenReader = Future<String?> Function();

/// Moderation decisions accepted by
/// PATCH /admin/marketplace/products/:id/status.
enum ProductReviewDecision {
  approve('APPROVE_PRODUCT', 'Approve product', 'ACTIVE'),
  reject('REJECT_PRODUCT', 'Reject product', 'REJECTED'),
  requestBetterImage(
      'REQUEST_BETTER_IMAGE', 'Request better image', 'PENDING'),
  requestProductInformation('REQUEST_PRODUCT_INFORMATION',
      'Request product information', 'PENDING'),
  suspend('SUSPEND_PRODUCT', 'Suspend product', 'SUSPENDED');

  const ProductReviewDecision(this.wire, this.label, this.resultingStatus);
  final String wire;
  final String label;
  final String resultingStatus;

  /// Reject and both requests always need a written reason for the merchant.
  bool get alwaysRequiresReason =>
      this == reject ||
      this == requestBetterImage ||
      this == requestProductInformation;

  static ProductReviewDecision? fromWire(String? value) {
    for (final d in values) {
      if (d.wire == value) return d;
    }
    return null;
  }
}

/// Returns an error message, or null when the reason is acceptable.
String? validateReviewReason(String? raw, {required bool required}) {
  final length = (raw ?? '').trim().length;
  if (required && length < 10) return 'Enter at least 10 characters.';
  if (length > 500) return 'Use no more than 500 characters.';
  return null;
}

class ReviewImage {
  const ReviewImage({
    required this.url,
    this.publicId,
    this.width,
    this.height,
    this.bytes,
    this.format,
  });

  final String url;
  final String? publicId;
  final int? width;
  final int? height;
  final int? bytes;
  final String? format;

  bool get hasOriginalDimensions =>
      width != null && height != null && width! > 0 && height! > 0;
}

class ProductReview {
  const ProductReview({
    required this.decision,
    this.reason,
    this.reviewerId,
    this.reviewedAt,
    this.reviewedRevision,
  });

  final String decision;
  final String? reason;
  final String? reviewerId;
  final DateTime? reviewedAt;
  final int? reviewedRevision;

  static ProductReview? fromJson(dynamic json) {
    if (json is! Map) return null;
    final decision = '${json['decision'] ?? ''}'.trim();
    if (decision.isEmpty) return null;
    final reason = json['reason']?.toString().trim();
    return ProductReview(
      decision: decision,
      reason: reason == null || reason.isEmpty ? null : reason,
      reviewerId: json['reviewerId']?.toString(),
      reviewedAt: DateTime.tryParse('${json['reviewedAt'] ?? ''}'),
      reviewedRevision: _int(json['reviewedRevision']),
    );
  }
}

class ReviewProduct {
  const ReviewProduct({
    required this.id,
    required this.title,
    required this.status,
    required this.reviewRevision,
    required this.images,
    required this.raw,
    this.description,
    this.category,
    this.price,
    this.stock,
    this.review,
    this.business,
    this.merchantName,
    this.createdAt,
    this.updatedAt,
  });

  final String id;
  final String title;
  final String status;
  final int reviewRevision;
  final List<ReviewImage> images;
  final Map<String, dynamic> raw;
  final String? description;
  final String? category;
  final double? price;
  final String? stock;
  final ProductReview? review;

  /// Null when the API returned no business profile at all.
  final Map<String, dynamic>? business;
  final String? merchantName;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  factory ReviewProduct.fromJson(Map<String, dynamic> json) {
    String? text(dynamic v) {
      final s = v?.toString().trim();
      return s == null || s.isEmpty ? null : s;
    }

    final business = json['business'];
    final merchant = json['merchant'];
    final stockRaw =
        json['stock'] ?? json['quantity'] ?? json['availableStock'];
    return ReviewProduct(
      id: '${json['_id'] ?? json['id'] ?? ''}',
      title: text(json['title'] ?? json['name'] ?? json['productName']) ??
          'Untitled product',
      status: '${json['status'] ?? 'PENDING'}'.toUpperCase(),
      reviewRevision: _int(json['reviewRevision']) ?? 0,
      images: collectReviewImages(json),
      raw: json,
      description: text(json['description']),
      category: text(json['category']),
      price: double.tryParse(
          '${json['price'] ?? json['unitPrice'] ?? json['amount'] ?? ''}'),
      stock: stockRaw?.toString(),
      review: ProductReview.fromJson(json['review']),
      business: business is Map ? Map<String, dynamic>.from(business) : null,
      merchantName: merchant is Map
          ? text(merchant['storeName'] ??
              merchant['businessName'] ??
              merchant['name'])
          : text(json['merchantName'] ?? json['storeName']),
      createdAt: DateTime.tryParse('${json['createdAt'] ?? ''}'),
      updatedAt: DateTime.tryParse('${json['updatedAt'] ?? ''}'),
    );
  }
}

int? _int(dynamic v) => v == null ? null : int.tryParse('$v'.split('.').first);

/// Ordered, de-duplicated product images. Details enrich by URL only.
List<ReviewImage> collectReviewImages(Map<String, dynamic> json) {
  final details = <String, Map>{};
  final rawDetails = json['imageDetails'];
  if (rawDetails is List) {
    for (final d in rawDetails.whereType<Map>()) {
      final url = '${d['url'] ?? ''}'.trim();
      if (url.isNotEmpty) details[url] = d;
    }
  }
  final ordered = <String>[];
  void add(dynamic v) {
    final url = '${v ?? ''}'.trim();
    if (url.isNotEmpty && !ordered.contains(url)) ordered.add(url);
  }

  // Canonical order: legacy/primary imageUrl first, then declared imageUrls.
  // imageDetails only enriches matching URLs and never reorders them; a
  // detail URL absent from both fields is appended last so it is not hidden.
  add(json['imageUrl']);
  final urls = json['imageUrls'];
  if (urls is List) urls.forEach(add);
  details.keys.forEach(add);

  return ordered.map((url) {
    final d = details[url];
    return ReviewImage(
      url: url,
      publicId: d?['publicId']?.toString(),
      width: _int(d?['width']),
      height: _int(d?['height']),
      bytes: _int(d?['bytes']),
      format: d?['format']?.toString(),
    );
  }).toList();
}

/// Returns a bounded-size Cloudinary delivery URL for previews. Non-Cloudinary
/// URLs are returned unchanged. The original URL is kept for enlargement.
String cloudinaryPreviewUrl(String url, int width) {
  const marker = '/image/upload/';
  final uri = Uri.tryParse(url);
  if (uri == null ||
      uri.scheme != 'https' ||
      uri.host != 'res.cloudinary.com' ||
      uri.pathSegments.any((part) => part.startsWith('s--')) ||
      !url.contains(marker)) {
    return url;
  }
  final index = url.indexOf(marker) + marker.length;
  return '${url.substring(0, index)}c_limit,w_$width,q_auto,f_auto/'
      '${url.substring(index)}';
}

String formatBytes(int bytes) {
  if (bytes < 1024) return '$bytes B';
  if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
  return '${(bytes / (1024 * 1024)).toStringAsFixed(2)} MB';
}

class ReviewApiException implements Exception {
  ReviewApiException(this.message, {this.statusCode});
  final String message;
  final int? statusCode;
  bool get isConflict => statusCode == 409;
  @override
  String toString() => message;
}

class ProductReviewApi {
  ProductReviewApi({
    http.Client? client,
    ReviewTokenReader? tokenReader,
    String? baseUrl,
  })  : _client = client ?? http.Client(),
        _tokenReader = tokenReader ?? _defaultToken,
        _baseUrl = baseUrl ?? AdminApiConfiguration.baseUrl;

  final http.Client _client;
  final ReviewTokenReader _tokenReader;
  final String _baseUrl;

  static Future<String?> _defaultToken() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString('auth_token') ??
        prefs.getString('token') ??
        prefs.getString('admin_token');
  }

  Future<Map<String, String>> _headers() async {
    final token = await _tokenReader();
    return {
      'Content-Type': 'application/json',
      'Accept': 'application/json',
      if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token',
    };
  }

  dynamic _decode(String body) {
    try {
      return jsonDecode(body);
    } catch (_) {
      return null;
    }
  }

  String? _message(dynamic body) {
    if (body is Map) {
      final v = body['message'] ?? body['error'] ?? body['detail'];
      if (v != null) return v.toString();
    }
    return null;
  }

  Future<ReviewProduct> fetchProduct(String id) async {
    final response = await _client.get(
      Uri.parse('$_baseUrl/admin/marketplace/products/$id'),
      headers: await _headers(),
    );
    final body = _decode(response.body);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw ReviewApiException(
        _message(body) ?? 'Unable to load this Marketplace product.',
        statusCode: response.statusCode,
      );
    }
    final product = body is Map
        ? (body['product'] ?? body['data'] ?? body)
        : null;
    if (product is! Map) {
      throw ReviewApiException('The product response was not readable.');
    }
    return ReviewProduct.fromJson(Map<String, dynamic>.from(product));
  }

  /// Submits a decision. Throws [ReviewApiException]; a 409 means the product
  /// changed and must be re-inspected. Never retried automatically.
  Future<String> submitDecision({
    required ReviewProduct product,
    required ProductReviewDecision decision,
    required String reason,
  }) async {
    final response = await _client.patch(
      Uri.parse('$_baseUrl/admin/marketplace/products/${product.id}/status'),
      headers: await _headers(),
      body: jsonEncode({
        'decision': decision.wire,
        'expectedStatus': product.status,
        'expectedRevision': product.reviewRevision,
        if (reason.trim().isNotEmpty) 'reason': reason.trim(),
      }),
    );
    final body = _decode(response.body);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw ReviewApiException(
        _message(body) ?? 'Unable to update Marketplace product.',
        statusCode: response.statusCode,
      );
    }
    return _message(body) ?? 'Marketplace product updated.';
  }
}
