import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

class AdminLogisticsPartnersApi {
  AdminLogisticsPartnersApi({
    String? baseUrl,
    http.Client? client,
    Future<String?> Function()? tokenLoader,
  })  : _baseUrl = (baseUrl ?? 'https://api.servicepay.ng/api/logistics-partners/admin').replaceAll(RegExp(r'/+$'), ''),
        _client = client ?? http.Client(),
        _tokenLoader = tokenLoader ?? _defaultTokenLoader;

  final String _baseUrl;
  final http.Client _client;
  final Future<String?> Function()? _tokenLoader;

  static Future<String?> _defaultTokenLoader() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString('token') ?? prefs.getString('auth_token');
  }

  Uri _uri(String path, [Map<String, String>? query]) =>
      Uri.parse('$_baseUrl$path').replace(queryParameters: query);

  Future<Map<String, String>> _headers() async {
    final String? token = await _tokenLoader?.call();
    return <String, String>{
      'Content-Type': 'application/json',
      'Accept': 'application/json',
      if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token',
    };
  }

  dynamic _decode(http.Response res) {
    final dynamic body = res.body.isNotEmpty ? jsonDecode(res.body) : <String, dynamic>{};
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw Exception(body is Map && body['message'] != null ? body['message'].toString() : 'Request failed (${res.statusCode})');
    }
    return body is Map && body.containsKey('data') ? body['data'] : body;
  }

  Future<Map<String, dynamic>> getOverview() async {
    final res = await _client.get(_uri('/overview'), headers: await _headers());
    return Map<String, dynamic>.from(_decode(res) as Map);
  }

  Future<Map<String, dynamic>> updateSettings(Map<String, dynamic> patch) async {
    final res = await _client.patch(_uri('/settings'), headers: await _headers(), body: jsonEncode(patch));
    return Map<String, dynamic>.from(_decode(res) as Map);
  }

  Future<Map<String, dynamic>> createPartner(Map<String, dynamic> payload) async {
    final res = await _client.post(_uri('/partners'), headers: await _headers(), body: jsonEncode(payload));
    return Map<String, dynamic>.from(_decode(res) as Map);
  }

  Future<Map<String, dynamic>> updatePartnerStatus(
    String partnerId,
    String status, {
    String reason = '',
    String? temporaryPassword,
    bool generateTemporaryPassword = false,
  }) async {
    final res = await _client.patch(
      _uri('/partners/$partnerId/status'),
      headers: await _headers(),
      body: jsonEncode(<String, dynamic>{
        'status': status,
        'reason': reason,
        if (temporaryPassword != null && temporaryPassword.isNotEmpty) 'temporaryPassword': temporaryPassword,
        if (generateTemporaryPassword) 'generateTemporaryPassword': true,
      }),
    );
    return Map<String, dynamic>.from(_decode(res) as Map);
  }

  Future<Map<String, dynamic>> resetPartnerPassword(
    String partnerId, {
    String? temporaryPassword,
    int tempPasswordExpiryHours = 72,
  }) async {
    final res = await _client.post(
      _uri('/partners/$partnerId/reset-password'),
      headers: await _headers(),
      body: jsonEncode(<String, dynamic>{
        if (temporaryPassword != null && temporaryPassword.isNotEmpty) 'temporaryPassword': temporaryPassword,
        'tempPasswordExpiryHours': tempPasswordExpiryHours,
      }),
    );
    return Map<String, dynamic>.from(_decode(res) as Map);
  }

  Future<List<Map<String, dynamic>>> getInterstateCollaborations() async {
    final res = await _client.get(_uri('/interstate'), headers: await _headers());
    final d = _decode(res);
    return d is List ? d.whereType<Map>().map((m) => Map<String, dynamic>.from(m)).toList() : <Map<String, dynamic>>[];
  }

  Future<Map<String, dynamic>> addServiceCredits(String partnerId, double amountNgn, {String notes = ''}) async {
    final res = await _client.post(
      _uri('/partners/$partnerId/credits'),
      headers: await _headers(),
      body: jsonEncode(<String, dynamic>{'amountNgn': amountNgn, 'notes': notes}),
    );
    return Map<String, dynamic>.from(_decode(res) as Map);
  }

  Future<Map<String, dynamic>> getRankings({String period = 'monthly'}) async {
    final res = await _client.get(_uri('/rankings', <String, String>{'period': period}), headers: await _headers());
    return Map<String, dynamic>.from(_decode(res) as Map);
  }

  Future<List<Map<String, dynamic>>> getComplaints() async {
    final res = await _client.get(_uri('/complaints'), headers: await _headers());
    final d = _decode(res);
    return d is List ? d.whereType<Map>().map((m) => Map<String, dynamic>.from(m)).toList() : <Map<String, dynamic>>[];
  }

  Future<List<Map<String, dynamic>>> getAuditLogs() async {
    final res = await _client.get(_uri('/audit-logs'), headers: await _headers());
    final d = _decode(res);
    return d is List ? d.whereType<Map>().map((m) => Map<String, dynamic>.from(m)).toList() : <Map<String, dynamic>>[];
  }
}
