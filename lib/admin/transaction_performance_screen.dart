import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'admin_api_configuration.dart';

class TransactionPerformanceScreen extends StatefulWidget {
  const TransactionPerformanceScreen({super.key});

  @override
  State<TransactionPerformanceScreen> createState() =>
      _TransactionPerformanceScreenState();
}

class _TransactionPerformanceScreenState
    extends State<TransactionPerformanceScreen> {
  static const Color _forestDark = Color(0xFF0B3D24);
  static const Color _forestMid = Color(0xFF14532D);
  static const Color _surface = Color(0xFFF4F7F5);
  static const Color _ink = Color(0xFF0F172A);
  static const Color _muted = Color(0xFF64748B);

  String _preset = '7d';
  String _serviceType = 'ALL';
  DateTimeRange? _customRange;
  bool _loading = true;
  String? _error;
  Map<String, dynamic> _data = <String, dynamic>{};

  @override
  void initState() {
    super.initState();
    _load();
  }

  String _fmtDateParam(DateTime dt) =>
      '${dt.year.toString().padLeft(4, '0')}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}';

  String _fmtMs(dynamic raw) {
    if (raw == null) return '—';
    final num n = raw is num ? raw : (num.tryParse(raw.toString()) ?? -1);
    if (n < 0) return '—';
    if (n >= 1000) return '${(n / 1000).toStringAsFixed(2)} s';
    return '${n.round()} ms';
  }

  Future<String?> _readAdminToken() async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    for (final String key in const <String>[
      'auth_token',
      'token',
      'access_token',
      'accessToken',
      'jwt_token',
      'jwt',
      'admin_token',
    ]) {
      final String? v = prefs.getString(key);
      if (v != null && v.trim().isNotEmpty) return v.trim();
    }
    return null;
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final String? token = await _readAdminToken();
      if (token == null || token.trim().isEmpty) {
        throw Exception('Sign in again to view Transaction Performance.');
      }
      final Map<String, String> params = <String, String>{
        'preset': _preset,
        if (_serviceType != 'ALL') 'serviceType': _serviceType,
        if (_preset == 'custom' && _customRange != null) ...<String, String>{
          'startDate': _fmtDateParam(_customRange!.start),
          'endDate': _fmtDateParam(_customRange!.end),
        },
      };
      final String base = AdminApiConfiguration.baseUrl.replaceAll(RegExp(r'/+$'), '');
      final Uri uri = Uri.parse('$base/admin/transaction-performance')
          .replace(queryParameters: params);
      final http.Response res = await http.get(
        uri,
        headers: <String, String>{
          'Accept': 'application/json',
          'Authorization': 'Bearer ${token.trim()}',
        },
      ).timeout(const Duration(seconds: 30));

      final Map<String, dynamic> body =
          res.body.isNotEmpty ? Map<String, dynamic>.from(jsonDecode(res.body) as Map) : <String, dynamic>{};
      if (res.statusCode < 200 || res.statusCode >= 300 || body['success'] != true) {
        throw Exception(body['message']?.toString() ?? 'Unable to load performance analytics.');
      }
      if (!mounted) return;
      setState(() {
        _data = body['data'] is Map
            ? Map<String, dynamic>.from(body['data'] as Map)
            : <String, dynamic>{};
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString().replaceFirst('Exception: ', '');
        _loading = false;
      });
    }
  }

  Future<void> _pickCustomRange() async {
    final DateTime now = DateTime.now();
    final DateTimeRange? picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(now.year - 2),
      lastDate: now,
      initialDateRange: _customRange ??
          DateTimeRange(
            start: now.subtract(const Duration(days: 7)),
            end: now,
          ),
    );
    if (picked != null) {
      setState(() {
        _preset = 'custom';
        _customRange = picked;
      });
      await _load();
    }
  }

  List<Map<String, dynamic>> _listOfMaps(String key) {
    final dynamic raw = _data[key];
    if (raw is! List) return <Map<String, dynamic>>[];
    return raw.whereType<Map>().map((m) => Map<String, dynamic>.from(m)).toList();
  }

  @override
  Widget build(BuildContext context) {
    final Map<String, dynamic> summary = _data['summary'] is Map
        ? Map<String, dynamic>.from(_data['summary'] as Map)
        : <String, dynamic>{};
    final List<Map<String, dynamic>> byType = _listOfMaps('byType');
    final List<Map<String, dynamic>> byProvider = _listOfMaps('byProvider');
    final List<Map<String, dynamic>> daily = _listOfMaps('dailyTrend');
    final List<Map<String, dynamic>> monthly = _listOfMaps('monthlyTrend');
    final List<Map<String, dynamic>> recent = _listOfMaps('recentTransactions');

    return Scaffold(
      backgroundColor: _surface,
      appBar: AppBar(
        backgroundColor: _forestDark,
        foregroundColor: Colors.white,
        title: const Text('Transaction Performance'),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            icon: const Icon(Icons.refresh_rounded),
            onPressed: _load,
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(_error!, textAlign: TextAlign.center),
                      const SizedBox(height: 12),
                      FilledButton(onPressed: _load, child: const Text('Retry')),
                    ],
                  ),
                )
              : ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        for (final entry in const <List<String>>[
                          ['today', 'Today'],
                          ['yesterday', 'Yesterday'],
                          ['7d', 'Last 7 Days'],
                          ['30d', 'Last 30 Days'],
                        ])
                          ChoiceChip(
                            label: Text(entry[1]),
                            selected: _preset == entry[0],
                            onSelected: (_) {
                              setState(() => _preset = entry[0]);
                              _load();
                            },
                          ),
                        OutlinedButton.icon(
                          icon: const Icon(Icons.date_range_rounded, size: 16),
                          label: Text(
                            _preset == 'custom' && _customRange != null
                                ? '${_fmtDateParam(_customRange!.start)} → ${_fmtDateParam(_customRange!.end)}'
                                : 'Custom Range',
                          ),
                          onPressed: _pickCustomRange,
                        ),
                        DropdownButton<String>(
                          value: _serviceType,
                          items: const [
                            'ALL',
                            'AIRTIME',
                            'DATA',
                            'ELECTRICITY',
                            'CABLE',
                            'EXAM_PIN',
                            'TRANSFER',
                            'WALLET_FUNDING',
                          ]
                              .map((t) => DropdownMenuItem(value: t, child: Text('Type: $t')))
                              .toList(),
                          onChanged: (v) {
                            if (v != null) {
                              setState(() => _serviceType = v);
                              _load();
                            }
                          },
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Wrap(
                      spacing: 12,
                      runSpacing: 12,
                      children: [
                        _kpi('Total Transactions', '${summary['totalTransactions'] ?? 0}'),
                        _kpi('Avg Processing', _fmtMs(summary['averageProcessingMs'])),
                        _kpi('Fastest', _fmtMs(summary['fastestMs'])),
                        _kpi('Slowest', _fmtMs(summary['slowestMs'])),
                        _kpi('Avg Provider Time', _fmtMs(summary['averageProviderMs'])),
                        _kpi('Success Rate', '${summary['successRatePct'] ?? 0}%'),
                        _kpi('Pending Rate', '${summary['pendingRatePct'] ?? 0}%'),
                        _kpi('Failed Rate', '${summary['failedRatePct'] ?? 0}%'),
                      ],
                    ),
                    const SizedBox(height: 18),
                    _section(
                      'Performance by Transaction Type',
                      byType.isEmpty
                          ? const Text('No transactions in selected range.', style: TextStyle(color: _muted))
                          : Column(
                              children: byType
                                  .map(
                                    (r) => ListTile(
                                      dense: true,
                                      contentPadding: EdgeInsets.zero,
                                      title: Text('${r['serviceType']} (${r['total']})',
                                          style: const TextStyle(fontWeight: FontWeight.w700)),
                                      subtitle: Text(
                                        'Success: ${r['successRatePct']}% • Pending: ${r['pending']} • Failed: ${r['failed']}',
                                      ),
                                      trailing: Text(
                                        'Avg ${_fmtMs(r['averageProcessingMs'])}',
                                        style: const TextStyle(
                                            fontWeight: FontWeight.w700, color: _forestMid),
                                      ),
                                    ),
                                  )
                                  .toList(),
                            ),
                    ),
                    const SizedBox(height: 14),
                    _section(
                      'Performance by Provider',
                      byProvider.isEmpty
                          ? const Text('No provider records in selected range.', style: TextStyle(color: _muted))
                          : Column(
                              children: byProvider
                                  .map(
                                    (r) => ListTile(
                                      dense: true,
                                      contentPadding: EdgeInsets.zero,
                                      title: Text('${r['provider']} (${r['total']})',
                                          style: const TextStyle(fontWeight: FontWeight.w700)),
                                      subtitle: Text(
                                        'Success: ${r['successRatePct']}% • Provider Avg: ${_fmtMs(r['averageProviderMs'])}',
                                      ),
                                      trailing: Text(
                                        'Total ${_fmtMs(r['averageProcessingMs'])}',
                                        style: const TextStyle(
                                            fontWeight: FontWeight.w700, color: _forestMid),
                                      ),
                                    ),
                                  )
                                  .toList(),
                            ),
                    ),
                    const SizedBox(height: 14),
                    _section(
                      'Daily & Monthly Trends',
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('Daily (WAT)', style: TextStyle(fontWeight: FontWeight.w700)),
                          const SizedBox(height: 6),
                          ...daily.take(10).map(
                                (d) => Padding(
                                  padding: const EdgeInsets.symmetric(vertical: 3),
                                  child: Row(
                                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                    children: [
                                      Text('${d['date']}'),
                                      Text('${d['total']} tx • ${d['successRatePct']}% ok • Avg ${_fmtMs(d['averageProcessingMs'])}'),
                                    ],
                                  ),
                                ),
                              ),
                          const Divider(height: 20),
                          const Text('Monthly', style: TextStyle(fontWeight: FontWeight.w700)),
                          const SizedBox(height: 6),
                          ...monthly.take(6).map(
                                (m) => Padding(
                                  padding: const EdgeInsets.symmetric(vertical: 3),
                                  child: Row(
                                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                    children: [
                                      Text('${m['month']}'),
                                      Text('${m['total']} tx • ${m['successRatePct']}% ok • Avg ${_fmtMs(m['averageProcessingMs'])}'),
                                    ],
                                  ),
                                ),
                              ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    _section(
                      'Recent Individual Transactions',
                      recent.isEmpty
                          ? const Text('No recent transactions.', style: TextStyle(color: _muted))
                          : Column(
                              children: recent
                                  .map(
                                    (t) => ListTile(
                                      dense: true,
                                      contentPadding: EdgeInsets.zero,
                                      title: Text(
                                        '${t['serviceType']} • ${t['reference']}',
                                        style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                                      ),
                                      subtitle: Text(
                                        '${t['status']} • ${t['provider']} • ${t['createdAt'] ?? ''}',
                                        style: const TextStyle(fontSize: 11, color: _muted),
                                      ),
                                      trailing: Text(
                                        _fmtMs(t['processingDurationMs']),
                                        style: const TextStyle(
                                            fontWeight: FontWeight.w700, color: _ink),
                                      ),
                                    ),
                                  )
                                  .toList(),
                            ),
                    ),
                  ],
                ),
    );
  }

  Widget _kpi(String label, String value) => Container(
        width: 170,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: const Color(0xFFE2E8F0)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: const TextStyle(fontSize: 11, color: _muted)),
            const SizedBox(height: 4),
            Text(value,
                style: const TextStyle(
                    fontSize: 18, fontWeight: FontWeight.w800, color: _forestDark)),
          ],
        ),
      );

  Widget _section(String title, Widget child) => Card(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title,
                  style: const TextStyle(
                      fontSize: 15, fontWeight: FontWeight.w800, color: _ink)),
              const SizedBox(height: 10),
              child,
            ],
          ),
        ),
      );
}
