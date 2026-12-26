import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import 'admin_api_configuration.dart';

const Color _brand = Color(0xFF0B6E4F);

/// Open order calls for Delivery Managers.
class RiderNetworkApi {
  RiderNetworkApi({
    required this.tokenLoader,
    http.Client? client,
    this.base = '${AdminApiConfiguration.baseUrl}/rider-network',
  }) : client = client ?? http.Client();

  final Future<String?> Function() tokenLoader;
  final http.Client client;
  final String base;

  static Map<String, dynamic> parse(http.Response response) {
    Map<String, dynamic> body = <String, dynamic>{};
    try {
      final dynamic decoded = jsonDecode(response.body);
      if (decoded is Map) body = Map<String, dynamic>.from(decoded);
    } catch (_) {}
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw StateError('${body['message'] ?? 'Request failed (${response.statusCode}).'}');
    }
    final dynamic data = body['data'];
    return data is Map ? Map<String, dynamic>.from(data) : body;
  }

  static String message(Object error) => error is StateError
      ? error.message
      : 'Unable to reach ServicePay. Check your connection and try again.';

  Future<Map<String, String>> _headers() async => <String, String>{
        'Accept': 'application/json',
        'Content-Type': 'application/json',
        'Authorization': 'Bearer ${await tokenLoader() ?? ''}',
      };

  Future<Map<String, dynamic>> get(String path) async => parse(await client
      .get(Uri.parse('$base$path'), headers: await _headers())
      .timeout(const Duration(seconds: 30)));

  Future<Map<String, dynamic>> post(String path, Map<String, dynamic> body) async => parse(await client
      .post(Uri.parse('$base$path'), headers: await _headers(), body: jsonEncode(body))
      .timeout(const Duration(seconds: 30)));
}

List<Map<String, dynamic>> _rows(dynamic value) => value is List
    ? value.whereType<Map>().map((Map m) => Map<String, dynamic>.from(m)).toList()
    : <Map<String, dynamic>>[];

/// Paid online orders waiting for a rider. Only areas are shown until accepted.
class OpenOrdersScreen extends StatefulWidget {
  const OpenOrdersScreen({super.key, required this.api, this.manager = false});

  final RiderNetworkApi api;
  final bool manager;

  @override
  State<OpenOrdersScreen> createState() => _OpenOrdersScreenState();
}

class _OpenOrdersScreenState extends State<OpenOrdersScreen> {
  List<Map<String, dynamic>> _orders = <Map<String, dynamic>>[];
  List<Map<String, dynamic>> _riders = <Map<String, dynamic>>[];
  bool _online = true;
  bool _loading = true;
  String? _error;
  String? _accepting;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _load();
    _timer = Timer.periodic(const Duration(seconds: 20), (_) {
      if (mounted && _accepting == null && ModalRoute.of(context)?.isCurrent == true) _load();
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final Map<String, dynamic> data = await widget.api.get('/marketplace');
      if (!mounted) return;
      setState(() {
        _orders = _rows(data['orders']);
        _riders = _rows(data['riders']);
        _online = data['online'] != false;
        _error = null;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = RiderNetworkApi.message(e);
        _loading = false;
      });
    }
  }

  Future<void> _accept(Map<String, dynamic> order) async {
    String? riderId;
    if (widget.manager) {
      final String? choice = await showDialog<String>(
        context: context,
        builder: (BuildContext context) => SimpleDialog(
          title: const Text('Take order for your office'),
          children: <Widget>[
            SimpleDialogOption(onPressed: () => Navigator.pop(context, ''), child: const Text('Assign a rider later')),
            for (final Map<String, dynamic> rider in _riders)
              SimpleDialogOption(
                onPressed: () => Navigator.pop(context, '${rider['_id']}'),
                child: Text('${rider['fullName'] ?? rider['riderId']} (online)'),
              ),
          ],
        ),
      );
      if (choice == null) return;
      riderId = choice.isEmpty ? null : choice;
    }
    setState(() => _accepting = '${order['_id']}');
    String result = 'Order accepted.';
    try {
      await widget.api.post('/marketplace/${order['_id']}/accept', <String, dynamic>{if (riderId != null) 'riderId': riderId});
    } catch (e) {
      result = RiderNetworkApi.message(e);
    }
    if (!mounted) return;
    setState(() => _accepting = null);
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(result)));
    await _load();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Available Orders'), actions: <Widget>[
          IconButton(tooltip: 'Refresh', onPressed: _load, icon: const Icon(Icons.refresh)),
        ]),
        body: _loading
            ? const Center(child: CircularProgressIndicator())
            : ListView(padding: const EdgeInsets.all(12), children: <Widget>[
                if (_error != null) Card(child: ListTile(title: Text(_error!))),
                if (_error == null && !_online) const Card(child: ListTile(title: Text('You are offline. Go online to see available orders.'))),
                if (_error == null && _online && _orders.isEmpty)
                  const Card(child: ListTile(title: Text('No orders are waiting in your area right now.'))),
                for (final Map<String, dynamic> order in _orders)
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
                        Text('${order['pickupArea']}  →  ${order['destinationArea']}', style: const TextStyle(fontWeight: FontWeight.w800)),
                        const SizedBox(height: 6),
                        Text('${order['packageCategory']}'.replaceAll('_', ' ')),
                        Text('Fee: ₦${order['deliveryFee']}', style: const TextStyle(color: _brand, fontWeight: FontWeight.w800)),
                        const Text('Distance: not available'),
                        Text('Created: ${(DateTime.tryParse('${order['createdAt']}')?.toLocal().toString() ?? '').split('.').first}'),
                        const SizedBox(height: 8),
                        SizedBox(
                          width: double.infinity,
                          child: FilledButton(
                            onPressed: _accepting != null ? null : () => _accept(order),
                            child: Text(_accepting == '${order['_id']}' ? 'Please wait…' : 'Accept Order'),
                          ),
                        ),
                      ]),
                    ),
                  ),
              ]),
      );
}
