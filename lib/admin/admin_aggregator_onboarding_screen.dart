import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

/// Read-only Head Office view of every Aggregator's onboarding performance.
class AdminAggregatorOnboardingScreen extends StatefulWidget {
  const AdminAggregatorOnboardingScreen(
      {super.key, this.client, this.tokenLoader});

  final http.Client? client;
  final Future<String?> Function()? tokenLoader;

  @override
  State<AdminAggregatorOnboardingScreen> createState() =>
      _AdminAggregatorOnboardingScreenState();
}

class _AdminAggregatorOnboardingScreenState
    extends State<AdminAggregatorOnboardingScreen> {
  static const String _base = String.fromEnvironment(
      'SERVICEPAY_API_BASE_URL',
      defaultValue: 'https://api.servicepay.ng/api');
  static const Color _green = Color(0xFF08783E);

  late final http.Client _client = widget.client ?? http.Client();
  final TextEditingController _search = TextEditingController();
  String _period = 'MONTHLY';
  DateTimeRange? _range;
  int _page = 1;
  int _request = 0;
  bool _loading = true;
  String _error = '';
  Map<String, dynamic> _data = <String, dynamic>{};

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<String?> _token() async {
    if (widget.tokenLoader != null) return widget.tokenLoader!();
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    for (final String key in const <String>['auth_token', 'admin_token', 'token']) {
      final String? value = prefs.getString(key);
      if (value != null && value.trim().isNotEmpty) return value.trim();
    }
    return null;
  }

  String _day(DateTime value) => value.toIso8601String().substring(0, 10);

  Future<void> _load({int page = 1}) async {
    final int request = ++_request;
    setState(() {
      _loading = true;
      _error = '';
      _page = page;
    });
    try {
      final String? token = await _token();
      if (token == null) throw const FormatException('Please sign in again.');
      final Uri uri = Uri.parse('$_base/admin/onboarding/aggregators')
          .replace(queryParameters: <String, String>{
        'period': _period,
        'page': '$page',
        'limit': '25',
        if (_search.text.trim().isNotEmpty) 'search': _search.text.trim(),
        if (_period == 'CUSTOM' && _range != null) 'from': _day(_range!.start),
        if (_period == 'CUSTOM' && _range != null) 'to': _day(_range!.end),
      });
      final http.Response response = await _client.get(uri, headers: {
        'Accept': 'application/json',
        'Authorization': 'Bearer $token',
      }).timeout(const Duration(seconds: 45));
      final dynamic body = jsonDecode(response.body);
      if (response.statusCode != 200 || body['success'] != true) {
        throw FormatException(
            body['message']?.toString() ?? 'Unable to load the report.');
      }
      if (!mounted || request != _request) return;
      setState(() {
        _data = Map<String, dynamic>.from(body as Map);
        _loading = false;
      });
    } catch (error) {
      if (!mounted || request != _request) return;
      setState(() {
        _data = <String, dynamic>{};
        _loading = false;
        _error = error is FormatException
            ? error.message
            : 'Unable to load the report.';
      });
    }
  }

  Future<void> _choose(String period) async {
    if (period == 'CUSTOM') {
      final DateTimeRange? picked = await showDateRangePicker(
        context: context,
        firstDate: DateTime(2024),
        lastDate: DateTime.now(),
        initialDateRange: _range,
      );
      if (picked == null) return;
      _range = picked;
    }
    _period = period;
    _load();
  }

  Widget _stat(String label, dynamic value) => SizedBox(
        width: 190,
        child: Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(label, style: const TextStyle(fontSize: 12)),
                const SizedBox(height: 6),
                Text('${value ?? 0}',
                    style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                        color: _green)),
              ],
            ),
          ),
        ),
      );

  Widget _aggregator(Map<String, dynamic> row) {
    final List<dynamic> issues = row['territoryIssues'] as List? ?? <dynamic>[];
    return Card(
      child: ListTile(
        title: Text('${row['fullName']} · ${row['status']}'),
        subtitle: Text(
            '${row['phone']} · ${row['state']} · ${row['zone']}\n'
            'New ${row['newCustomers']} · Total ${row['totalCustomers']} · '
            'Invited ${row['invitations']} · Pending ${row['pendingActivations']}\n'
            'Active ${row['activeCustomers']} · Successful transactions ${row['successfulTransactions']} · '
            'Volume ₦${row['transactionVolume']}'
            '${issues.isEmpty ? '' : '\nFix territory: ${issues.join('; ')}'}'),
        isThreeLine: true,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final Map<String, dynamic> totals = _data['totals'] is Map
        ? Map<String, dynamic>.from(_data['totals'] as Map)
        : <String, dynamic>{};
    final List<dynamic> rows = _data['aggregators'] as List? ?? <dynamic>[];
    final int total = (_data['total'] as num?)?.toInt() ?? 0;
    final int pages = total == 0 ? 1 : (total / 25).ceil();
    return Scaffold(
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: <Widget>[
          const Text('Aggregator Onboarding',
              style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
          const SizedBox(height: 10),
          Wrap(spacing: 8, runSpacing: 8, children: <Widget>[
            for (final MapEntry<String, String> option
                in const <String, String>{
              'DAILY': 'Daily',
              'WEEKLY': 'Weekly',
              'MONTHLY': 'Monthly',
              'YEARLY': 'Yearly',
              'CUSTOM': 'Custom dates',
            }.entries)
              ChoiceChip(
                label: Text(option.value),
                selected: _period == option.key,
                onSelected: (_) => _choose(option.key),
              ),
          ]),
          if (_period == 'CUSTOM' && _range != null)
            Text('${_day(_range!.start)} to ${_day(_range!.end)}'),
          const SizedBox(height: 10),
          TextField(
            controller: _search,
            onSubmitted: (_) => _load(),
            decoration: InputDecoration(
              labelText: 'Search Aggregator name, phone, state or zone',
              border: const OutlineInputBorder(),
              suffixIcon: IconButton(
                  onPressed: _load, icon: const Icon(Icons.search)),
            ),
          ),
          const SizedBox(height: 10),
          if (_loading)
            const Center(child: CircularProgressIndicator())
          else if (_error.isNotEmpty) ...<Widget>[
            Text(_error),
            TextButton(
                onPressed: () => _load(page: _page),
                child: const Text('Retry')),
          ] else ...<Widget>[
            Wrap(children: <Widget>[
              _stat('Aggregators', totals['aggregators']),
              _stat('New customers', totals['newCustomers']),
              _stat('Total customers', totals['totalCustomers']),
              _stat('Invitations', totals['invitations']),
              _stat('Pending activations', totals['pendingActivations']),
              _stat('Active customers', totals['activeCustomers']),
              _stat('Successful transactions',
                  totals['successfulTransactions']),
              _stat('Transaction volume (₦)', totals['transactionVolume']),
              _stat('Territory records to fix',
                  totals['aggregatorsWithTerritoryIssues']),
            ]),
            const Text(
                'Active and volume count successful transactions in the selected period. Totals follow your search.'),
            const SizedBox(height: 8),
            if (rows.isEmpty) const Text('No Aggregators found.'),
            for (final dynamic row in rows)
              _aggregator(Map<String, dynamic>.from(row as Map)),
            if (pages > 1)
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: <Widget>[
                  IconButton(
                      onPressed:
                          _page > 1 ? () => _load(page: _page - 1) : null,
                      icon: const Icon(Icons.chevron_left)),
                  Text('Page $_page of $pages'),
                  IconButton(
                      onPressed:
                          _page < pages ? () => _load(page: _page + 1) : null,
                      icon: const Icon(Icons.chevron_right)),
                ],
              ),
          ],
        ],
      ),
    );
  }
}
