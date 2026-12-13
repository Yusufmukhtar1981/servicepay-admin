import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'admin_api_configuration.dart';

class CashGiftAdminApiException implements Exception {
  const CashGiftAdminApiException(
    this.message, {
    this.statusCode,
    this.code,
  });

  final String message;
  final int? statusCode;
  final String? code;

  bool get isAuthExpired => statusCode == 401;
  bool get isForbidden => statusCode == 403;

  @override
  String toString() => message;
}

class CashGiftAdminApi {
  CashGiftAdminApi({
    http.Client? client,
    String? baseUrl,
    Future<String?> Function()? tokenLoader,
  })  : _client = client ?? http.Client(),
        _baseUrl = baseUrl ?? AdminApiConfiguration.baseUrl,
        _tokenLoader = tokenLoader;

  final http.Client _client;
  final String _baseUrl;
  final Future<String?> Function()? _tokenLoader;

  static const List<String> _tokenKeys = <String>[
    'auth_token',
    'token',
    'access_token',
    'accessToken',
    'jwt_token',
    'jwt',
    'admin_token',
  ];

  Future<String> _loadToken() async {
    String raw = '';
    if (_tokenLoader != null) {
      raw = (await _tokenLoader!() ?? '').trim();
    } else {
      final prefs = await SharedPreferences.getInstance();
      for (final key in _tokenKeys) {
        final candidate = (prefs.getString(key) ?? '').trim();
        if (candidate.isNotEmpty) {
          raw = candidate;
          break;
        }
      }
    }
    if (raw.toLowerCase().startsWith('bearer ')) {
      raw = raw.substring(7).trim();
    }
    return raw;
  }

  Future<Map<String, String>> _headers() async {
    final token = await _loadToken();
    if (token.isEmpty) {
      throw const CashGiftAdminApiException(
        'Your admin session has expired. Please sign in again to access Cash Gift Management.',
        statusCode: 401,
        code: 'SESSION_EXPIRED',
      );
    }
    return <String, String>{
      'Content-Type': 'application/json',
      'Accept': 'application/json',
      'Authorization': 'Bearer $token',
    };
  }

  Map<String, dynamic> _decode(http.Response res) {
    Map<String, dynamic> body = <String, dynamic>{};
    try {
      final parsed = jsonDecode(res.body);
      if (parsed is Map) body = Map<String, dynamic>.from(parsed);
    } catch (_) {}
    if (res.statusCode >= 200 && res.statusCode < 300) return body;
    final code = body['code']?.toString();
    if (res.statusCode == 401) {
      throw CashGiftAdminApiException(
        'Your admin session has expired or is invalid. Please sign in again to access Cash Gift Management.',
        statusCode: 401,
        code: code ?? 'SESSION_EXPIRED',
      );
    }
    if (res.statusCode == 403) {
      throw CashGiftAdminApiException(
        body['message']?.toString().trim().isNotEmpty == true
            ? body['message'].toString().trim()
            : 'You do not have permission to access Cash Gift Management.',
        statusCode: 403,
        code: code ?? 'FORBIDDEN',
      );
    }
    throw CashGiftAdminApiException(
      body['message']?.toString().trim().isNotEmpty == true
          ? body['message'].toString().trim()
          : 'Request failed (HTTP ${res.statusCode}).',
      statusCode: res.statusCode,
      code: code,
    );
  }

  Future<Map<String, dynamic>> getOverview({
    String startDate = '',
    String endDate = '',
  }) async {
    final params = <String, String>{
      if (startDate.isNotEmpty) 'startDate': startDate,
      if (endDate.isNotEmpty) 'endDate': endDate,
    };
    final uri = Uri.parse('$_baseUrl/admin/cash-gifts/overview')
        .replace(queryParameters: params.isEmpty ? null : params);
    final res = await _client
        .get(uri, headers: await _headers())
        .timeout(const Duration(seconds: 25));
    final body = _decode(res);
    return body['data'] is Map
        ? Map<String, dynamic>.from(body['data'] as Map)
        : <String, dynamic>{};
  }

  Future<Map<String, dynamic>> listGifts({
    String search = '',
    String status = '',
    String giftStatus = '',
    String deliveryMode = '',
    String startDate = '',
    String endDate = '',
    int page = 1,
  }) async {
    final params = <String, String>{
      'page': page.toString(),
      'limit': '50',
      if (search.trim().isNotEmpty) 'search': search.trim(),
      if (status.isNotEmpty) 'status': status,
      if (giftStatus.isNotEmpty) 'giftStatus': giftStatus,
      if (deliveryMode.isNotEmpty) 'deliveryMode': deliveryMode,
      if (startDate.isNotEmpty) 'startDate': startDate,
      if (endDate.isNotEmpty) 'endDate': endDate,
    };
    final uri = Uri.parse('$_baseUrl/admin/cash-gifts')
        .replace(queryParameters: params);
    final res = await _client
        .get(uri, headers: await _headers())
        .timeout(const Duration(seconds: 25));
    final body = _decode(res);
    return body['data'] is Map
        ? Map<String, dynamic>.from(body['data'] as Map)
        : <String, dynamic>{};
  }

  Future<Map<String, dynamic>> updateConfig({
    required bool enabled,
    double? minAmount,
    double? maxAmount,
    String? disabledMessage,
  }) async {
    final res = await _client
        .patch(
          Uri.parse('$_baseUrl/admin/cash-gifts/config'),
          headers: await _headers(),
          body: jsonEncode(<String, dynamic>{
            'enabled': enabled,
            if (minAmount != null) 'minAmount': minAmount,
            if (maxAmount != null) 'maxAmount': maxAmount,
            if (disabledMessage != null) 'disabledMessage': disabledMessage,
          }),
        )
        .timeout(const Duration(seconds: 25));
    final body = _decode(res);
    final data = body['data'] is Map
        ? Map<String, dynamic>.from(body['data'] as Map)
        : <String, dynamic>{};
    return data['config'] is Map
        ? Map<String, dynamic>.from(data['config'] as Map)
        : <String, dynamic>{};
  }

  Future<List<Map<String, dynamic>>> getAuditLogs() async {
    final res = await _client
        .get(
          Uri.parse('$_baseUrl/admin/cash-gifts/audit'),
          headers: await _headers(),
        )
        .timeout(const Duration(seconds: 25));
    final body = _decode(res);
    final data = body['data'] is Map
        ? Map<String, dynamic>.from(body['data'] as Map)
        : <String, dynamic>{};
    final logs = data['logs'];
    if (logs is List) {
      return logs.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
    }
    return <Map<String, dynamic>>[];
  }
}
