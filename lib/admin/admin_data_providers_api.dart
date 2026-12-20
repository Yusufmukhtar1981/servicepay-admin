import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../services/api_service.dart';

class AdminDataProvidersApi {
  AdminDataProvidersApi({
    http.Client? client,
    String? baseUrl,
    Future<String?> Function()? tokenLoader,
  })  : _client = client ?? http.Client(),
        _baseUrl = baseUrl ?? ApiService.baseUrl,
        _tokenLoader = tokenLoader;

  final http.Client _client;
  final String _baseUrl;
  final Future<String?> Function()? _tokenLoader;

  Future<Map<String, String>> _headers() async {
    final loader = _tokenLoader;
    String? token;
    if (loader != null) {
      token = await loader();
    } else {
      final prefs = await SharedPreferences.getInstance();
      for (final key in const <String>[
        'auth_token',
        'token',
        'access_token',
        'accessToken',
      ]) {
        final v = (prefs.getString(key) ?? '').trim();
        if (v.isNotEmpty) {
          token = v;
          break;
        }
      }
    }
    return <String, String>{
      'Content-Type': 'application/json',
      'Accept': 'application/json',
      if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token',
    };
  }

  Map<String, dynamic> _decode(http.Response res) {
    Map<String, dynamic> body = <String, dynamic>{};
    try {
      final parsed = jsonDecode(res.body);
      if (parsed is Map) body = Map<String, dynamic>.from(parsed);
    } catch (_) {}
    if (res.statusCode >= 200 && res.statusCode < 300) return body;
    final msg = body['message']?.toString().trim();
    throw Exception(
      (msg != null && msg.isNotEmpty) ? msg : 'Request failed (HTTP ${res.statusCode}).',
    );
  }

  Future<Map<String, dynamic>> getOverview() async {
    final res = await _client
        .get(Uri.parse('$_baseUrl/admin/data-providers/overview'), headers: await _headers())
        .timeout(const Duration(seconds: 25));
    final body = _decode(res);
    return body['data'] is Map
        ? Map<String, dynamic>.from(body['data'] as Map)
        : <String, dynamic>{};
  }

  Future<Map<String, dynamic>> updateConfig(Map<String, dynamic> patch) async {
    final res = await _client
        .patch(
          Uri.parse('$_baseUrl/admin/data-providers/config'),
          headers: await _headers(),
          body: jsonEncode(patch),
        )
        .timeout(const Duration(seconds: 25));
    return _decode(res);
  }

  Future<Map<String, dynamic>> testConnection({
    required String provider,
    String? mode,
  }) async {
    final res = await _client
        .post(
          Uri.parse('$_baseUrl/admin/data-providers/test-connection'),
          headers: await _headers(),
          body: jsonEncode(<String, dynamic>{
            'provider': provider,
            if (mode != null) 'mode': mode,
          }),
        )
        .timeout(const Duration(seconds: 25));
    return _decode(res);
  }

  Future<Map<String, dynamic>> refreshBalance({
    required String provider,
    String? mode,
  }) async {
    final res = await _client
        .post(
          Uri.parse('$_baseUrl/admin/data-providers/refresh-balance'),
          headers: await _headers(),
          body: jsonEncode(<String, dynamic>{
            'provider': provider,
            if (mode != null) 'mode': mode,
          }),
        )
        .timeout(const Duration(seconds: 25));
    return _decode(res);
  }

  Future<Map<String, dynamic>> syncPlans({String? mode}) async {
    final res = await _client
        .post(
          Uri.parse('$_baseUrl/admin/data-providers/sync'),
          headers: await _headers(),
          body: jsonEncode(<String, dynamic>{
            if (mode != null) 'mode': mode,
          }),
        )
        .timeout(const Duration(seconds: 60));
    return _decode(res);
  }

  Future<Map<String, dynamic>> listPlans({String? mode, String? network}) async {
    final params = <String, String>{
      if (mode != null && mode.isNotEmpty) 'mode': mode,
      if (network != null && network.isNotEmpty && network != 'ALL') 'network': network,
    };
    final uri = Uri.parse('$_baseUrl/admin/data-providers/plans')
        .replace(queryParameters: params.isEmpty ? null : params);
    final res = await _client
        .get(uri, headers: await _headers())
        .timeout(const Duration(seconds: 30));
    final body = _decode(res);
    return body['data'] is Map
        ? Map<String, dynamic>.from(body['data'] as Map)
        : <String, dynamic>{};
  }

  Future<List<Map<String, dynamic>>> listTransactions({String? provider}) async {
    final params = <String, String>{
      if (provider != null && provider.isNotEmpty && provider != 'ALL') 'provider': provider,
    };
    final uri = Uri.parse('$_baseUrl/admin/data-providers/transactions')
        .replace(queryParameters: params.isEmpty ? null : params);
    final res = await _client
        .get(uri, headers: await _headers())
        .timeout(const Duration(seconds: 25));
    final body = _decode(res);
    final data = body['data'] is Map
        ? Map<String, dynamic>.from(body['data'] as Map)
        : <String, dynamic>{};
    final raw = data['items'];
    if (raw is List) {
      return raw.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
    }
    return <Map<String, dynamic>>[];
  }

  Future<Map<String, dynamic>> requeryTransaction(String id, {bool requery = true}) async {
    final res = await _client
        .post(
          Uri.parse('$_baseUrl/admin/data-providers/transactions/${Uri.encodeComponent(id)}/requery'),
          headers: await _headers(),
          body: jsonEncode(<String, dynamic>{'requery': requery}),
        )
        .timeout(const Duration(seconds: 30));
    return _decode(res);
  }

  Future<Map<String, dynamic>> refundTransaction(
    String id, {
    required String reason,
    required String idempotencyKey,
    bool confirmation = true,
    bool providerRiskAcknowledged = true,
  }) async {
    final headers = await _headers();
    headers['X-Idempotency-Key'] = idempotencyKey;
    final res = await _client
        .post(
          Uri.parse('$_baseUrl/admin/data-providers/transactions/${Uri.encodeComponent(id)}/refund'),
          headers: headers,
          body: jsonEncode(<String, dynamic>{
            'reason': reason,
            'confirmation': confirmation,
            'providerRiskAcknowledged': providerRiskAcknowledged,
            'idempotencyKey': idempotencyKey,
          }),
        )
        .timeout(const Duration(seconds: 35));
    return _decode(res);
  }

  Future<Map<String, dynamic>> markTransactionSuccessful(
    String id, {
    required String reason,
    required String idempotencyKey,
    String evidenceReference = '',
    bool confirmation = true,
    bool deliveryConfirmed = true,
  }) async {
    final headers = await _headers();
    headers['X-Idempotency-Key'] = idempotencyKey;
    final res = await _client
        .post(
          Uri.parse('$_baseUrl/admin/data-providers/transactions/${Uri.encodeComponent(id)}/mark-successful'),
          headers: headers,
          body: jsonEncode(<String, dynamic>{
            'reason': reason,
            'evidenceReference': evidenceReference,
            'confirmation': confirmation,
            'deliveryConfirmed': deliveryConfirmed,
            'idempotencyKey': idempotencyKey,
          }),
        )
        .timeout(const Duration(seconds: 30));
    return _decode(res);
  }
}
