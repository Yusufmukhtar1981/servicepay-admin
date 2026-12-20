import 'dart:async';

import 'package:flutter/material.dart';

import 'admin_data_providers_api.dart';

class AdminDataProvidersScreen extends StatefulWidget {
  const AdminDataProvidersScreen({super.key, this.api});

  final AdminDataProvidersApi? api;

  @override
  State<AdminDataProvidersScreen> createState() =>
      _AdminDataProvidersScreenState();
}

class _AdminDataProvidersScreenState extends State<AdminDataProvidersScreen>
    with SingleTickerProviderStateMixin {
  static const Color _forest = Color(0xFF0F3D2E);
  static const Color _emerald = Color(0xFF16A34A);
  static const Color _danger = Color(0xFFDC2626);
  static const Color _warn = Color(0xFFD97706);
  static const Color _ink = Color(0xFF0F172A);
  static const Color _muted = Color(0xFF475569);

  void _toast(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  late final AdminDataProvidersApi _api = widget.api ?? AdminDataProvidersApi();
  late final TabController _tabs = TabController(length: 4, vsync: this);

  bool _loading = true;
  bool _busy = false;
  final Set<String> _refreshingProviders = <String>{};
  Timer? _balanceTimer;
  String? _error;

  Map<String, dynamic> _config = <String, dynamic>{};
  bool _vtugateLiveRoutingActive = false;
  List<Map<String, dynamic>> _providers = <Map<String, dynamic>>[];
  List<Map<String, dynamic>> _alerts = <Map<String, dynamic>>[];
  List<Map<String, dynamic>> _auditLogs = <Map<String, dynamic>>[];
  Map<String, dynamic> _rateLimit = <String, dynamic>{};

  List<Map<String, dynamic>> _plans = <Map<String, dynamic>>[];
  Map<String, dynamic> _planSummary = <String, dynamic>{};
  String _selectedNetwork = 'ALL';
  final Set<String> _selectedPlanCodes = <String>{};
  String _bulkProviderOption = 'CHEAPEST';

  List<Map<String, dynamic>> _transactions = <Map<String, dynamic>>[];
  String _selectedTxProvider = 'ALL';

  @override
  void initState() {
    super.initState();
    _loadAll();
    // Auto-refresh provider balances every 60 seconds while dashboard is open
    // (backend 45s TTL cache respects provider rate limits).
    _balanceTimer = Timer.periodic(const Duration(seconds: 60), (_) {
      if (mounted && !_loading && !_busy) {
        _silentRefreshOverview();
      }
    });
  }

  @override
  void dispose() {
    _balanceTimer?.cancel();
    _tabs.dispose();
    super.dispose();
  }

  Future<void> _silentRefreshOverview() async {
    try {
      final overview = await _api.getOverview();
      if (!mounted) return;
      setState(() {
        _config = overview['config'] is Map
            ? Map<String, dynamic>.from(overview['config'] as Map)
            : _config;
        _vtugateLiveRoutingActive = overview['vtugateLiveRoutingActive'] == true;
        _providers = _mapList(overview['providers']);
        _alerts = _mapList(overview['alerts']);
        _rateLimit = overview['rateLimit'] is Map
            ? Map<String, dynamic>.from(overview['rateLimit'] as Map)
            : _rateLimit;
      });
    } catch (_) {
      // Silent background refresh keeps last rendered state intact.
    }
  }

  Future<void> _loadAll() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final results = await Future.wait<dynamic>(<Future<dynamic>>[
        _api.getOverview(),
        _api.listPlans(network: _selectedNetwork),
        _api.listTransactions(provider: _selectedTxProvider),
      ]);
      if (!mounted) return;
      final overview = results[0] as Map<String, dynamic>;
      final plansData = results[1] as Map<String, dynamic>;
      final txList = results[2] as List<Map<String, dynamic>>;

      setState(() {
        _config = overview['config'] is Map
            ? Map<String, dynamic>.from(overview['config'] as Map)
            : <String, dynamic>{};
        _vtugateLiveRoutingActive = overview['vtugateLiveRoutingActive'] == true;
        _providers = _mapList(overview['providers']);
        _alerts = _mapList(overview['alerts']);
        _auditLogs = _mapList(overview['auditLogs']);
        _rateLimit = overview['rateLimit'] is Map
            ? Map<String, dynamic>.from(overview['rateLimit'] as Map)
            : <String, dynamic>{};
        _plans = _mapList(plansData['plans']);
        _planSummary = plansData['summary'] is Map
            ? Map<String, dynamic>.from(plansData['summary'] as Map)
            : <String, dynamic>{};
        _transactions = txList;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  List<Map<String, dynamic>> _mapList(dynamic raw) {
    if (raw is List) {
      return raw.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
    }
    return <Map<String, dynamic>>[];
  }

  String _fmtNgn(dynamic raw) {
    if (raw == null) return '—';
    final n = raw is num ? raw.toDouble() : double.tryParse(raw.toString());
    if (n == null) return '—';
    final neg = n < 0;
    final abs = n.abs();
    final parts = abs.toStringAsFixed(2).split('.');
    final whole = parts[0].replaceAllMapped(
      RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'),
      (m) => '${m[1]},',
    );
    final formatted = parts[1] == '00' ? '₦$whole' : '₦$whole.${parts[1]}';
    return neg ? '-$formatted' : formatted;
  }

  void _snack(String msg, {bool error = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        backgroundColor: error ? const Color(0xFFDC2626) : _forest,
      ),
    );
  }

  Future<void> _patchConfig(Map<String, dynamic> patch, String successMsg) async {
    setState(() => _busy = true);
    try {
      await _api.updateConfig(patch);
      _snack(successMsg);
      await _loadAll();
    } catch (e) {
      _snack(e.toString(), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _fmtDateTime(dynamic iso) {
    final raw = iso?.toString().trim() ?? '';
    if (raw.isEmpty) return 'Never';
    final dt = DateTime.tryParse(raw)?.toLocal();
    if (dt == null) return raw;
    String two(int v) => v.toString().padLeft(2, '0');
    return '${dt.year}-${two(dt.month)}-${two(dt.day)} ${two(dt.hour)}:${two(dt.minute)}:${two(dt.second)}';
  }

  String _fmtBalanceValue(dynamic rawBalance, {String? status, bool stale = false}) {
    final normStatus = (status ?? '').toUpperCase();
    if (normStatus == 'UNAVAILABLE' || rawBalance == null) {
      return 'Balance unavailable';
    }
    final formatted = _fmtNgn(rawBalance);
    if (formatted == '—') return 'Balance unavailable';
    return (stale || normStatus == 'STALE') ? '$formatted (Stale)' : formatted;
  }

  Future<void> _runRefreshBalance(String provider, {String? mode}) async {
    setState(() => _refreshingProviders.add(provider));
    try {
      await _api.refreshBalance(provider: provider, mode: mode);
      _snack('$provider balance refreshed.');
      await _silentRefreshOverview();
    } catch (e) {
      _snack('Failed to refresh $provider balance: $e', error: true);
    } finally {
      if (mounted) setState(() => _refreshingProviders.remove(provider));
    }
  }

  Future<void> _showThresholdDialog(String providerCode, String displayName, num currentThreshold) async {
    final controller = TextEditingController(text: currentThreshold.toStringAsFixed(0));
    final saved = await showDialog<num>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('$displayName Low-Balance Threshold'),
        content: TextField(
          controller: controller,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: const InputDecoration(
            labelText: 'Warning threshold (NGN)',
            prefixText: '₦ ',
            helperText: 'Default is ₦10,000. Alert displays when LIVE balance drops below this amount.',
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Cancel')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: _forest, foregroundColor: Colors.white),
            onPressed: () {
              final parsed = num.tryParse(controller.text.replaceAll(',', '').trim());
              if (parsed == null || parsed < 0) return;
              Navigator.of(ctx).pop(parsed);
            },
            child: const Text('Save Threshold'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (saved == null) return;
    await _patchConfig(
      <String, dynamic>{
        'lowBalanceThresholds': <String, dynamic>{providerCode: saved},
      },
      '$displayName low-balance threshold updated to ${_fmtNgn(saved)}.',
    );
  }

  Future<void> _runTestConnection(String provider, {String? mode}) async {
    setState(() => _busy = true);
    try {
      final res = await _api.testConnection(provider: provider, mode: mode);
      final data = res['data'] is Map
          ? Map<String, dynamic>.from(res['data'] as Map)
          : <String, dynamic>{};
      final ok = data['connected'] == true;
      _snack(
        ok
            ? '$provider connected (${data['mode'] ?? 'LIVE'}). Balance: ${_fmtNgn(data['balance'])}'
            : '$provider connection failed: ${data['error'] ?? 'Unknown error'}',
        error: !ok,
      );
      await _loadAll();
    } catch (e) {
      _snack(e.toString(), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _runSyncNow() async {
    setState(() => _busy = true);
    try {
      final res = await _api.syncPlans(mode: _config['vtugateMode']?.toString());
      _snack(res['message']?.toString() ?? 'VTUGATE data plans synchronized.');
      await _loadAll();
    } catch (e) {
      _snack(e.toString(), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _runRequery(String txId) async {
    setState(() => _busy = true);
    try {
      final res = await _api.requeryTransaction(txId, requery: true);
      _snack(res['message']?.toString() ?? 'Transaction requery completed.');
      await _loadAll();
    } catch (e) {
      _snack(e.toString(), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: AppBar(
        backgroundColor: _forest,
        foregroundColor: Colors.white,
        title: const Text(
          'Data Providers',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
        actions: [
          TextButton.icon(
            key: const Key('data_providers_sync_now_btn'),
            style: TextButton.styleFrom(foregroundColor: const Color(0xFFA7F3D0)),
            onPressed: _busy ? null : _runSyncNow,
            icon: const Icon(Icons.sync_rounded, size: 18),
            label: const Text('Sync Now', style: TextStyle(fontWeight: FontWeight.w700)),
          ),
          IconButton(
            tooltip: 'Refresh',
            onPressed: _loading ? null : _loadAll,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
        bottom: TabBar(
          controller: _tabs,
          isScrollable: true,
          indicatorColor: const Color(0xFF4ADE80),
          labelColor: Colors.white,
          unselectedLabelColor: Colors.white70,
          tabs: const <Tab>[
            Tab(text: 'Providers & Routing'),
            Tab(text: 'Plans & Pricing'),
            Tab(text: 'Transactions & Requery'),
            Tab(text: 'Audit Logs'),
          ],
        ),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: _emerald))
          : _error != null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.error_outline, color: Colors.red, size: 42),
                        const SizedBox(height: 12),
                        Text(_error!, textAlign: TextAlign.center),
                        const SizedBox(height: 16),
                        ElevatedButton(onPressed: _loadAll, child: const Text('Retry')),
                      ],
                    ),
                  ),
                )
              : TabBarView(
                  controller: _tabs,
                  children: <Widget>[
                    _buildProvidersTab(),
                    _buildPlansTab(),
                    _buildTransactionsTab(),
                    _buildAuditTab(),
                  ],
                ),
    );
  }

  Widget _buildProvidersTab() {
    final autoFailover = _config['autoFailoverEnabled'] == true;
    final vtugateLiveApproved = _config['vtugateLiveApproved'] == true;
    final vtugateMode = (_config['vtugateMode']?.toString() ?? 'SANDBOX').toUpperCase();
    final primaryProvider = (_config['primaryProvider']?.toString() ?? 'TELECOM_ABODE').toUpperCase();

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Live routing safety banner
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: _vtugateLiveRoutingActive
                  ? const Color(0xFFECFDF5)
                  : const Color(0xFFFFFBEB),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: _vtugateLiveRoutingActive
                    ? const Color(0xFF86EFAC)
                    : const Color(0xFFFDE68A),
              ),
            ),
            child: Row(
              children: [
                Icon(
                  _vtugateLiveRoutingActive
                      ? Icons.verified_user_rounded
                      : Icons.shield_outlined,
                  color: _vtugateLiveRoutingActive ? _emerald : const Color(0xFFD97706),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    _vtugateLiveRoutingActive
                        ? 'VTUGATE Live Customer Routing is ACTIVE (Primary: $primaryProvider, Auto-Failover: ${autoFailover ? "ON" : "OFF"}).'
                        : 'VTUGATE Live Customer Routing is DISABLED (Default Safe Mode). Telecom Abode handles all customer Data purchases.',
                    style: const TextStyle(
                      color: _ink,
                      fontWeight: FontWeight.w700,
                      fontSize: 13,
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (_alerts.isNotEmpty) ...[
            const SizedBox(height: 12),
            ..._alerts.map(
              (a) => Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFFFEF2F2),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFFFECACA)),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.warning_amber_rounded, color: Color(0xFFDC2626)),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        a['message']?.toString() ?? 'Low provider balance alert',
                        style: const TextStyle(
                          color: Color(0xFF991B1B),
                          fontWeight: FontWeight.w600,
                          fontSize: 12,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
          const SizedBox(height: 14),
          // Routing controls card
          Card(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Routing & Environment Controls',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: _ink),
                  ),
                  const SizedBox(height: 12),
                  SwitchListTile(
                    key: const Key('data_providers_auto_failover_switch'),
                    contentPadding: EdgeInsets.zero,
                    title: const Text(
                      'Automatic Failover (Telecom Abode → VTUGATE)',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                    subtitle: const Text(
                      'Routes to VTUGATE only when Abode is unavailable/disabled/low-balance pre-submit or confirms a definitive non-reversible failure.',
                    ),
                    value: autoFailover,
                    onChanged: _busy
                        ? null
                        : (v) => _patchConfig(
                              <String, dynamic>{'autoFailoverEnabled': v},
                              'Automatic failover ${v ? "enabled" : "disabled"}.',
                            ),
                  ),
                  SwitchListTile(
                    key: const Key('data_providers_live_approved_switch'),
                    contentPadding: EdgeInsets.zero,
                    title: const Text(
                      'VTUGATE Live Customer Routing Approval',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                    subtitle: const Text(
                      'Head Office live authorization gate. Must be ON together with VTUGATE Enabled and LIVE mode to route customer Data traffic to VTUGATE.',
                    ),
                    value: vtugateLiveApproved,
                    onChanged: _busy
                        ? null
                        : (v) => _patchConfig(
                              <String, dynamic>{'vtugateLiveApproved': v},
                              'VTUGATE live customer routing approval ${v ? "enabled" : "disabled"}.',
                            ),
                  ),
                  const Divider(),
                  Wrap(
                    spacing: 12,
                    runSpacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      const Text('VTUGATE Mode:', style: TextStyle(fontWeight: FontWeight.w700)),
                      ChoiceChip(
                        key: const Key('vtugate_mode_sandbox_chip'),
                        label: const Text('SANDBOX'),
                        selected: vtugateMode == 'SANDBOX',
                        onSelected: _busy
                            ? null
                            : (_) => _patchConfig(
                                  <String, dynamic>{'vtugateMode': 'SANDBOX'},
                                  'VTUGATE switched to SANDBOX mode.',
                                ),
                      ),
                      ChoiceChip(
                        key: const Key('vtugate_mode_live_chip'),
                        label: const Text('LIVE'),
                        selected: vtugateMode == 'LIVE',
                        onSelected: _busy
                            ? null
                            : (_) => _patchConfig(
                                  <String, dynamic>{'vtugateMode': 'LIVE'},
                                  'VTUGATE switched to LIVE mode.',
                                ),
                      ),
                      Text(
                        'Rate Limit Window: ${_rateLimit['usedInWindow'] ?? 0}/${_rateLimit['maxPerMinute'] ?? 55} req/min  •  Auto-refresh: every 60s',
                        style: const TextStyle(color: _muted, fontSize: 12, fontWeight: FontWeight.w600),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),
          // Provider Cards
          ..._providers.map(_buildProviderCard),
        ],
      ),
    );
  }

  Widget _buildProviderCard(Map<String, dynamic> p) {
    final code = p['provider']?.toString() ?? '';
    final name = p['displayName']?.toString() ?? code;
    final role = p['role']?.toString() ?? 'BACKUP';
    final enabled = p['enabled'] == true;
    final connected = p['connected'] == true;
    final mode = p['mode']?.toString() ?? 'LIVE';
    final isRefreshing = _refreshingProviders.contains(code);
    final metrics = p['metrics'] is Map
        ? Map<String, dynamic>.from(p['metrics'] as Map)
        : <String, dynamic>{};

    final num threshold = p['lowBalanceThreshold'] is num
        ? p['lowBalanceThreshold'] as num
        : (num.tryParse(p['lowBalanceThreshold']?.toString() ?? '') ?? 10000);
    final bool isLowBalance = p['isLowBalance'] == true;

    final String liveStatus = (p['liveBalanceStatus'] ?? p['balanceStatus'] ?? 'UNAVAILABLE').toString().toUpperCase();
    final bool liveStale = p['liveBalanceStale'] == true || p['balanceStale'] == true;
    final dynamic liveBalanceRaw = p.containsKey('liveBalance') ? p['liveBalance'] : p['walletBalance'];
    final dynamic liveUpdatedAt = p['liveBalanceUpdatedAt'] ?? p['balanceUpdatedAt'];

    final String balanceBadgeText = liveStatus == 'AVAILABLE'
        ? 'LIVE BALANCE'
        : (liveStatus == 'STALE' ? 'STALE BALANCE' : 'BALANCE UNAVAILABLE');
    final Color balanceBadgeColor = liveStatus == 'AVAILABLE'
        ? _emerald
        : (liveStatus == 'STALE' ? const Color(0xFFD97706) : const Color(0xFFDC2626));

    return Card(
      key: Key('provider_card_$code'),
      margin: const EdgeInsets.only(bottom: 14),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        name,
                        style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: _ink),
                      ),
                      const SizedBox(height: 4),
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        children: [
                          _pill(role, role == 'PRIMARY' ? _forest : const Color(0xFF2563EB)),
                          _pill(connected ? 'CONNECTED' : 'DISCONNECTED',
                              connected ? _emerald : const Color(0xFFDC2626)),
                          _pill(balanceBadgeText, balanceBadgeColor),
                          _pill(mode, mode == 'LIVE' ? const Color(0xFF0F766E) : const Color(0xFFD97706)),
                          if (isLowBalance) _pill('LOW BALANCE', const Color(0xFFDC2626)),
                        ],
                      ),
                    ],
                  ),
                ),
                Switch(
                  key: Key('provider_enable_switch_$code'),
                  value: enabled,
                  onChanged: _busy
                      ? null
                      : (v) => _patchConfig(
                            code == 'TELECOM_ABODE'
                                ? <String, dynamic>{'telecomAbodeEnabled': v}
                                : <String, dynamic>{'vtugateEnabled': v},
                            '$name ${v ? "enabled" : "disabled"}.',
                          ),
                ),
              ],
            ),
            const Divider(height: 20),
            // Clearly separated LIVE (and for VTUGATE, SANDBOX) wallet balance boxes
            Wrap(
              spacing: 12,
              runSpacing: 10,
              children: [
                _balanceBox(
                  key: Key('live_balance_box_$code'),
                  title: 'LIVE Wallet Balance (NGN)',
                  value: _fmtBalanceValue(liveBalanceRaw, status: liveStatus, stale: liveStale),
                  subtitle: 'Last updated: ${_fmtDateTime(liveUpdatedAt)}',
                  accentColor: liveStatus == 'AVAILABLE'
                      ? (isLowBalance ? const Color(0xFFDC2626) : _forest)
                      : balanceBadgeColor,
                  badge: 'LIVE',
                ),
                if (code == 'VTUGATE')
                  _balanceBox(
                    key: const Key('sandbox_balance_box_VTUGATE'),
                    title: 'SANDBOX Wallet Balance (NGN)',
                    value: _fmtBalanceValue(
                      p['sandboxBalance'],
                      status: p['sandboxBalanceStatus']?.toString(),
                      stale: p['sandboxBalanceStale'] == true,
                    ),
                    subtitle: 'Last updated: ${_fmtDateTime(p['sandboxBalanceUpdatedAt'])}',
                    accentColor: const Color(0xFFD97706),
                    badge: 'SANDBOX',
                  ),
              ],
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 16,
              runSpacing: 10,
              children: [
                _metricTile('Low-Balance Alert', _fmtNgn(threshold)),
                _metricTile('Success Rate (30d)',
                    metrics['successRate'] != null ? '${metrics['successRate']}%' : '—'),
                _metricTile('Avg Latency',
                    metrics['avgProcessingTimeMs'] != null ? '${metrics['avgProcessingTimeMs']} ms' : '—'),
                if (code == 'VTUGATE') ...[
                  _metricTile('Available Plans', '${p['availablePlansCount'] ?? 0}'),
                  _metricTile('Unavailable Plans', '${p['unavailablePlansCount'] ?? 0}'),
                  _metricTile('Last Sync', _fmtDateTime(p['lastSyncedAt'])),
                  _metricTile('KYC Status', p['liveKycStatus']?.toString() ?? p['kycStatus']?.toString() ?? '—'),
                ],
              ],
            ),
            if (p['connectionError'] != null && p['connectionError'].toString().isNotEmpty) ...[
              const SizedBox(height: 10),
              Text(
                'Status note: ${p['connectionError']}',
                style: const TextStyle(color: Color(0xFFDC2626), fontSize: 12),
              ),
            ],
            const SizedBox(height: 14),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                ElevatedButton.icon(
                  key: Key('refresh_balance_btn_$code'),
                  style: ElevatedButton.styleFrom(backgroundColor: _forest, foregroundColor: Colors.white),
                  onPressed: (_busy || isRefreshing)
                      ? null
                      : () => _runRefreshBalance(code, mode: code == 'VTUGATE' ? 'ALL' : 'LIVE'),
                  icon: isRefreshing
                      ? const SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                        )
                      : const Icon(Icons.account_balance_wallet_outlined, size: 16),
                  label: Text(isRefreshing ? 'Refreshing...' : 'Refresh Balance'),
                ),
                OutlinedButton.icon(
                  key: Key('set_threshold_btn_$code'),
                  onPressed: _busy ? null : () => _showThresholdDialog(code, name, threshold),
                  icon: const Icon(Icons.notifications_active_outlined, size: 16),
                  label: const Text('Low-Balance Alert'),
                ),
                OutlinedButton.icon(
                  key: Key('test_connection_btn_$code'),
                  onPressed: _busy ? null : () => _runTestConnection(code, mode: mode),
                  icon: const Icon(Icons.network_check_rounded, size: 16),
                  label: const Text('Test Connection'),
                ),
                if (code == 'VTUGATE')
                  ElevatedButton.icon(
                    key: const Key('vtugate_card_sync_btn'),
                    style: ElevatedButton.styleFrom(backgroundColor: _emerald, foregroundColor: Colors.white),
                    onPressed: _busy ? null : _runSyncNow,
                    icon: const Icon(Icons.sync_rounded, size: 16),
                    label: const Text('Sync Plans'),
                  ),
                if (role != 'PRIMARY')
                  OutlinedButton(
                    onPressed: _busy
                        ? null
                        : () => _patchConfig(
                              <String, dynamic>{
                                'primaryProvider': code,
                                'backupProvider': code == 'VTUGATE' ? 'TELECOM_ABODE' : 'VTUGATE',
                              },
                              '$name set as Primary provider.',
                            ),
                    child: const Text('Set as Primary'),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _balanceBox({
    Key? key,
    required String title,
    required String value,
    required String subtitle,
    required Color accentColor,
    required String badge,
  }) {
    return Container(
      key: key,
      constraints: const BoxConstraints(minWidth: 220),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: accentColor.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: accentColor.withValues(alpha: 0.28)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              _pill(badge, accentColor),
              const SizedBox(width: 6),
              Text(title, style: const TextStyle(color: _muted, fontSize: 11, fontWeight: FontWeight.w700)),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            value,
            style: TextStyle(color: accentColor, fontSize: 18, fontWeight: FontWeight.w900),
          ),
          const SizedBox(height: 2),
          Text(subtitle, style: const TextStyle(color: _muted, fontSize: 10, fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }

  String _normalizeRoutingOption(dynamic raw) {
    final s = (raw?.toString() ?? 'DEFAULT').trim().toUpperCase();
    if (s == 'AUTO' || s == 'DEFAULT' || s.isEmpty) return 'DEFAULT';
    if (s == 'AUTO_CHEAPEST' || s == 'CHEAPEST') return 'CHEAPEST';
    if (s == 'TELECOM_ABODE' || s == 'VTUGATE') return s;
    return 'DEFAULT';
  }

  String _routingOptionLabel(String opt) {
    switch (opt) {
      case 'TELECOM_ABODE':
        return 'Telecom Abode';
      case 'VTUGATE':
        return 'VTUGATE';
      case 'CHEAPEST':
        return 'Auto Cheapest Provider';
      default:
        return 'Default Provider';
    }
  }

  Future<void> _applyBulkRouting() async {
    if (_selectedPlanCodes.isEmpty) return;
    final codes = _selectedPlanCodes.toList();
    await _patchConfig(
      <String, dynamic>{
        'bulkPlanOverrides': <String, dynamic>{
          'planCodes': codes,
          'provider': _bulkProviderOption,
        },
      },
      'Updated ${codes.length} plan(s) to ${_routingOptionLabel(_bulkProviderOption)}.',
    );
    if (mounted) setState(() => _selectedPlanCodes.clear());
  }

  Future<void> _resetPlanRoutingToDefault() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Reset Plan Routing to Default?'),
        content: Text(
          _selectedPlanCodes.isNotEmpty
              ? 'Reset ${_selectedPlanCodes.length} selected plan(s) back to Default Provider?'
              : 'Reset ALL per-plan provider overrides back to Default Provider (Global Primary)?',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Cancel')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: _forest, foregroundColor: Colors.white),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Reset to Default'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    final dynamic payload = _selectedPlanCodes.isNotEmpty ? _selectedPlanCodes.toList() : true;
    await _patchConfig(
      <String, dynamic>{'resetPlanOverrides': payload},
      _selectedPlanCodes.isNotEmpty
          ? 'Reset ${_selectedPlanCodes.length} selected plan(s) to Default Provider.'
          : 'Reset all plans to Default Provider.',
    );
    if (mounted) setState(() => _selectedPlanCodes.clear());
  }

  Widget _buildPlansTab() {
    final visibleCodes = _plans
        .map((p) => p['planCode']?.toString() ?? '')
        .where((c) => c.isNotEmpty)
        .toList();
    final allSelected = visibleCodes.isNotEmpty &&
        visibleCodes.every((c) => _selectedPlanCodes.contains(c));

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
          child: Row(
            children: [
              Expanded(
                child: Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: ['ALL', 'MTN', 'AIRTEL', 'GLO', '9MOBILE']
                      .map(
                        (net) => ChoiceChip(
                          label: Text(net),
                          selected: _selectedNetwork == net,
                          onSelected: (_) {
                            setState(() {
                              _selectedNetwork = net;
                              _selectedPlanCodes.clear();
                            });
                            _loadAll();
                          },
                        ),
                      )
                      .toList(),
                ),
              ),
              Text(
                'Matched: ${_planSummary['matchedCount'] ?? 0}/${_planSummary['abodePlansCount'] ?? _plans.length}',
                style: const TextStyle(fontWeight: FontWeight.w700, color: _forest, fontSize: 12),
              ),
            ],
          ),
        ),
        // Bulk selection & Reset to Default toolbar
        Container(
          margin: const EdgeInsets.fromLTRB(16, 2, 16, 8),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: const Color(0xFFE2E8F0)),
          ),
          child: Wrap(
            spacing: 10,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Checkbox(
                    key: const Key('select_all_plans_checkbox'),
                    value: allSelected,
                    onChanged: visibleCodes.isEmpty
                        ? null
                        : (checked) {
                            setState(() {
                              if (checked == true) {
                                _selectedPlanCodes.addAll(visibleCodes);
                              } else {
                                _selectedPlanCodes.removeAll(visibleCodes);
                              }
                            });
                          },
                  ),
                  Text(
                    _selectedPlanCodes.isEmpty
                        ? 'Select all (${visibleCodes.length})'
                        : '${_selectedPlanCodes.length} selected',
                    style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12, color: _ink),
                  ),
                ],
              ),
              DropdownButton<String>(
                key: const Key('bulk_provider_dropdown'),
                value: _bulkProviderOption,
                underline: const SizedBox.shrink(),
                items: const <DropdownMenuItem<String>>[
                  DropdownMenuItem(value: 'DEFAULT', child: Text('Default Provider')),
                  DropdownMenuItem(value: 'TELECOM_ABODE', child: Text('Telecom Abode')),
                  DropdownMenuItem(value: 'VTUGATE', child: Text('VTUGATE')),
                  DropdownMenuItem(value: 'CHEAPEST', child: Text('Auto Cheapest Provider')),
                ],
                onChanged: _busy
                    ? null
                    : (v) {
                        if (v != null) setState(() => _bulkProviderOption = v);
                      },
              ),
              ElevatedButton.icon(
                key: const Key('bulk_apply_routing_btn'),
                style: ElevatedButton.styleFrom(backgroundColor: _forest, foregroundColor: Colors.white),
                onPressed: (_busy || _selectedPlanCodes.isEmpty) ? null : _applyBulkRouting,
                icon: const Icon(Icons.playlist_add_check_rounded, size: 16),
                label: const Text('Apply Bulk'),
              ),
              OutlinedButton.icon(
                key: const Key('reset_all_routing_btn'),
                onPressed: _busy ? null : _resetPlanRoutingToDefault,
                icon: const Icon(Icons.restore_rounded, size: 16),
                label: Text(_selectedPlanCodes.isEmpty ? 'Reset All to Default' : 'Reset Selected'),
              ),
            ],
          ),
        ),
        Expanded(
          child: _plans.isEmpty
              ? const Center(child: Text('No data plans available. Click Sync Now to import VTUGATE plans.'))
              : ListView.builder(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
                  itemCount: _plans.length,
                  itemBuilder: (_, idx) {
                    final plan = _plans[idx];
                    final matched = plan['vtugateMatched'] == true;
                    final vPlan = plan['vtugatePlan'] is Map
                        ? Map<String, dynamic>.from(plan['vtugatePlan'] as Map)
                        : null;
                    final override = _normalizeRoutingOption(plan['providerOverride']);
                    final planCode = plan['planCode']?.toString() ?? '';
                    final isSelected = _selectedPlanCodes.contains(planCode);
                    final effectiveProvider = plan['effectiveProvider']?.toString() ?? 'TELECOM_ABODE';
                    final dynamic priceDiffRaw = plan['priceDifference'];
                    final num? priceDiff = priceDiffRaw is num
                        ? priceDiffRaw
                        : num.tryParse(priceDiffRaw?.toString() ?? '');
                    String priceDiffText = '—';
                    if (priceDiff != null) {
                      if (priceDiff < 0) {
                        priceDiffText = 'VTUGATE cheaper by ${_fmtNgn(priceDiff.abs())}';
                      } else if (priceDiff > 0) {
                        priceDiffText = 'Abode cheaper by ${_fmtNgn(priceDiff)}';
                      } else {
                        priceDiffText = 'Equal cost';
                      }
                    }

                    return Card(
                      margin: const EdgeInsets.only(bottom: 10),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Checkbox(
                                  value: isSelected,
                                  onChanged: (checked) {
                                    setState(() {
                                      if (checked == true) {
                                        _selectedPlanCodes.add(planCode);
                                      } else {
                                        _selectedPlanCodes.remove(planCode);
                                      }
                                    });
                                  },
                                ),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        '${plan['network']} • ${plan['name']}',
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w800,
                                          fontSize: 14,
                                          color: _ink,
                                        ),
                                      ),
                                      const SizedBox(height: 3),
                                      Wrap(
                                        spacing: 6,
                                        runSpacing: 4,
                                        children: [
                                          _pill(
                                            'Active: ${effectiveProvider == 'VTUGATE' ? 'VTUGATE' : 'Telecom Abode'}',
                                            effectiveProvider == 'VTUGATE' ? const Color(0xFF2563EB) : _forest,
                                          ),
                                          _pill(_routingOptionLabel(override), const Color(0xFF475569)),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                                DropdownButton<String>(
                                  key: Key('plan_route_dropdown_$planCode'),
                                  value: override,
                                  underline: const SizedBox.shrink(),
                                  items: const <DropdownMenuItem<String>>[
                                    DropdownMenuItem(value: 'DEFAULT', child: Text('Default Provider')),
                                    DropdownMenuItem(value: 'TELECOM_ABODE', child: Text('Telecom Abode')),
                                    DropdownMenuItem(value: 'VTUGATE', child: Text('VTUGATE')),
                                    DropdownMenuItem(value: 'CHEAPEST', child: Text('Auto Cheapest Provider')),
                                  ],
                                  onChanged: _busy
                                      ? null
                                      : (val) {
                                          if (val == null) return;
                                          _patchConfig(
                                            <String, dynamic>{
                                              'planOverride': <String, dynamic>{
                                                'planCode': planCode,
                                                'provider': val,
                                              },
                                            },
                                            'Updated ${plan['name']} routing to ${_routingOptionLabel(val)}.',
                                          );
                                        },
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 14,
                              runSpacing: 6,
                              children: [
                                _metricTile('Customer Price', _fmtNgn(plan['customerSellingPrice'])),
                                _metricTile('Abode Cost', _fmtNgn(plan['abodeCostPrice'])),
                                _metricTile('VTUGATE Cost', matched ? _fmtNgn(vPlan?['costPrice']) : 'Unmatched'),
                                _metricTile('Price Difference', priceDiffText),
                                _metricTile('Expected Profit', _fmtNgn(plan['expectedProfit'] ?? plan['abodeProfit'])),
                              ],
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }

  String _generateIdempotencyKey(String prefix, String txId) {
    final cleanId = txId.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '');
    final ts = DateTime.now().microsecondsSinceEpoch;
    final raw = '${prefix}_${cleanId}_$ts';
    return raw.length > 64 ? raw.substring(0, 64) : raw;
  }

  Future<void> _openRefundDialog(Map<String, dynamic> tx) async {
    final txId = tx['id']?.toString() ?? '';
    final ref = tx['reference']?.toString() ?? '';
    final provider = tx['provider']?.toString() ?? '';
    final amountText = _fmtNgn(tx['customerSellingPrice']);
    String reasonText = '';
    final idempotencyKey = _generateIdempotencyKey('dp_refund', txId);
    bool confirmed = false;
    bool riskAck = false;
    String errorText = '';
    bool submitting = false;

    final didRefund = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Refund to Customer Wallet'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Transaction: $ref ($provider)\nAmount: $amountText',
                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                ),
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFF7ED),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: const Color(0xFFFED7AA)),
                  ),
                  child: Text(
                    provider == 'VTUGATE'
                        ? 'VTUGATE will be requeried before refund settlement. If VTUGATE still reports pending or uncertain, the refund will be held for reconciliation and manual review instead of releasing funds.'
                        : 'Confirm provider outcome before refunding. Duplicate refunds and refunds on confirmed successful transactions are blocked.',
                    style: const TextStyle(fontSize: 12, color: Color(0xFF9A3412)),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  key: const Key('dp_refund_reason_field'),
                  onChanged: (v) => reasonText = v,
                  minLines: 2,
                  maxLines: 4,
                  maxLength: 500,
                  enabled: !submitting,
                  decoration: const InputDecoration(
                    labelText: 'Refund Reason (10–500 chars)',
                    border: OutlineInputBorder(),
                  ),
                ),
                CheckboxListTile(
                  key: const Key('dp_refund_confirm_checkbox'),
                  value: confirmed,
                  onChanged: submitting ? null : (v) => setDialogState(() => confirmed = v == true),
                  contentPadding: EdgeInsets.zero,
                  controlAffinity: ListTileControlAffinity.leading,
                  title: const Text(
                    'I confirm this manual refund to the customer wallet is authorized.',
                    style: TextStyle(fontSize: 12),
                  ),
                ),
                CheckboxListTile(
                  key: const Key('dp_refund_risk_checkbox'),
                  value: riskAck,
                  onChanged: submitting ? null : (v) => setDialogState(() => riskAck = v == true),
                  contentPadding: EdgeInsets.zero,
                  controlAffinity: ListTileControlAffinity.leading,
                  title: const Text(
                    'I acknowledge the financial risk if the provider later delivers the bundle.',
                    style: TextStyle(fontSize: 12),
                  ),
                ),
                if (errorText.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(errorText, style: const TextStyle(color: _danger, fontSize: 12)),
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: submitting ? null : () => Navigator.of(ctx).pop(false),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              key: const Key('dp_refund_submit_btn'),
              style: ElevatedButton.styleFrom(backgroundColor: _danger, foregroundColor: Colors.white),
              onPressed: submitting
                  ? null
                  : () async {
                      final reason = reasonText.trim();
                      if (reason.length < 10 || !confirmed || !riskAck) {
                        setDialogState(() {
                          errorText = 'Enter a 10+ character reason and check both confirmations.';
                        });
                        return;
                      }
                      setDialogState(() {
                        submitting = true;
                        errorText = '';
                      });
                      try {
                        await _api.refundTransaction(
                          txId,
                          reason: reason,
                          idempotencyKey: idempotencyKey,
                          confirmation: true,
                          providerRiskAcknowledged: true,
                        );
                        if (ctx.mounted) Navigator.of(ctx).pop(true);
                      } catch (e) {
                        setDialogState(() {
                          submitting = false;
                          errorText = e.toString().replaceFirst('Exception: ', '');
                        });
                      }
                    },
              child: Text(submitting ? 'Processing...' : 'Refund to Wallet'),
            ),
          ],
        ),
      ),
    );
    if (didRefund == true) {
      _toast('Refund completed and customer wallet credited.');
      await _loadAll();
    } else {
      await _loadAll();
    }
  }

  Future<void> _openMarkSuccessfulDialog(Map<String, dynamic> tx) async {
    final txId = tx['id']?.toString() ?? '';
    final ref = tx['reference']?.toString() ?? '';
    final provider = tx['provider']?.toString() ?? '';
    String reasonText = '';
    String evidenceText = '';
    final idempotencyKey = _generateIdempotencyKey('dp_success', txId);
    bool deliveryConfirmed = false;
    String errorText = '';
    bool submitting = false;

    final didMark = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Mark Transaction as Successful'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Transaction: $ref ($provider)',
                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                ),
                const SizedBox(height: 10),
                TextField(
                  key: const Key('dp_mark_success_reason_field'),
                  onChanged: (v) => reasonText = v,
                  minLines: 2,
                  maxLines: 3,
                  maxLength: 500,
                  enabled: !submitting,
                  decoration: const InputDecoration(
                    labelText: 'Admin Note (5–500 chars)',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  key: const Key('dp_mark_success_evidence_field'),
                  onChanged: (v) => evidenceText = v,
                  enabled: !submitting,
                  decoration: const InputDecoration(
                    labelText: 'Provider Evidence Ref (optional)',
                    border: OutlineInputBorder(),
                  ),
                ),
                CheckboxListTile(
                  key: const Key('dp_mark_success_confirm_checkbox'),
                  value: deliveryConfirmed,
                  onChanged: submitting ? null : (v) => setDialogState(() => deliveryConfirmed = v == true),
                  contentPadding: EdgeInsets.zero,
                  controlAffinity: ListTileControlAffinity.leading,
                  title: const Text(
                    'I confirm the provider actually delivered this Data bundle.',
                    style: TextStyle(fontSize: 12),
                  ),
                ),
                if (errorText.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(errorText, style: const TextStyle(color: _danger, fontSize: 12)),
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: submitting ? null : () => Navigator.of(ctx).pop(false),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              key: const Key('dp_mark_success_submit_btn'),
              style: ElevatedButton.styleFrom(backgroundColor: _forest, foregroundColor: Colors.white),
              onPressed: submitting
                  ? null
                  : () async {
                      final reason = reasonText.trim();
                      if (reason.length < 5 || !deliveryConfirmed) {
                        setDialogState(() {
                          errorText = 'Enter a 5+ character note and confirm actual provider delivery.';
                        });
                        return;
                      }
                      setDialogState(() {
                        submitting = true;
                        errorText = '';
                      });
                      try {
                        await _api.markTransactionSuccessful(
                          txId,
                          reason: reason,
                          evidenceReference: evidenceText.trim(),
                          idempotencyKey: idempotencyKey,
                          confirmation: true,
                          deliveryConfirmed: true,
                        );
                        if (ctx.mounted) Navigator.of(ctx).pop(true);
                      } catch (e) {
                        setDialogState(() {
                          submitting = false;
                          errorText = e.toString().replaceFirst('Exception: ', '');
                        });
                      }
                    },
              child: Text(submitting ? 'Saving...' : 'Mark as Successful'),
            ),
          ],
        ),
      ),
    );
    if (didMark == true) {
      _toast('Transaction marked as successful.');
      await _loadAll();
    }
  }

  Widget _buildTransactionsTab() {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: Wrap(
            spacing: 6,
            children: ['ALL', 'TELECOM_ABODE', 'VTUGATE']
                .map(
                  (prov) => ChoiceChip(
                    label: Text(prov),
                    selected: _selectedTxProvider == prov,
                    onSelected: (_) {
                      setState(() => _selectedTxProvider = prov);
                      _loadAll();
                    },
                  ),
                )
                .toList(),
          ),
        ),
        Expanded(
          child: _transactions.isEmpty
              ? const Center(child: Text('No recent Data transactions found.'))
              : ListView.builder(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
                  itemCount: _transactions.length,
                  itemBuilder: (_, idx) {
                    final tx = _transactions[idx];
                    final txId = tx['id']?.toString() ?? '';
                    final provider = tx['provider']?.toString() ?? '';
                    final status = (tx['status']?.toString() ?? '').toUpperCase();
                    final isPending = status == 'PENDING';
                    final isSupportedProvider = provider == 'VTUGATE' || provider == 'TELECOM_ABODE';
                    final held = tx['reconciliationHold'] == true || tx['manualReviewRequired'] == true;
                    final lateSuccess = tx['vtugateLateSuccess'] == true;
                    return Card(
                      margin: const EdgeInsets.only(bottom: 10),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Wrap(
                              spacing: 8,
                              runSpacing: 4,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                Text(
                                  '${tx['reference']} • $provider',
                                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13),
                                ),
                                _pill(
                                  status,
                                  status == 'SUCCESS' || status == 'SUCCESSFUL'
                                      ? _emerald
                                      : status == 'REFUNDED' || status == 'FAILED'
                                          ? _danger
                                          : _warn,
                                ),
                                if (held) _pill('MANUAL REVIEW', _warn),
                                if (lateSuccess) _pill('LATE SUCCESS CONFLICT', _danger),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'Sell: ${_fmtNgn(tx['customerSellingPrice'])} | Cost: ${_fmtNgn(tx['providerCost'])} | Profit: ${_fmtNgn(tx['realizedProfit'])}\nRef: ${tx['providerReference'] ?? '—'} | ClientRef: ${tx['clientReference'] ?? '—'}',
                              style: const TextStyle(fontSize: 11, color: _muted),
                            ),
                            if (isSupportedProvider && (isPending || provider == 'VTUGATE')) ...[
                              const SizedBox(height: 10),
                              Wrap(
                                spacing: 8,
                                runSpacing: 8,
                                children: [
                                  OutlinedButton.icon(
                                    key: Key('requery_tx_btn_$txId'),
                                    onPressed: _busy ? null : () => _runRequery(txId),
                                    icon: const Icon(Icons.sync_rounded, size: 15),
                                    label: const Text('Requery Transaction'),
                                  ),
                                  if (isPending)
                                    ElevatedButton.icon(
                                      key: Key('refund_tx_btn_$txId'),
                                      style: ElevatedButton.styleFrom(
                                        backgroundColor: _danger,
                                        foregroundColor: Colors.white,
                                      ),
                                      onPressed: _busy ? null : () => _openRefundDialog(tx),
                                      icon: const Icon(Icons.currency_exchange_rounded, size: 15),
                                      label: const Text('Refund to Wallet'),
                                    ),
                                  if (isPending)
                                    ElevatedButton.icon(
                                      key: Key('mark_success_tx_btn_$txId'),
                                      style: ElevatedButton.styleFrom(
                                        backgroundColor: _forest,
                                        foregroundColor: Colors.white,
                                      ),
                                      onPressed: _busy ? null : () => _openMarkSuccessfulDialog(tx),
                                      icon: const Icon(Icons.check_circle_outline_rounded, size: 15),
                                      label: const Text('Mark as Successful'),
                                    ),
                                ],
                              ),
                            ],
                          ],
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }

  Widget _buildAuditTab() {
    if (_auditLogs.isEmpty) {
      return const Center(child: Text('No Data Provider audit events recorded yet.'));
    }
    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: _auditLogs.length,
      itemBuilder: (_, idx) {
        final log = _auditLogs[idx];
        return Card(
          margin: const EdgeInsets.only(bottom: 8),
          child: ListTile(
            leading: const Icon(Icons.history_rounded, color: _forest),
            title: Text(
              log['action']?.toString() ?? 'ACTION',
              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
            ),
            subtitle: Text(
              '${log['adminEmail'] ?? log['adminRole'] ?? 'Head Office'} • ${log['createdAt'] ?? ''}',
              style: const TextStyle(fontSize: 11),
            ),
          ),
        );
      },
    );
  }

  Widget _pill(String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: TextStyle(color: color, fontWeight: FontWeight.w800, fontSize: 11),
      ),
    );
  }

  Widget _metricTile(String label, String value) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(label, style: const TextStyle(color: _muted, fontSize: 11, fontWeight: FontWeight.w600)),
        const SizedBox(height: 2),
        Text(value, style: const TextStyle(color: _ink, fontSize: 13, fontWeight: FontWeight.w800)),
      ],
    );
  }
}
