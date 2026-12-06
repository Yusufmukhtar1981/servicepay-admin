import 'dart:convert';
import 'dart:typed_data';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'admin_api_configuration.dart';

class CentralCustomerRecordsApi {
  CentralCustomerRecordsApi({http.Client? client})
      : _client = client ?? http.Client(), _ownsClient = client == null;
  final http.Client _client;
  final bool _ownsClient;
  Future<String> _token() async {
    final prefs = await SharedPreferences.getInstance();
    for (final key in ['auth_token', 'token', 'admin_token', 'access_token', 'accessToken']) {
      final token = prefs.getString(key)?.trim();
      if (token != null && token.isNotEmpty) {
        return token.replaceFirst(RegExp(r'^Bearer\s+', caseSensitive: false), '');
      }
    }
    throw Exception('Sign in through the secure Admin login.');
  }
  Future<http.Response> request(String path, {Map<String, String>? query,
      Map<String, dynamic>? body}) async {
    final token = await _token();
    final uri = Uri.parse('${AdminApiConfiguration.baseUrl}/admin/central-records/$path')
        .replace(queryParameters: query);
    final response = await (body == null
        ? _client.get(uri, headers: {'Authorization': 'Bearer $token'})
        : _client.post(uri, headers: {'Authorization': 'Bearer $token',
            'Content-Type': 'application/json'}, body: jsonEncode(body)))
        .timeout(const Duration(seconds: 45));
    if (token != await _token()) throw Exception('Your account changed. Reload the records.');
    if (response.statusCode < 200 || response.statusCode >= 300) {
      String message = 'Records request failed (${response.statusCode}).';
      try {
        final data = jsonDecode(response.body);
        if (data is Map && data['message'] is String &&
            (data['message'] as String).length <= 500) { message = data['message'] as String; }
      } catch (_) {}
      throw Exception(message);
    }
    return response;
  }
  Future<Map<String, dynamic>> get(String path, {Map<String, String>? query}) async {
    final response = await request(path, query: query);
    return Map<String, dynamic>.from(jsonDecode(response.body)['data'] as Map);
  }
  Future<Map<String, dynamic>> post(String path, Map<String, dynamic> body) async {
    final response = await request(path, body: body);
    return Map<String, dynamic>.from(jsonDecode(response.body)['data'] as Map);
  }
  Future<Uint8List> statement(String customerId, Map<String, dynamic> body) async {
    final response = await request('customers/${Uri.encodeComponent(customerId)}/statement', body: body);
    final mime = response.headers['content-type'] ?? '';
    if (body['format'] == 'pdf' ? !mime.contains('application/pdf') : !mime.contains('text/csv')) {
      throw Exception('The server did not return the requested statement format.');
    }
    return response.bodyBytes;
  }
  void dispose() { if (_ownsClient) _client.close(); }
}
