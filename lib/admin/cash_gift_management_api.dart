import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'admin_api_configuration.dart';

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

  Future<Map<String, String>> _headers() async {
    String? token;
    if (_tokenLoader != null) {
      token = await _tokenLoader!();
    } else {
      final prefs = await SharedPreferences.getInstance();
      token = prefs.getString('token');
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
    throw Exception(
      body['message']?.toString() ?? 'Request failed (HTTP ${res.statusCode}).',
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
    String startDate = '',
    String endDate = '',
    int page = 1,
  }) async {
    final params = <String, String>{
      'page': page.toString(),
      'limit': '50',
      if (search.trim().isNotEmpty) 'search': search.trim(),
      if (status.isNotEmpty) 'status': status,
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
