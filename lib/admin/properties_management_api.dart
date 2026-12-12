import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'admin_api_configuration.dart';

class PropertiesAdminException implements Exception {
  const PropertiesAdminException(this.message);
  final String message;

  @override
  String toString() => message;
}

class PropertiesManagementApi {
  PropertiesManagementApi({
    http.Client? client,
    this.baseUrl = AdminApiConfiguration.baseUrl,
    Future<String?> Function()? tokenLoader,
  })  : _client = client ?? http.Client(),
        _tokenLoader = tokenLoader ?? _loadToken;

  final http.Client _client;
  final String baseUrl;
  final Future<String?> Function() _tokenLoader;

  static const Duration _timeout = Duration(seconds: 35);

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
    final String root = baseUrl.replaceAll(RegExp(r'/+$'), '');
    final Map<String, String> clean = <String, String>{};
    if (query != null) {
      for (final MapEntry<String, String> e in query.entries) {
        if (e.value.trim().isNotEmpty) clean[e.key] = e.value.trim();
      }
    }
    return Uri.parse('$root/admin/properties$path')
        .replace(queryParameters: clean.isEmpty ? null : clean);
  }

  Future<Map<String, String>> _headers() async {
    final String? token = await _tokenLoader();
    if (token == null || token.trim().isEmpty) {
      throw const PropertiesAdminException(
        'Your admin session has expired. Please sign in again.',
      );
    }
    return <String, String>{
      'Accept': 'application/json',
      'Content-Type': 'application/json',
      'Authorization': 'Bearer ${token.trim()}',
    };
  }

  Map<String, dynamic> _decode(http.Response res) {
    Map<String, dynamic> body = <String, dynamic>{};
    try {
      final dynamic parsed = jsonDecode(res.body);
      if (parsed is Map) body = Map<String, dynamic>.from(parsed);
    } catch (_) {}
    if (res.statusCode < 200 || res.statusCode >= 300 || body['success'] != true) {
      throw PropertiesAdminException(
        body['message']?.toString() ?? 'Request failed (HTTP ${res.statusCode}).',
      );
    }
    final dynamic data = body['data'];
    return data is Map ? Map<String, dynamic>.from(data) : <String, dynamic>{};
  }

  Future<Map<String, dynamic>> getOverview() async {
    final http.Response res = await _client
        .get(_uri('/overview'), headers: await _headers())
        .timeout(_timeout);
    return _decode(res);
  }

  Future<Map<String, dynamic>> listProperties([Map<String, String>? filters]) async {
    final http.Response res = await _client
        .get(_uri('/listings', filters), headers: await _headers())
        .timeout(_timeout);
    return _decode(res);
  }

  Future<Map<String, dynamic>> moderateProperty(
    String id,
    String action, {
    String reason = '',
  }) async {
    final http.Response res = await _client
        .post(
          _uri('/listings/$id/$action'),
          headers: await _headers(),
          body: jsonEncode(<String, dynamic>{if (reason.isNotEmpty) 'reason': reason}),
        )
        .timeout(_timeout);
    return _decode(res);
  }

  Future<void> deleteProperty(String id, {String reason = ''}) async {
    final http.Response res = await _client
        .delete(
          _uri('/listings/$id'),
          headers: await _headers(),
          body: jsonEncode(<String, dynamic>{if (reason.isNotEmpty) 'reason': reason}),
        )
        .timeout(_timeout);
    _decode(res);
  }

  Future<Map<String, dynamic>> listAgents([Map<String, String>? filters]) async {
    final http.Response res = await _client
        .get(_uri('/agents', filters), headers: await _headers())
        .timeout(_timeout);
    return _decode(res);
  }

  Future<Map<String, dynamic>> moderateAgent(
    String id,
    String action, {
    String reason = '',
  }) async {
    final http.Response res = await _client
        .post(
          _uri('/agents/$id/$action'),
          headers: await _headers(),
          body: jsonEncode(<String, dynamic>{if (reason.isNotEmpty) 'reason': reason}),
        )
        .timeout(_timeout);
    return _decode(res);
  }

  Future<Map<String, dynamic>> updatePricing(Map<String, dynamic> payload) async {
    final http.Response res = await _client
        .put(
          _uri('/pricing'),
          headers: await _headers(),
          body: jsonEncode(payload),
        )
        .timeout(_timeout);
    return _decode(res);
  }

  Future<Map<String, dynamic>> getPlansAndPayments([Map<String, String>? filters]) async {
    final http.Response res = await _client
        .get(_uri('/plans-payments', filters), headers: await _headers())
        .timeout(_timeout);
    return _decode(res);
  }

  Future<Map<String, dynamic>> processExpiry() async {
    final http.Response res = await _client
        .post(_uri('/process-expiry'), headers: await _headers())
        .timeout(_timeout);
    return _decode(res);
  }

  Future<Map<String, dynamic>> listReports([Map<String, String>? filters]) async {
    final http.Response res = await _client
        .get(_uri('/reports', filters), headers: await _headers())
        .timeout(_timeout);
    return _decode(res);
  }

  Future<Map<String, dynamic>> reviewReport(
    String id, {
    required String status,
    String adminNotes = '',
    bool suspendListing = false,
  }) async {
    final http.Response res = await _client
        .post(
          _uri('/reports/$id/review'),
          headers: await _headers(),
          body: jsonEncode(<String, dynamic>{
            'status': status,
            'adminNotes': adminNotes,
            'suspendListing': suspendListing,
          }),
        )
        .timeout(_timeout);
    return _decode(res);
  }

  Future<Map<String, dynamic>> sendAnnouncement({
    required String title,
    required String message,
  }) async {
    final http.Response res = await _client
        .post(
          _uri('/announcements'),
          headers: await _headers(),
          body: jsonEncode(<String, dynamic>{'title': title, 'message': message}),
        )
        .timeout(_timeout);
    return _decode(res);
  }
}
