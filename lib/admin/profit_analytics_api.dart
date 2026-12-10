import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'admin_api_configuration.dart';
import 'revenue_download_stub.dart'
    if (dart.library.html) 'revenue_download_web.dart' as download_adapter;

typedef ProfitTokenLoader = Future<String?> Function();
typedef ProfitDownloadAdapter = Future<void> Function(
  List<int> bytes,
  String filename,
  String contentType,
);

class ProfitAnalyticsException implements Exception {
  const ProfitAnalyticsException(this.message);
  final String message;

  @override
  String toString() => message;
}

class ProfitAnalyticsApi {
  ProfitAnalyticsApi({
    http.Client? client,
    this.baseUrl = AdminApiConfiguration.baseUrl,
    ProfitTokenLoader? tokenLoader,
    ProfitDownloadAdapter? downloadAdapter,
  })  : _client = client ?? http.Client(),
        _tokenLoader = tokenLoader ?? _loadToken,
        _download = downloadAdapter ?? download_adapter.downloadRevenueFile;

  final http.Client _client;
  final String baseUrl;
  final ProfitTokenLoader _tokenLoader;
  final ProfitDownloadAdapter _download;

  @visibleForTesting
  static const Duration requestTimeout = Duration(seconds: 35);

  static Future<String?> _loadToken() async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    for (final String key in const <String>[
      'auth_token',
      'token',
      'access_token',
      'accessToken',
      'jwt_token',
      'jwt',
      'admin_token',
    ]) {
      final String value = prefs.getString(key)?.trim() ?? '';
      if (value.isNotEmpty) {
        return value.toLowerCase().startsWith('bearer ')
            ? value.substring(7)
            : value;
      }
    }
    return null;
  }

  Uri _uri(String path, [Map<String, String>? query]) {
    final String root = baseUrl.replaceFirst(RegExp(r'/+$'), '');
    final Map<String, String>? cleanQuery = query == null
        ? null
        : Map<String, String>.fromEntries(
            query.entries.where((e) => e.value.trim().isNotEmpty),
          );
    return Uri.parse('$root/admin/profit-analytics$path').replace(
      queryParameters:
          (cleanQuery == null || cleanQuery.isEmpty) ? null : cleanQuery,
    );
  }

  Future<String> _requiredToken() async {
    final String? token = await _tokenLoader();
    if (token == null || token.trim().isEmpty) {
      throw const ProfitAnalyticsException(
        'Your admin session has expired. Please sign in again.',
      );
    }
    return token.trim();
  }

  Future<Map<String, dynamic>> _getJson(
    String path, [
    Map<String, String> filters = const {},
  ]) async {
    final String token = await _requiredToken();
    final http.Response response = await _client
        .get(
          _uri(path, filters),
          headers: <String, String>{
            'Accept': 'application/json',
            'Authorization': 'Bearer $token',
          },
        )
        .timeout(requestTimeout);

    Map<String, dynamic> decoded = <String, dynamic>{};
    try {
      final dynamic parsed = jsonDecode(response.body);
      if (parsed is Map) {
        decoded = Map<String, dynamic>.from(parsed);
      }
    } catch (_) {}

    if (response.statusCode < 200 || response.statusCode >= 300) {
      final String msg = decoded['message']?.toString().trim() ?? '';
      throw ProfitAnalyticsException(
        msg.isNotEmpty
            ? msg
            : 'Unable to load profit analytics (HTTP ${response.statusCode}).',
      );
    }
    if (decoded['success'] != true || decoded['data'] is! Map) {
      throw ProfitAnalyticsException(
        decoded['message']?.toString() ?? 'Invalid profit analytics response.',
      );
    }
    return Map<String, dynamic>.from(decoded['data'] as Map);
  }

  Future<Map<String, dynamic>> overview({
    Map<String, String> filters = const {},
  }) =>
      _getJson('/overview', filters);

  Future<Map<String, dynamic>> customers({
    Map<String, String> filters = const {},
  }) =>
      _getJson('/customers', filters);

  Future<Map<String, dynamic>> customerTransactions(
    String customerId, {
    Map<String, String> filters = const {},
  }) =>
      _getJson('/customers/$customerId/transactions', filters);

  Future<Map<String, dynamic>> transactions({
    Map<String, String> filters = const {},
  }) =>
      _getJson('/transactions', filters);

  Future<void> exportReport({
    required String format,
    required String reportType,
    Map<String, String> filters = const {},
  }) async {
    if (!const <String>{'xlsx', 'pdf'}.contains(format)) {
      throw const ProfitAnalyticsException('Choose Excel or PDF format.');
    }
    if (!const <String>{'customers', 'transactions'}.contains(reportType)) {
      throw const ProfitAnalyticsException(
        'Choose customers or transactions report.',
      );
    }
    final String token = await _requiredToken();
    final http.Response response = await _client
        .get(
          _uri('/export', <String, String>{
            ...filters,
            'format': format,
            'reportType': reportType,
          }),
          headers: <String, String>{
            'Accept': '*/*',
            'Authorization': 'Bearer $token',
          },
        )
        .timeout(const Duration(minutes: 3));

    if (response.statusCode < 200 || response.statusCode >= 300) {
      String msg = 'Export failed (HTTP ${response.statusCode}).';
      try {
        final dynamic parsed = jsonDecode(response.body);
        if (parsed is Map && parsed['message'] != null) {
          msg = parsed['message'].toString();
        }
      } catch (_) {}
      throw ProfitAnalyticsException(msg);
    }
    if (response.bodyBytes.isEmpty) {
      throw const ProfitAnalyticsException('The exported file was empty.');
    }
    String? disposition;
    for (final MapEntry<String, String> h in response.headers.entries) {
      if (h.key.toLowerCase() == 'content-disposition') {
        disposition = h.value;
        break;
      }
    }
    final RegExpMatch? match =
        RegExp(r'''filename\*?=(?:UTF-8'')?["']?([^"';]+)["']?''')
            .firstMatch(disposition ?? '');
    final String filename = Uri.decodeComponent(
      match?.group(1)?.trim() ??
          'ServicePay-${reportType == 'customers' ? 'Customer-Profit' : 'Transaction-Profit'}.$format',
    );
    final String contentType = format == 'xlsx'
        ? 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet'
        : 'application/pdf';
    await _download(response.bodyBytes, filename, contentType);
  }
}
