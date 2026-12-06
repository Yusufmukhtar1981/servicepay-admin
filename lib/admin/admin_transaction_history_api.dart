import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'admin_api_configuration.dart';

/// Read-only client for the shared Head Office transaction history.
///
/// Contract (server owned, all strings server-sanitised):
///   GET /admin/transaction-history               list
///   GET /admin/transaction-history/export.csv    CSV (text/csv)
///   GET /admin/transaction-history/:entryId      detail (opaque id, encoded)
///
/// This client never mutates funds and exposes no write methods.
class AdminTransactionHistoryApi {
  AdminTransactionHistoryApi({
    http.Client? client,
    String? baseUrl,
    Future<String?> Function()? tokenProvider,
    this.recordsPath = '/admin/transaction-history',
  })  : _client = client ?? http.Client(),
        _ownsClient = client == null,
        baseUrl = (baseUrl ?? AdminApiConfiguration.baseUrl)
            .replaceFirst(RegExp(r'/+$'), ''),
        _tokenProvider = tokenProvider ?? _storedToken;

  final http.Client _client;
  final bool _ownsClient;
  final String baseUrl;
  final String recordsPath;
  final Future<String?> Function() _tokenProvider;

  static Future<String?> _storedToken() async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    for (final String key in const <String>[
      'auth_token',
      'token',
      'admin_token',
      'access_token',
      'accessToken',
    ]) {
      final String value = prefs.getString(key)?.trim() ?? '';
      if (value.isNotEmpty) return value;
    }
    return null;
  }

  Future<AdminTransactionHistoryResult> list(
      AdminTransactionHistoryQuery query) async {
    final Map<String, dynamic> body =
        _decodeJson(await _get(recordsPath, query.toParams()));
    final Map<String, dynamic> data = _asMap(body['data']);
    if (data['items'] is! List) {
      throw const AdminTransactionHistoryException(
          0, 'Transaction history returned an unexpected response.');
    }
    return AdminTransactionHistoryResult.fromJson(data);
  }

  Future<AdminTransactionHistoryDetail> detail(String entryId) async {
    final String id = entryId.trim();
    if (id.isEmpty) {
      throw const AdminTransactionHistoryException(
          0, 'This entry has no usable ID.');
    }
    final Map<String, dynamic> body = _decodeJson(await _get(
        '$recordsPath/${Uri.encodeComponent(id)}', null));
    final Map<String, dynamic> data = _asMap(body['data']);
    if (data.isEmpty) {
      throw const AdminTransactionHistoryException(
          0, 'Transaction details returned an unexpected response.');
    }
    return AdminTransactionHistoryDetail.fromJson(data);
  }

  Future<AdminTransactionHistoryCsv> exportCsv(
      AdminTransactionHistoryQuery query) async {
    final Map<String, String> params = query.toParams()
      ..remove('page')
      ..remove('limit');
    final http.Response response =
        await _get('$recordsPath/export.csv', params,
            accept: 'text/csv');
    final String type = response.headers['content-type'] ?? '';
    if (!type.toLowerCase().contains('text/csv')) {
      throw const AdminTransactionHistoryException(
          0, 'The server did not return a CSV file.');
    }
    String text = utf8.decode(response.bodyBytes, allowMalformed: true);
    if (!text.startsWith('\uFEFF')) text = '\uFEFF$text';
    String filename = 'servicepay-transaction-history.csv';
    final RegExpMatch? match = RegExp(r'filename="?([^";]+)"?')
        .firstMatch(response.headers['content-disposition'] ?? '');
    if (match != null) {
      final String candidate =
          match.group(1)!.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
      if (candidate.toLowerCase().endsWith('.csv')) filename = candidate;
    }
    return AdminTransactionHistoryCsv(filename: filename, text: text);
  }

  Future<http.Response> _get(String path, Map<String, String>? query,
      {String accept = 'application/json'}) async {
    final String token = (await _tokenProvider() ?? '')
        .replaceFirst(RegExp(r'^Bearer\s+', caseSensitive: false), '')
        .trim();
    if (token.isEmpty) {
      throw const AdminTransactionHistoryException(
          401, 'Your session has expired. Please sign in again.');
    }
    Uri uri = Uri.parse('$baseUrl$path');
    if (query != null && query.isNotEmpty) {
      uri = uri.replace(queryParameters: query);
    }
    final http.Response response;
    try {
      response = await _client.get(uri, headers: <String, String>{
        'Accept': accept,
        'Authorization': 'Bearer $token',
      }).timeout(const Duration(seconds: 45));
    } on TimeoutException {
      throw const AdminTransactionHistoryException(
          0, 'The request timed out. Please retry.');
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      String message;
      switch (response.statusCode) {
        case 401:
          message = 'Your session has expired. Please sign in again.';
          break;
        case 403:
          message = 'You do not have access to transaction history.';
          break;
        case 404:
          message = 'This transaction record was not found.';
          break;
        default:
          message =
              'Transaction history is unavailable (server ${response.statusCode}).';
      }
      try {
        final dynamic decoded = jsonDecode(response.body);
        if (decoded is Map && decoded['message'] is String) {
          final String m = (decoded['message'] as String).trim();
          if (m.isNotEmpty && m.length < 240) message = m;
        }
      } catch (_) {}
      throw AdminTransactionHistoryException(response.statusCode, message);
    }
    return response;
  }

  Map<String, dynamic> _decodeJson(http.Response response) {
    try {
      final dynamic decoded = jsonDecode(response.body);
      final Map<String, dynamic> body = _asMap(decoded);
      if (body['success'] == false) {
        throw AdminTransactionHistoryException(
            response.statusCode,
            (body['message'] ?? 'Transaction history request failed.')
                .toString());
      }
      return body;
    } on AdminTransactionHistoryException {
      rethrow;
    } catch (_) {
      throw const AdminTransactionHistoryException(
          0, 'Transaction history returned an unreadable response.');
    }
  }

  void close() {
    if (_ownsClient) _client.close();
  }
}

class AdminTransactionHistoryException implements Exception {
  const AdminTransactionHistoryException(this.statusCode, this.message);
  final int statusCode;
  final String message;
  bool get isAuthFailure => statusCode == 401 || statusCode == 403;
  @override
  String toString() => message;
}

class AdminTransactionHistoryQuery {
  const AdminTransactionHistoryQuery({
    this.customerId = '',
    this.search = '',
    this.status = '',
    this.serviceType = '',
    this.provider = '',
    this.source = '',
    this.direction = '',
    this.from = '',
    this.to = '',
    this.minAmount = '',
    this.maxAmount = '',
    this.sortBy = 'createdAt',
    this.sortOrder = 'desc',
    this.page = 1,
    this.limit = 20,
  });

  final String customerId;
  final String search;
  final String status;
  final String serviceType;
  final String provider;
  final String source;
  final String direction;
  final String from;
  final String to;
  final String minAmount;
  final String maxAmount;
  final String sortBy;
  final String sortOrder;
  final int page;
  final int limit;

  Map<String, String> toParams() {
    final Map<String, String> p = <String, String>{
      'customerId': customerId,
      'search': search,
      'status': status,
      'serviceType': serviceType,
      'provider': provider,
      'source': source,
      'direction': direction,
      'from': from,
      'to': to,
      'minAmount': minAmount,
      'maxAmount': maxAmount,
      'sortBy': sortBy,
      'sortOrder': sortOrder,
      'page': '$page',
      'limit': '$limit',
    };
    p.updateAll((_, String v) => v.trim());
    p.removeWhere((_, String v) => v.isEmpty);
    return p;
  }
}

class AdminTransactionHistoryResult {
  const AdminTransactionHistoryResult({
    required this.items,
    required this.page,
    required this.limit,
    required this.total,
    required this.totalPages,
    required this.options,
    this.summary = const <String, dynamic>{},
  });

  factory AdminTransactionHistoryResult.fromJson(Map<String, dynamic> data) {
    final Map<String, dynamic> p = _asMap(data['pagination']);
    final Map<String, dynamic> o = _asMap(data['options']);
    final int page = _asInt(p['page']) ?? 1;
    final int totalPages = _asInt(p['totalPages']) ?? 1;
    return AdminTransactionHistoryResult(
      items: (data['items'] as List)
          .whereType<Map>()
          .map((Map m) =>
              AdminTransactionHistoryEntry.fromJson(_asMap(m)))
          .toList(growable: false),
      page: page < 1 ? 1 : page,
      limit: _asInt(p['limit']) ?? 20,
      total: _asInt(p['total']) ?? 0,
      totalPages: totalPages < 1 ? 1 : totalPages,
      options: AdminTransactionHistoryOptions(
        types: _strings(o['types']),
        providers: _strings(o['providers']),
        sources: _strings(o['sources']),
        statuses: _strings(o['statuses']),
      ),
      summary: _asMap(data['summary']),
    );
  }

  final List<AdminTransactionHistoryEntry> items;
  final int page;
  final int limit;
  final int total;
  final int totalPages;
  final AdminTransactionHistoryOptions options;
  final Map<String, dynamic> summary;
}

class AdminTransactionHistoryOptions {
  const AdminTransactionHistoryOptions({
    this.types = const <String>[],
    this.providers = const <String>[],
    this.sources = const <String>[],
    this.statuses = const <String>[],
  });
  final List<String> types;
  final List<String> providers;
  final List<String> sources;
  final List<String> statuses;
}

class AdminTransactionHistoryActor {
  const AdminTransactionHistoryActor({this.id, this.name});
  final String? id;
  final String? name;
}

class AdminTransactionHistoryEntry {
  const AdminTransactionHistoryEntry({
    required this.id,
    this.recordSource,
    this.transactionId,
    this.ledgerEntryId,
    this.reference,
    this.customerId,
    this.customerName,
    this.customerPhoneMasked,
    this.customerEmailMasked,
    this.serviceType,
    this.status,
    this.statusRaw,
    this.direction = 'UNKNOWN',
    this.amount,
    this.fee,
    this.totalAmount,
    this.balanceBefore,
    this.balanceAfter,
    this.createdAt,
    this.source,
    this.provider,
    this.providerReference,
    this.reason,
    this.description,
    this.actor,
  });

  factory AdminTransactionHistoryEntry.fromJson(Map<String, dynamic> j) {
    final Map<String, dynamic> c = _asMap(j['customer']);
    final dynamic rawActor = j['actor'];
    final String dir = (_str(j['direction']) ?? 'UNKNOWN').toUpperCase();
    return AdminTransactionHistoryEntry(
      id: _str(j['id']) ?? '',
      recordSource: _str(j['recordSource']),
      transactionId: _str(j['transactionId']),
      ledgerEntryId: _str(j['ledgerEntryId']),
      reference: _str(j['reference']),
      customerId: _str(c['id']),
      customerName: _str(c['name']),
      customerPhoneMasked: _str(c['phoneMasked']),
      customerEmailMasked: _str(c['emailMasked']),
      serviceType: _str(j['serviceType']),
      status: _str(j['status']),
      statusRaw: _str(j['statusRaw']),
      direction: dir == 'DEBIT' || dir == 'CREDIT' ? dir : 'UNKNOWN',
      amount: _money(j['amount']),
      fee: _money(j['fee']),
      totalAmount: _money(j['totalAmount']),
      balanceBefore: _money(j['balanceBefore']),
      balanceAfter: _money(j['balanceAfter']),
      createdAt: _str(j['createdAt']),
      source: _str(j['source']),
      provider: _str(j['provider']),
      providerReference: _str(j['providerReference']),
      reason: _str(j['reason']),
      description: _str(j['description']),
      actor: rawActor is Map
          ? AdminTransactionHistoryActor(
              id: _str(rawActor['id']), name: _str(rawActor['name']))
          : null,
    );
  }

  final String id;
  final String? recordSource;
  final String? transactionId;
  final String? ledgerEntryId;
  final String? reference;
  final String? customerId;
  final String? customerName;
  final String? customerPhoneMasked;
  final String? customerEmailMasked;
  final String? serviceType;
  final String? status;
  final String? statusRaw;
  final String direction;
  final double? amount;
  final double? fee;
  final double? totalAmount;
  final double? balanceBefore;
  final double? balanceAfter;
  final String? createdAt;
  final String? source;
  final String? provider;
  final String? providerReference;
  final String? reason;
  final String? description;
  final AdminTransactionHistoryActor? actor;
}

class AdminTransactionHistoryLabel {
  const AdminTransactionHistoryLabel(this.label, this.value);
  final String label;
  final String? value;
}

class AdminTransactionHistoryLedgerEvent {
  const AdminTransactionHistoryLedgerEvent({
    this.id,
    this.reference,
    this.direction,
    this.amount,
    this.balanceBefore,
    this.balanceAfter,
    this.createdAt,
    this.serviceType,
  });
  final String? id;
  final String? reference;
  final String? direction;
  final double? amount;
  final double? balanceBefore;
  final double? balanceAfter;
  final String? createdAt;
  final String? serviceType;
}

class AdminTransactionHistoryRelated {
  const AdminTransactionHistoryRelated(
      {this.id, this.label, this.status, this.amount});
  final String? id;
  final String? label;
  final String? status;
  final double? amount;
}

class AdminTransactionHistoryDetail {
  const AdminTransactionHistoryDetail({
    required this.entry,
    this.details = const <AdminTransactionHistoryLabel>[],
    this.ledgerEvents = const <AdminTransactionHistoryLedgerEvent>[],
    this.related = const <AdminTransactionHistoryRelated>[],
    this.notes = const <String>[],
  });

  factory AdminTransactionHistoryDetail.fromJson(Map<String, dynamic> j) {
    List<Map<String, dynamic>> maps(dynamic v) => v is List
        ? v.whereType<Map>().map(_asMap).toList(growable: false)
        : const <Map<String, dynamic>>[];
    return AdminTransactionHistoryDetail(
      entry: AdminTransactionHistoryEntry.fromJson(j),
      details: maps(j['details'])
          .where((Map<String, dynamic> m) => _str(m['label']) != null)
          .map((Map<String, dynamic> m) =>
              AdminTransactionHistoryLabel(_str(m['label'])!, _str(m['value'])))
          .toList(growable: false),
      ledgerEvents: maps(j['ledgerEvents'])
          .map((Map<String, dynamic> m) => AdminTransactionHistoryLedgerEvent(
                id: _str(m['id']),
                reference: _str(m['reference']),
                direction: _str(m['direction']),
                amount: _money(m['amount']),
                balanceBefore: _money(m['balanceBefore']),
                balanceAfter: _money(m['balanceAfter']),
                createdAt: _str(m['createdAt']),
                serviceType: _str(m['serviceType']),
              ))
          .toList(growable: false),
      related: maps(j['related'])
          .map((Map<String, dynamic> m) => AdminTransactionHistoryRelated(
                id: _str(m['id']),
                label: _str(m['label']),
                status: _str(m['status']),
                amount: _money(m['amount']),
              ))
          .toList(growable: false),
      notes: _strings(j['notes']),
    );
  }

  final AdminTransactionHistoryEntry entry;
  final List<AdminTransactionHistoryLabel> details;
  final List<AdminTransactionHistoryLedgerEvent> ledgerEvents;
  final List<AdminTransactionHistoryRelated> related;
  final List<String> notes;
}

class AdminTransactionHistoryCsv {
  const AdminTransactionHistoryCsv({required this.filename, required this.text});
  final String filename;
  final String text;
}

Map<String, dynamic> _asMap(dynamic v) =>
    v is Map ? Map<String, dynamic>.from(v) : <String, dynamic>{};

int? _asInt(dynamic v) => v is num ? v.toInt() : int.tryParse('${v ?? ''}');

String? _str(dynamic v) {
  if (v == null || v is Map || v is List) return null;
  final String s = v.toString().trim();
  return s.isEmpty ? null : s;
}

/// Null or empty amounts are unknown, never zero.
double? _money(dynamic v) {
  if (v is num) return v.toDouble();
  final String? s = _str(v);
  return s == null ? null : double.tryParse(s.replaceAll(',', ''));
}

List<String> _strings(dynamic v) => v is List
    ? v.map(_str).whereType<String>().toSet().toList(growable: false)
    : const <String>[];
