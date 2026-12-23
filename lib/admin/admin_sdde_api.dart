import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

class AdminSddeApi {
  AdminSddeApi({
    String? baseUrl,
    http.Client? client,
    Future<String?> Function()? tokenLoader,
  })  : _baseUrl = (baseUrl ?? 'https://api.servicepay.ng/api/sdde').replaceAll(RegExp(r'/+$'), ''),
        _client = client ?? http.Client(),
        _tokenLoader = tokenLoader ?? _defaultTokenLoader;

  static Future<String?> _defaultTokenLoader() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString('token') ?? prefs.getString('auth_token');
  }

  final String _baseUrl;
  final http.Client _client;
  final Future<String?> Function() _tokenLoader;

  Uri _uri(String path, [Map<String, String>? query]) =>
      Uri.parse('$_baseUrl$path').replace(queryParameters: query);

  Future<Map<String, String>> _headers() async {
    final String? token = await _tokenLoader();
    return <String, String>{
      'Content-Type': 'application/json',
      'Accept': 'application/json',
      if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token',
    };
  }

  dynamic _decode(http.Response res) {
    final dynamic body = res.body.isNotEmpty ? jsonDecode(res.body) : <String, dynamic>{};
    if (res.statusCode < 200 || res.statusCode >= 300) {
      final String msg = body is Map && body['message'] != null
          ? body['message'].toString()
          : 'SDDE request failed (${res.statusCode})';
      throw Exception(msg);
    }
    return body is Map && body.containsKey('data') ? body['data'] : body;
  }

  Future<Map<String, dynamic>> getOverview({String mode = 'SANDBOX'}) async {
    final res = await _client.get(_uri('/overview', <String, String>{'mode': mode}), headers: await _headers());
    return Map<String, dynamic>.from(_decode(res) as Map);
  }

  Future<Map<String, dynamic>> updateSettings(Map<String, dynamic> patch) async {
    final res = await _client.patch(_uri('/settings'), headers: await _headers(), body: jsonEncode(patch));
    return Map<String, dynamic>.from(_decode(res) as Map);
  }

  Future<List<Map<String, dynamic>>> getInventory({String mode = 'SANDBOX'}) async {
    final res = await _client.get(_uri('/inventory', <String, String>{'mode': mode}), headers: await _headers());
    final data = _decode(res);
    return data is List ? data.whereType<Map>().map((m) => Map<String, dynamic>.from(m)).toList() : <Map<String, dynamic>>[];
  }

  Future<Map<String, dynamic>> createInventory(Map<String, dynamic> payload) async {
    final res = await _client.post(_uri('/inventory'), headers: await _headers(), body: jsonEncode(payload));
    return Map<String, dynamic>.from(_decode(res) as Map);
  }

  Future<Map<String, dynamic>> reconcileInventory(String id, Map<String, dynamic> payload) async {
    final res = await _client.post(_uri('/inventory/$id/reconcile'), headers: await _headers(), body: jsonEncode(payload));
    return Map<String, dynamic>.from(_decode(res) as Map);
  }

  Future<List<Map<String, dynamic>>> getSimDevices({String mode = 'SANDBOX'}) async {
    final res = await _client.get(_uri('/sim-devices', <String, String>{'mode': mode}), headers: await _headers());
    final data = _decode(res);
    return data is List ? data.whereType<Map>().map((m) => Map<String, dynamic>.from(m)).toList() : <Map<String, dynamic>>[];
  }

  Future<Map<String, dynamic>> registerSimDevice(Map<String, dynamic> payload) async {
    final res = await _client.post(_uri('/sim-devices'), headers: await _headers(), body: jsonEncode(payload));
    return Map<String, dynamic>.from(_decode(res) as Map);
  }

  Future<Map<String, dynamic>> updateSimDevice(String id, Map<String, dynamic> patch) async {
    final res = await _client.patch(_uri('/sim-devices/$id'), headers: await _headers(), body: jsonEncode(patch));
    return Map<String, dynamic>.from(_decode(res) as Map);
  }

  Future<Map<String, dynamic>> rotateSimDeviceToken(String id) async {
    final res = await _client.post(_uri('/sim-devices/$id/rotate-token'), headers: await _headers());
    return Map<String, dynamic>.from(_decode(res) as Map);
  }

  Future<Map<String, dynamic>> revokeSimDevice(String id, {String reason = ''}) async {
    final res = await _client.post(
      _uri('/sim-devices/$id/revoke'),
      headers: await _headers(),
      body: jsonEncode(<String, dynamic>{'reason': reason}),
    );
    return Map<String, dynamic>.from(_decode(res) as Map);
  }

  Future<List<Map<String, dynamic>>> getSimDeviceLogs(String id) async {
    final res = await _client.get(_uri('/sim-devices/$id/logs'), headers: await _headers());
    final data = _decode(res);
    return data is List ? data.whereType<Map>().map((m) => Map<String, dynamic>.from(m)).toList() : <Map<String, dynamic>>[];
  }

  Future<List<Map<String, dynamic>>> getPricing({String mode = 'SANDBOX'}) async {
    final res = await _client.get(_uri('/pricing', <String, String>{'mode': mode}), headers: await _headers());
    final data = _decode(res);
    return data is List ? data.whereType<Map>().map((m) => Map<String, dynamic>.from(m)).toList() : <Map<String, dynamic>>[];
  }

  Future<Map<String, dynamic>> upsertPricing(Map<String, dynamic> payload) async {
    final res = await _client.post(_uri('/pricing'), headers: await _headers(), body: jsonEncode(payload));
    return Map<String, dynamic>.from(_decode(res) as Map);
  }

  Future<Map<String, dynamic>> updatePricingStatus(String id, Map<String, dynamic> patch) async {
    final res = await _client.patch(_uri('/pricing/$id'), headers: await _headers(), body: jsonEncode(patch));
    return Map<String, dynamic>.from(_decode(res) as Map);
  }

  Future<Map<String, dynamic>> getProfitReport({String mode = 'SANDBOX', String period = 'monthly'}) async {
    final res = await _client.get(
      _uri('/profit-report', <String, String>{'mode': mode, 'period': period}),
      headers: await _headers(),
    );
    return Map<String, dynamic>.from(_decode(res) as Map);
  }

  Future<List<Map<String, dynamic>>> getTransactions({String mode = 'SANDBOX', String? status}) async {
    final q = <String, String>{'mode': mode, if (status != null && status.isNotEmpty) 'status': status};
    final res = await _client.get(_uri('/transactions', q), headers: await _headers());
    final data = _decode(res);
    return data is List ? data.whereType<Map>().map((m) => Map<String, dynamic>.from(m)).toList() : <Map<String, dynamic>>[];
  }

  Future<Map<String, dynamic>> simulateSandboxPurchase(Map<String, dynamic> payload) async {
    final res = await _client.post(_uri('/sandbox/simulate-purchase'), headers: await _headers(), body: jsonEncode(payload));
    return Map<String, dynamic>.from(_decode(res) as Map);
  }

  Future<Map<String, dynamic>> requeryTransaction(String id) async {
    final res = await _client.post(_uri('/transactions/$id/requery'), headers: await _headers());
    return Map<String, dynamic>.from(_decode(res) as Map);
  }

  Future<Map<String, dynamic>> refundTransaction(String id, String reason) async {
    final res = await _client.post(_uri('/transactions/$id/refund'), headers: await _headers(), body: jsonEncode(<String, dynamic>{'reason': reason}));
    return Map<String, dynamic>.from(_decode(res) as Map);
  }

  Future<Map<String, dynamic>> markSuccessful(String id, String evidence) async {
    final res = await _client.post(_uri('/transactions/$id/mark-successful'), headers: await _headers(), body: jsonEncode(<String, dynamic>{'evidence': evidence}));
    return Map<String, dynamic>.from(_decode(res) as Map);
  }

  Future<List<Map<String, dynamic>>> getResellers() async {
    final res = await _client.get(_uri('/resellers'), headers: await _headers());
    final data = _decode(res);
    return data is List ? data.whereType<Map>().map((m) => Map<String, dynamic>.from(m)).toList() : <Map<String, dynamic>>[];
  }

  Future<Map<String, dynamic>> createReseller(Map<String, dynamic> payload) async {
    final res = await _client.post(_uri('/resellers'), headers: await _headers(), body: jsonEncode(payload));
    return Map<String, dynamic>.from(_decode(res) as Map);
  }

  Future<List<Map<String, dynamic>>> getAuditLogs() async {
    final res = await _client.get(_uri('/audit-logs'), headers: await _headers());
    final data = _decode(res);
    return data is List ? data.whereType<Map>().map((m) => Map<String, dynamic>.from(m)).toList() : <Map<String, dynamic>>[];
  }

  // ---------- Real Transfer Lab ----------
  Future<Map<String, dynamic>> getRealLab() async {
    final res = await _client.get(_uri('/real-lab'), headers: await _headers());
    return Map<String, dynamic>.from(_decode(res) as Map);
  }

  Future<void> updateRealLabControls(Map<String, dynamic> patch) async {
    _decode(await _client.patch(_uri('/real-lab/controls'), headers: await _headers(), body: jsonEncode(patch)));
  }

  Future<void> addRealRecipient(String label, String phone) async {
    _decode(await _client.post(_uri('/real-lab/recipients'),
        headers: await _headers(), body: jsonEncode(<String, String>{'label': label, 'phone': phone})));
  }

  Future<void> removeRealRecipient(String id) async {
    _decode(await _client.delete(_uri('/real-lab/recipients/$id'), headers: await _headers()));
  }

  Future<void> saveRealInventory(Map<String, dynamic> payload) async {
    _decode(await _client.put(_uri('/real-lab/inventory'), headers: await _headers(), body: jsonEncode(payload)));
  }

  Future<Map<String, dynamic>> createRealTransfer(Map<String, dynamic> payload) async {
    final res = await _client.post(_uri('/real-lab/transfers'), headers: await _headers(), body: jsonEncode(payload));
    return Map<String, dynamic>.from(_decode(res) as Map);
  }

  Future<void> cancelRealTransfer(String id) async {
    _decode(await _client.post(_uri('/real-lab/transfers/$id/cancel'), headers: await _headers()));
  }

  Future<void> resolveRealTransfer(String id, Map<String, dynamic> payload) async {
    _decode(await _client.post(_uri('/real-lab/transfers/$id/resolve'),
        headers: await _headers(), body: jsonEncode(payload)));
  }

  Future<String> getRealEvidence(String id) async {
    final res = await _client.get(_uri('/real-lab/transfers/$id/evidence'), headers: await _headers());
    return '${(_decode(res) as Map)['jpegBase64'] ?? ''}';
  }

  Future<Map<String, dynamic>> getRealAnalytics(String from, String to) async {
    final res = await _client.get(_uri('/real-lab/analytics', <String, String>{'from': from, 'to': to}), headers: await _headers());
    return Map<String, dynamic>.from(_decode(res) as Map);
  }

  Future<Map<String, dynamic>> getShadowRouting(String network, int quantityMb) async {
    final res = await _client.get(
        _uri('/real-lab/shadow-routing', <String, String>{'network': network, 'quantityMb': '$quantityMb'}),
        headers: await _headers());
    return Map<String, dynamic>.from(_decode(res) as Map);
  }

  Future<void> saveShadowRules(Map<String, dynamic> rules) async {
    _decode(await _client.put(_uri('/real-lab/shadow-routing'), headers: await _headers(), body: jsonEncode(rules)));
  }

  Future<void> explainAdjustment(String inventoryId, String movementId, String note) async {
    _decode(await _client.post(_uri('/real-lab/inventory/$inventoryId/adjustments/$movementId/explain'),
        headers: await _headers(), body: jsonEncode(<String, String>{'note': note})));
  }
}
