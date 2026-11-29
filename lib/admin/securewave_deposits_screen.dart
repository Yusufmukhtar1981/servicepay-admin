import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'admin_api_configuration.dart';

class SecurewaveDepositsApi {
  SecurewaveDepositsApi({http.Client? client, Future<String?> Function()? tokenReader})
      : _client = client ?? http.Client(), _tokenReader = tokenReader ?? _token;
  final http.Client _client;
  final Future<String?> Function() _tokenReader;
  static Future<String?> _token() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString('auth_token') ?? prefs.getString('token') ?? prefs.getString('admin_token');
  }
  Future<Map<String, dynamic>> request({int page = 1, String search = '', String status = '',
    String? reconcileId, String? reason}) async {
    final token = (await _tokenReader())?.replaceFirst(RegExp(r'^Bearer\s+', caseSensitive: false), '').trim();
    if (token == null || token.isEmpty) throw Exception('Sign in to view deposit records.');
    final uri = Uri.parse('${AdminApiConfiguration.baseUrl}/admin/securewave-deposits'
        '${reconcileId == null ? '' : '/${Uri.encodeComponent(reconcileId)}/reconcile'}')
        .replace(queryParameters: reconcileId == null ? {
          'page': '$page', 'limit': '25', if (search.isNotEmpty) 'search': search,
          if (status.isNotEmpty) 'status': status,
        } : null);
    final headers = {'Authorization': 'Bearer $token', 'Accept': 'application/json',
      'Content-Type': 'application/json'};
    final response = await (reconcileId == null
        ? _client.get(uri, headers: headers)
        : _client.post(uri, headers: headers, body: jsonEncode({'confirm': true, 'reason': reason})))
        .timeout(const Duration(seconds: 45));
    final data = jsonDecode(response.body) as Map<String, dynamic>;
    if (response.statusCode < 200 || response.statusCode >= 300 || data['success'] != true) {
      throw Exception(data['message'] ?? 'Deposit request failed. No successful credit has been confirmed.');
    }
    return data;
  }
  void dispose() => _client.close();
}

class SecurewaveDepositsScreen extends StatefulWidget {
  const SecurewaveDepositsScreen({super.key, this.api});
  final SecurewaveDepositsApi? api;
  @override
  State<SecurewaveDepositsScreen> createState() => _SecurewaveDepositsScreenState();
}

class _SecurewaveDepositsScreenState extends State<SecurewaveDepositsScreen> {
  late final _api = widget.api ?? SecurewaveDepositsApi();
  final _search = TextEditingController();
  List<Map<String, dynamic>> _rows = [];
  int _page = 1, _pages = 0, _total = 0;
  String _status = '';
  String? _error;
  bool _loading = true, _recovering = false;
  @override
  void initState() { super.initState(); _load(); }
  @override
  void dispose() { _search.dispose(); if (widget.api == null) _api.dispose(); super.dispose(); }
  String _message(Object error) => error.toString().replaceFirst('Exception: ', '');
  Future<void> _load() async {
    setState(() { _loading = true; _error = null; });
    try {
      final result = await _api.request(page: _page, search: _search.text.trim(), status: _status);
      if (!mounted) return;
      setState(() {
        _rows = (result['deposits'] as List).map((row) => Map<String, dynamic>.from(row as Map)).toList();
        final pagination = result['pagination'] as Map;
        _total = (pagination['total'] as num).toInt();
        _pages = (pagination['pages'] as num).toInt();
      });
    } catch (error) { if (mounted) setState(() => _error = _message(error)); }
    finally { if (mounted) setState(() => _loading = false); }
  }
  Future<void> _recover(Map<String, dynamic> row) async {
    if (_recovering) return;
    final reason = TextEditingController();
    final approved = await showDialog<bool>(context: context, builder: (context) => AlertDialog(
      title: const Text('Recover confirmed deposit'),
      content: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
        const Text('This re-verifies the original provider signature and recipient mapping. '
            'It cannot change an amount or destination. Already credited deposits cannot be credited again. '
            'Unsigned historical records require SecureWave redelivery.'),
        const SizedBox(height: 16),
        TextField(controller: reason, maxLength: 500, decoration: const InputDecoration(labelText: 'Reason (10–500 characters)')),
      ])),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
        FilledButton(onPressed: () {
          if (reason.text.trim().length >= 10) Navigator.pop(context, true);
        }, child: const Text('Verify and recover')),
      ],
    ));
    final note = reason.text.trim();
    // Let the closing dialog detach its text field before disposing the controller.
    await Future<void>.delayed(const Duration(milliseconds: 250));
    reason.dispose();
    if (approved != true || !mounted) return;
    setState(() => _recovering = true);
    try {
      final result = await _api.request(reconcileId: row['id'].toString(), reason: note);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(result['message'].toString())));
      await _load();
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(_message(error))));
    } finally { if (mounted) setState(() => _recovering = false); }
  }
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('SecureWave deposits'), actions: [
      IconButton(onPressed: _loading || _recovering ? null : _load, icon: const Icon(Icons.refresh), tooltip: 'Refresh'),
    ]),
    body: ListView(padding: const EdgeInsets.all(16), children: [
      const Text('Provider-confirmed wallet funding', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700)),
      const SizedBox(height: 8),
      const Text('Received notifications, processing status and controlled recovery. '
          'Pending, failed or unverifiable provider payments never authorize a wallet credit.'),
      const SizedBox(height: 16),
      TextField(controller: _search, onSubmitted: (_) { _page = 1; _load(); },
        decoration: InputDecoration(labelText: 'Provider reference or virtual account',
          suffixIcon: IconButton(icon: const Icon(Icons.search), onPressed: () { _page = 1; _load(); }))),
      const SizedBox(height: 12),
      DropdownButtonFormField<String>(value: _status, isExpanded: true,
        decoration: const InputDecoration(labelText: 'Processing status'),
        items: ['', 'RECEIVED', 'PROCESSING', 'PROCESSED', 'FAILED', 'IGNORED'].map((value) =>
          DropdownMenuItem(value: value, child: Text(value.isEmpty ? 'All statuses' : value))).toList(),
        onChanged: _loading ? null : (value) { setState(() { _status = value!; _page = 1; }); _load(); }),
      const SizedBox(height: 16),
      if (_loading) const Center(child: CircularProgressIndicator())
      else if (_error != null) Column(children: [Text(_error!), TextButton(onPressed: _load, child: const Text('Retry'))])
      else ...[
        Text('$_total deposit notifications'),
        if (_rows.isEmpty) const Padding(padding: EdgeInsets.all(24), child: Text('No deposit notifications found.')),
        ..._rows.map((row) => Card(child: Padding(padding: const EdgeInsets.all(16), child: Column(
          crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${row['customerName']}', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            SelectableText('${row['currency']} ${row['amount']}  •  ${row['status']}\n'
                'Wallet credited: ${row['walletCreditedAmount']}\n'
                'Virtual account: ${row['virtualAccountNumber'] ?? 'Not matched'}\n'
                'Reference: ${row['reference']}\n'
                'Bank reference: ${row['providerReference'] ?? 'Not supplied'}\n'
                'Provider status: ${row['providerStatus'] ?? 'Not supplied'}\n'
                'Received: ${row['receivedAt']}\n'
                'Processed: ${row['processedAt'] ?? 'Not processed'}'),
            const SizedBox(height: 8), Text('${row['processingMessage']}'),
            if (['FAILED', 'RECEIVED', 'PROCESSING'].contains(row['status']))
              Padding(padding: const EdgeInsets.only(top: 12), child: OutlinedButton.icon(
                onPressed: _recovering ? null : () => _recover(row), icon: const Icon(Icons.verified_user_outlined),
                label: const Text('Verify original receipt and recover'))),
          ],
        )))),
        Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          TextButton(onPressed: _page <= 1 ? null : () { _page--; _load(); }, child: const Text('Previous')),
          Text('$_page / ${_pages == 0 ? 1 : _pages}'),
          TextButton(onPressed: _page >= _pages ? null : () { _page++; _load(); }, child: const Text('Next')),
        ]),
      ],
    ]),
  );
}
