import 'dart:convert';
import 'dart:typed_data';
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

  Uri _uri(String path, [Map<String, String>? query]) {
    final cleaned = query == null
        ? null
        : Map<String, String>.fromEntries(
            query.entries.where((e) => e.value.trim().isNotEmpty),
          );
    return Uri.parse('$_baseUrl$path').replace(
      queryParameters: cleaned == null || cleaned.isEmpty ? null : cleaned,
    );
  }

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

  Future<Map<String, dynamic>> getOverview({
    String? q,
    String? status,
    String? state,
    String? lga,
    String? from,
    String? to,
  }) async {
    final res = await _client.get(
      _uri('/overview', <String, String>{
        if (q != null) 'q': q,
        if (status != null) 'status': status,
        if (state != null) 'state': state,
        if (lga != null) 'lga': lga,
        if (from != null) 'from': from,
        if (to != null) 'to': to,
      }),
      headers: await _headers(),
    );
    return Map<String, dynamic>.from(_decode(res) as Map);
  }

  Future<int> getPendingCount() async {
    final res = await _client.get(_uri('/pending-count'), headers: await _headers());
    final data = Map<String, dynamic>.from(_decode(res) as Map);
    return int.tryParse('${data['pendingApplications'] ?? 0}') ?? 0;
  }

  Future<Map<String, dynamic>> getPartnerFullDetails(
    String partnerId, {
    String period = 'all',
    String? from,
    String? to,
  }) async {
    final res = await _client.get(
      _uri('/partners/$partnerId/details', <String, String>{
        'period': period,
        if (from != null) 'from': from,
        if (to != null) 'to': to,
      }),
      headers: await _headers(),
    );
    return Map<String, dynamic>.from(_decode(res) as Map);
  }

  Future<({Uint8List bytes, String contentType})> fetchPartnerDocument(
    String partnerId,
    int docIndex, {
    bool download = false,
  }) async {
    final headers = await _headers();
    headers.remove('Content-Type');
    final res = await _client.get(
      _uri('/partners/$partnerId/documents/$docIndex', download ? <String, String>{'download': '1'} : null),
      headers: headers,
    );
    if (res.statusCode < 200 || res.statusCode >= 300) {
      String msg = 'Unable to load document (${res.statusCode})';
      try {
        final decoded = jsonDecode(res.body);
        if (decoded is Map && decoded['message'] != null) msg = decoded['message'].toString();
      } catch (_) {}
      throw Exception(msg);
    }
    return (
      bytes: res.bodyBytes,
      contentType: res.headers['content-type'] ?? 'application/octet-stream',
    );
  }

  Future<Map<String, dynamic>> updateSettings(Map<String, dynamic> patch) async {
    final res = await _client.patch(_uri('/settings'), headers: await _headers(), body: jsonEncode(patch));
    return Map<String, dynamic>.from(_decode(res) as Map);
  }

  Future<Map<String, dynamic>> createPartner(Map<String, dynamic> payload) async {
    final res = await _client.post(_uri('/partners'), headers: await _headers(), body: jsonEncode(payload));
    return Map<String, dynamic>.from(_decode(res) as Map);
  }

  Future<Map<String, dynamic>> editPartnerDetails(String partnerId, Map<String, dynamic> patch) async {
    final res = await _client.patch(_uri('/partners/$partnerId'), headers: await _headers(), body: jsonEncode(patch));
    return Map<String, dynamic>.from(_decode(res) as Map);
  }

  Future<Map<String, dynamic>> updatePartnerStatus(
    String partnerId,
    String status, {
    String reason = '',
    String? approvalNotes,
    String? temporaryPassword,
    bool generateTemporaryPassword = false,
    int tempPasswordExpiryHours = 24,
    int? freeTrialDays,
    double? platformFeeNgn,
  }) async {
    final res = await _client.patch(
      _uri('/partners/$partnerId/status'),
      headers: await _headers(),
      body: jsonEncode(<String, dynamic>{
        'status': status,
        'reason': reason,
        if (approvalNotes != null) 'approvalNotes': approvalNotes,
        if (temporaryPassword != null && temporaryPassword.isNotEmpty) 'temporaryPassword': temporaryPassword,
        if (generateTemporaryPassword) 'generateTemporaryPassword': true,
        'tempPasswordExpiryHours': tempPasswordExpiryHours,
        if (freeTrialDays != null) 'freeTrialDays': freeTrialDays,
        if (platformFeeNgn != null) 'platformFeeNgn': platformFeeNgn,
      }),
    );
    return Map<String, dynamic>.from(_decode(res) as Map);
  }

  Future<Map<String, dynamic>> requestAdditionalInfo(String partnerId, String note) async {
    final res = await _client.post(
      _uri('/partners/$partnerId/request-info'),
      headers: await _headers(),
      body: jsonEncode(<String, dynamic>{'note': note}),
    );
    return Map<String, dynamic>.from(_decode(res) as Map);
  }

  Future<Map<String, dynamic>> resetPartnerPassword(
    String partnerId, {
    String? temporaryPassword,
    int tempPasswordExpiryHours = 24,
    String reason = '',
  }) async {
    final res = await _client.post(
      _uri('/partners/$partnerId/reset-password'),
      headers: await _headers(),
      body: jsonEncode(<String, dynamic>{
        if (temporaryPassword != null && temporaryPassword.isNotEmpty) 'temporaryPassword': temporaryPassword,
        'tempPasswordExpiryHours': tempPasswordExpiryHours,
        if (reason.isNotEmpty) 'reason': reason,
      }),
    );
    return Map<String, dynamic>.from(_decode(res) as Map);
  }

  Future<Map<String, dynamic>> forcePasswordChange(String partnerId, {String reason = ''}) async {
    final res = await _client.post(
      _uri('/partners/$partnerId/force-password-change'),
      headers: await _headers(),
      body: jsonEncode(<String, dynamic>{'reason': reason}),
    );
    return Map<String, dynamic>.from(_decode(res) as Map);
  }

  Future<Map<String, dynamic>> revokePartnerSessions(String partnerId, {String reason = ''}) async {
    final res = await _client.post(
      _uri('/partners/$partnerId/revoke-sessions'),
      headers: await _headers(),
      body: jsonEncode(<String, dynamic>{'reason': reason}),
    );
    return Map<String, dynamic>.from(_decode(res) as Map);
  }

  Future<Map<String, dynamic>> updateBilling(String partnerId, Map<String, dynamic> patch) async {
    final res = await _client.patch(
      _uri('/partners/$partnerId/billing'),
      headers: await _headers(),
      body: jsonEncode(patch),
    );
    return Map<String, dynamic>.from(_decode(res) as Map);
  }

  Future<Map<String, dynamic>> sendPartnerNotification(String partnerId, {required String title, required String message}) async {
    final res = await _client.post(
      _uri('/partners/$partnerId/notify'),
      headers: await _headers(),
      body: jsonEncode(<String, dynamic>{'title': title, 'message': message}),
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
