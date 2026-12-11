import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'admin_api_configuration.dart';

/// Error from the push notifications API. [ambiguous] means the request may
/// or may not have been processed (timeout, network loss, gateway error).
class AdminPushException implements Exception {
  AdminPushException(this.message, {this.statusCode, this.ambiguous = false});
  final String message;
  final int? statusCode;
  final bool ambiguous;
  @override
  String toString() => message;
}

/// Authenticated client for /admin/push-notifications.
class AdminPushApi {
  AdminPushApi({
    http.Client? client,
    Future<String?> Function()? tokenProvider,
    String? baseUrl,
    Duration timeout = const Duration(seconds: 30),
  })  : _client = client ?? http.Client(),
        _ownsClient = client == null,
        _tokenProvider = tokenProvider,
        _timeout = timeout,
        baseUrl =
            baseUrl ?? '${AdminApiConfiguration.baseUrl}/admin/push-notifications';

  final String baseUrl;
  final http.Client _client;
  final bool _ownsClient;
  final Future<String?> Function()? _tokenProvider;
  final Duration _timeout;

  static String newIdempotencyKey() {
    final r = Random.secure();
    return List.generate(32, (_) => r.nextInt(16).toRadixString(16)).join();
  }

  Future<Map<String, dynamic>> capabilities() => _request('GET', 'capabilities');

  Future<Map<String, dynamic>> diagnostics() => _request('GET', 'diagnostics');

  Future<Map<String, dynamic>> customers(
          {String search = '', int page = 1, int limit = 20}) =>
      _request('GET', 'customers', query: {
        'search': search.trim(),
        'page': '$page',
        'limit': '$limit',
      });

  Future<Map<String, dynamic>> preview(Map<String, dynamic> audience) =>
      _request('POST', 'preview', payload: {'audience': audience});

  Future<Map<String, dynamic>> sendManual({
    required String title,
    required String message,
    required Map<String, dynamic> audience,
    required String idempotencyKey,
  }) =>
      _request('POST', 'manual-send', payload: {
        'title': title,
        'message': message,
        'audience': audience,
        'confirmation': true,
        'idempotencyKey': idempotencyKey,
      });

  Future<Map<String, dynamic>> manualHistory({int limit = 20}) =>
      _request('GET', 'manual-send', query: {'limit': '$limit'});

  Future<Map<String, dynamic>> retryManual(String id,
          {required String idempotencyKey}) =>
      _request('POST', 'manual-send/${Uri.encodeComponent(id)}/retry',
          payload: {'confirmation': true, 'idempotencyKey': idempotencyKey});

  Future<Map<String, dynamic>> createCampaign({
    required String title,
    required String message,
    required Map<String, dynamic> audience,
    required String idempotencyKey,
  }) =>
      _request('POST', 'campaigns', payload: {
        'title': title,
        'message': message,
        'audience': audience,
        'confirmation': true,
        'idempotencyKey': idempotencyKey,
      });

  Future<Map<String, dynamic>> campaigns(
          {String search = '', int page = 1, int limit = 20}) =>
      _request('GET', 'campaigns', query: {
        'search': search.trim(),
        'page': '$page',
        'limit': '$limit',
      });

  Future<Map<String, dynamic>> campaign(String id) =>
      _request('GET', 'campaigns/${Uri.encodeComponent(id)}');

  Future<Map<String, dynamic>> _request(String method, String path,
      {Map<String, String>? query, Map<String, dynamic>? payload}) async {
    final token = await _token();
    final uri = Uri.parse('$baseUrl/$path').replace(queryParameters: query);
    final headers = <String, String>{
      'Accept': 'application/json',
      'Authorization': 'Bearer $token',
      if (payload != null) 'Content-Type': 'application/json',
    };
    http.Response response;
    try {
      response = method == 'POST'
          ? await _client
              .post(uri, headers: headers, body: jsonEncode(payload))
              .timeout(_timeout)
          : await _client.get(uri, headers: headers).timeout(_timeout);
    } on TimeoutException {
      throw AdminPushException(
          'The server did not respond in time. The outcome is unknown.',
          ambiguous: true);
    } catch (_) {
      throw AdminPushException(
          'Connection lost before a response arrived. The outcome is unknown.',
          ambiguous: true);
    }
    Map<String, dynamic> body = {};
    try {
      final d = jsonDecode(response.body);
      if (d is Map) body = Map<String, dynamic>.from(d);
    } catch (_) {}
    final code = response.statusCode;
    if (code < 200 || code >= 300 || body['success'] != true) {
      final gateway = code == 502 || code == 503 || code == 504 || code == 408;
      throw AdminPushException(
        body['message']?.toString() ??
            (code == 403
                ? 'You do not have permission for this action.'
                : 'Unable to complete this request.'),
        statusCode: code,
        ambiguous: body['outcomeUnknown'] == true || gateway && body.isEmpty,
      );
    }
    return body;
  }

  Future<String> _token() async {
    final provider = _tokenProvider;
    if (provider != null) {
      final t = (await provider())?.trim() ?? '';
      if (t.isNotEmpty) return t;
      throw AdminPushException('Your login session was not found.');
    }
    final prefs = await SharedPreferences.getInstance();
    for (final key in const [
      'auth_token', 'token', 'access_token', 'accessToken', 'jwt_token', 'jwt'
    ]) {
      var v = prefs.getString(key)?.trim() ?? '';
      if (v.toLowerCase().startsWith('bearer ')) v = v.substring(7).trim();
      if (v.isNotEmpty) return v;
    }
    throw AdminPushException(
        'Your login session was not found. Please sign in again.');
  }

  void close() {
    if (_ownsClient) _client.close();
  }
}
