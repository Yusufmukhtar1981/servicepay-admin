import 'package:flutter/material.dart';

import 'admin_permissions.dart';
import 'cash_gift_management_api.dart';
import 'login_screen.dart';

class CashGiftManagementScreen extends StatefulWidget {
  const CashGiftManagementScreen({super.key, this.api});

  final CashGiftAdminApi? api;

  @override
  State<CashGiftManagementScreen> createState() =>
      _CashGiftManagementScreenState();
}

class _CashGiftManagementScreenState extends State<CashGiftManagementScreen> {
  static const Color _forest = Color(0xFF0F3D2E);
  static const Color _emerald = Color(0xFF16A34A);
  static const Color _danger = Color(0xFFDC2626);
  static const Color _amber = Color(0xFFD97706);

  late final CashGiftAdminApi _api = widget.api ?? CashGiftAdminApi();
  final TextEditingController _searchCtrl = TextEditingController();
  final TextEditingController _startDateCtrl = TextEditingController();
  final TextEditingController _endDateCtrl = TextEditingController();

  bool _loading = true;
  bool _savingConfig = false;
  bool _sessionExpired = false;
  String? _error;

  bool _enabled = true;
  Map<String, dynamic> _summary = <String, dynamic>{};
  List<Map<String, dynamic>> _byOccasion = <Map<String, dynamic>>[];
  List<Map<String, dynamic>> _gifts = <Map<String, dynamic>>[];
  List<Map<String, dynamic>> _auditLogs = <Map<String, dynamic>>[];
  String _statusFilter = '';

  @override
  void initState() {
    super.initState();
    _loadAll();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    _startDateCtrl.dispose();
    _endDateCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadAll() async {
    setState(() {
      _loading = true;
      _sessionExpired = false;
      _error = null;
    });
    try {
      final results = await Future.wait<dynamic>(<Future<dynamic>>[
        _api.getOverview(
          startDate: _startDateCtrl.text.trim(),
          endDate: _endDateCtrl.text.trim(),
        ),
        _api.listGifts(
          search: _searchCtrl.text.trim(),
          status: _statusFilter,
          startDate: _startDateCtrl.text.trim(),
          endDate: _endDateCtrl.text.trim(),
        ),
        _api.getAuditLogs(),
      ]);
      if (!mounted) return;
      final ov = results[0] as Map<String, dynamic>;
      final list = results[1] as Map<String, dynamic>;
      final cfg = ov['config'] is Map
          ? Map<String, dynamic>.from(ov['config'] as Map)
          : <String, dynamic>{};
      final analytics = ov['analytics'] is Map
          ? Map<String, dynamic>.from(ov['analytics'] as Map)
          : <String, dynamic>{};
      final rawOcc = analytics['byOccasion'];
      final rawGifts = list['gifts'];

      setState(() {
        _enabled = cfg['enabled'] != false;
        _summary = ov['summary'] is Map
            ? Map<String, dynamic>.from(ov['summary'] as Map)
            : <String, dynamic>{};
        _byOccasion = rawOcc is List
            ? rawOcc
                .whereType<Map>()
                .map((e) => Map<String, dynamic>.from(e))
                .toList()
            : <Map<String, dynamic>>[];
        _gifts = rawGifts is List
            ? rawGifts
                .whereType<Map>()
                .map((e) => Map<String, dynamic>.from(e))
                .toList()
            : <Map<String, dynamic>>[];
        _auditLogs = results[2] as List<Map<String, dynamic>>;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      final isExpired = e is CashGiftAdminApiException && e.isAuthExpired;
      final msg = e is CashGiftAdminApiException
          ? e.message
          : e.toString().replaceFirst(RegExp(r'^Exception:\s*'), '');
      setState(() {
        _sessionExpired = isExpired;
        _error = msg;
        _loading = false;
      });
    }
  }

  Future<void> _signInAgain() async {
    await AdminSessionStore.clearSession();
    if (!mounted) return;
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute<void>(builder: (_) => const AdminLoginScreen()),
      (_) => false,
    );
  }

  Future<void> _toggleEnabled(bool value) async {
    setState(() => _savingConfig = true);
    try {
      await _api.updateConfig(enabled: value);
      if (!mounted) return;
      setState(() {
        _enabled = value;
        _savingConfig = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            value
                ? 'Cash Gift service enabled.'
                : 'Cash Gift service disabled.',
          ),
        ),
      );
      await _loadAll();
    } catch (e) {
      if (!mounted) return;
      final isExpired = e is CashGiftAdminApiException && e.isAuthExpired;
      final msg = e is CashGiftAdminApiException
          ? e.message
          : e.toString().replaceFirst(RegExp(r'^Exception:\s*'), '');
      setState(() {
        _savingConfig = false;
        if (isExpired) {
          _sessionExpired = true;
          _error = msg;
        }
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to update setting: $msg')),
      );
    }
  }

  String _fmtNgn(dynamic raw) {
    final n = (raw is num) ? raw : num.tryParse(raw?.toString() ?? '0') ?? 0;
    final parts = n.toStringAsFixed(0).replaceAllMapped(
      RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'),
      (m) => '${m[1]},',
    );
    return '₦$parts';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF3F8F5),
      appBar: AppBar(
        backgroundColor: _forest,
        foregroundColor: Colors.white,
        title: const Text(
          'Cash Gift Management',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            onPressed: _loadAll,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: _emerald))
          : _error != null
              ? Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 460),
                    child: Container(
                      margin: const EdgeInsets.all(24),
                      padding: const EdgeInsets.all(24),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(color: const Color(0xFFD1E7DD)),
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            _sessionExpired
                                ? Icons.lock_clock_outlined
                                : Icons.error_outline_rounded,
                            size: 42,
                            color: _sessionExpired ? _amber : _danger,
                          ),
                          const SizedBox(height: 12),
                          Text(
                            _sessionExpired
                                ? 'Session Expired'
                                : 'Unable to Load Cash Gift Management',
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w800,
                              color: _forest,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            _error!,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: _sessionExpired
                                  ? const Color(0xFF4B6359)
                                  : _danger,
                              fontSize: 14,
                            ),
                          ),
                          const SizedBox(height: 18),
                          Wrap(
                            spacing: 10,
                            runSpacing: 10,
                            alignment: WrapAlignment.center,
                            children: [
                              if (_sessionExpired)
                                ElevatedButton.icon(
                                  key: const Key('cash_gift_sign_in_again_btn'),
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: _forest,
                                    foregroundColor: Colors.white,
                                  ),
                                  onPressed: _signInAgain,
                                  icon: const Icon(Icons.login_rounded),
                                  label: const Text('Sign In Again'),
                                ),
                              OutlinedButton(
                                onPressed: _loadAll,
                                child: const Text('Retry'),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                )
              : SingleChildScrollView(
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // Service Enable / Disable Control
                      Container(
                        padding: const EdgeInsets.all(18),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(color: const Color(0xFFD1E7DD)),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text(
                                    'ServicePay Cash Gift Service',
                                    style: TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.w800,
                                      color: _forest,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    _enabled
                                        ? 'Enabled for all active ServicePay customers (read-only on customer wallets).'
                                        : 'Disabled — customers cannot send new Cash Gifts.',
                                    style: const TextStyle(
                                      fontSize: 13,
                                      color: Color(0xFF4B6359),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Switch(
                              key: const Key('admin_cash_gift_toggle'),
                              value: _enabled,
                              activeColor: _emerald,
                              onChanged: _savingConfig ? null : _toggleEnabled,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                      // KPI Summary Grid
                      Wrap(
                        spacing: 12,
                        runSpacing: 12,
                        children: [
                          _kpiCard(
                            'Total Gift Volume',
                            _fmtNgn(_summary['totalGiftVolume'] ?? 0),
                            _forest,
                          ),
                          _kpiCard(
                            'Successful Gifts',
                            '${_summary['successfulCount'] ?? 0}',
                            _emerald,
                          ),
                          _kpiCard(
                            'Failed Gifts',
                            '${_summary['failedCount'] ?? 0}',
                            _danger,
                          ),
                          _kpiCard(
                            'Reversed Gifts',
                            '${_summary['reversedCount'] ?? 0}',
                            _amber,
                          ),
                        ],
                      ),
                      if (_byOccasion.isNotEmpty) ...[
                        const SizedBox(height: 16),
                        Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: const Color(0xFFD1E7DD)),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Gift Activity Analytics by Occasion',
                                style: TextStyle(
                                  fontWeight: FontWeight.w800,
                                  color: _forest,
                                  fontSize: 15,
                                ),
                              ),
                              const SizedBox(height: 10),
                              Wrap(
                                spacing: 10,
                                runSpacing: 10,
                                children: _byOccasion
                                    .map(
                                      (o) => Chip(
                                        backgroundColor: const Color(0xFFECFDF5),
                                        label: Text(
                                          '${o['occasion']}: ${o['count']} (${_fmtNgn(o['volume'])})',
                                          style: const TextStyle(
                                            color: _forest,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                      ),
                                    )
                                    .toList(),
                              ),
                            ],
                          ),
                        ),
                      ],
                      const SizedBox(height: 16),
                      // Search & Filters
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: const Color(0xFFD1E7DD)),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Search & Filter Gifts',
                              style: TextStyle(
                                fontWeight: FontWeight.w800,
                                color: _forest,
                                fontSize: 15,
                              ),
                            ),
                            const SizedBox(height: 12),
                            Wrap(
                              spacing: 10,
                              runSpacing: 10,
                              children: [
                                SizedBox(
                                  width: 260,
                                  child: TextField(
                                    key: const Key('admin_cash_gift_search'),
                                    controller: _searchCtrl,
                                    decoration: const InputDecoration(
                                      labelText: 'Phone or Reference',
                                      border: OutlineInputBorder(),
                                      isDense: true,
                                    ),
                                  ),
                                ),
                                SizedBox(
                                  width: 150,
                                  child: TextField(
                                    controller: _startDateCtrl,
                                    decoration: const InputDecoration(
                                      labelText: 'From (YYYY-MM-DD)',
                                      border: OutlineInputBorder(),
                                      isDense: true,
                                    ),
                                  ),
                                ),
                                SizedBox(
                                  width: 150,
                                  child: TextField(
                                    controller: _endDateCtrl,
                                    decoration: const InputDecoration(
                                      labelText: 'To (YYYY-MM-DD)',
                                      border: OutlineInputBorder(),
                                      isDense: true,
                                    ),
                                  ),
                                ),
                                ElevatedButton.icon(
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: _emerald,
                                    foregroundColor: Colors.white,
                                  ),
                                  onPressed: _loadAll,
                                  icon: const Icon(Icons.search_rounded),
                                  label: const Text('Apply'),
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            Wrap(
                              spacing: 8,
                              children: <String>[
                                '',
                                'SUCCESS',
                                'FAILED',
                                'REVERSED',
                              ].map((st) {
                                final selected = _statusFilter == st;
                                return ChoiceChip(
                                  label: Text(st.isEmpty ? 'All' : st),
                                  selected: selected,
                                  selectedColor: _emerald,
                                  labelStyle: TextStyle(
                                    color: selected ? Colors.white : _forest,
                                    fontWeight: FontWeight.w700,
                                  ),
                                  onSelected: (_) {
                                    setState(() => _statusFilter = st);
                                    _loadAll();
                                  },
                                );
                              }).toList(),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                      // All Gifts List
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: const Color(0xFFD1E7DD)),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Cash Gifts (${_gifts.length})',
                              style: const TextStyle(
                                fontWeight: FontWeight.w800,
                                color: _forest,
                                fontSize: 15,
                              ),
                            ),
                            const SizedBox(height: 10),
                            if (_gifts.isEmpty)
                              const Padding(
                                padding: EdgeInsets.symmetric(vertical: 16),
                                child: Text('No Cash Gifts match your filter.'),
                              )
                            else
                              ..._gifts.map((g) {
                                final st =
                                    (g['status']?.toString() ?? '').toUpperCase();
                                final color = st == 'SUCCESS'
                                    ? _emerald
                                    : st == 'REVERSED'
                                        ? _amber
                                        : _danger;
                                return ListTile(
                                  contentPadding: EdgeInsets.zero,
                                  title: Text(
                                    '${g['senderName']} → ${g['recipientName']} • ${_fmtNgn(g['amount'])}',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  subtitle: Text(
                                    '${g['occasion']} • Ref: ${g['reference']} • ${g['senderPhone']} → ${g['recipientPhone']}',
                                    style: const TextStyle(fontSize: 12),
                                  ),
                                  trailing: Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 10, vertical: 4),
                                    decoration: BoxDecoration(
                                      color: color.withValues(alpha: 0.12),
                                      borderRadius: BorderRadius.circular(999),
                                    ),
                                    child: Text(
                                      st,
                                      style: TextStyle(
                                        color: color,
                                        fontWeight: FontWeight.w800,
                                        fontSize: 11,
                                      ),
                                    ),
                                  ),
                                );
                              }),
                          ],
                        ),
                      ),
                      if (_auditLogs.isNotEmpty) ...[
                        const SizedBox(height: 16),
                        Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: const Color(0xFFD1E7DD)),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Audit Trail',
                                style: TextStyle(
                                  fontWeight: FontWeight.w800,
                                  color: _forest,
                                  fontSize: 15,
                                ),
                              ),
                              const SizedBox(height: 8),
                              ..._auditLogs.take(10).map(
                                    (log) => ListTile(
                                      dense: true,
                                      contentPadding: EdgeInsets.zero,
                                      title: Text(
                                        log['action']?.toString() ?? '',
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                      subtitle: Text(
                                          log['summary']?.toString() ?? ''),
                                    ),
                                  ),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
    );
  }

  Widget _kpiCard(String label, String value, Color accent) {
    return Container(
      width: 190,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFD1E7DD)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(
              color: Color(0xFF4B6359),
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            value,
            style: TextStyle(
              color: accent,
              fontSize: 22,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }
}
