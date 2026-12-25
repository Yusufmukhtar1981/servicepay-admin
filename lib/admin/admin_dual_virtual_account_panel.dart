import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'admin_virtual_account_management_api.dart';

class AdminDualVirtualAccountPanel extends StatefulWidget {
  const AdminDualVirtualAccountPanel({
    super.key,
    required this.api,
    this.canManageBulk = true,
    this.canGenerate = true,
  });

  final AdminVirtualAccountManagementApi api;
  final bool canManageBulk;
  final bool canGenerate;

  @override
  State<AdminDualVirtualAccountPanel> createState() =>
      _AdminDualVirtualAccountPanelState();
}

class _AdminDualVirtualAccountPanelState
    extends State<AdminDualVirtualAccountPanel> {
  static const _ink = Color(0xff173b40);
  static const _teal = Color(0xff087f78);
  static const _muted = Color(0xff607773);

  Map<String, dynamic>? _stats;
  Map<String, dynamic>? _paystackAllocation;
  List<Map<String, dynamic>> _customers = const [];
  int _page = 1;
  int _pages = 1;
  int _totalCustomersFiltered = 0;

  bool _loadingStats = true;
  bool _loadingCustomers = true;
  bool _busy = false;
  String? _error;
  String? _notice;

  final TextEditingController _search = TextEditingController();
  Timer? _searchDebounce;
  Timer? _bulkPoll;
  String _providerFilter = 'ALL';
  String _statusFilter = 'ALL';

  @override
  void initState() {
    super.initState();
    _loadAll();
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _bulkPoll?.cancel();
    _search.dispose();
    super.dispose();
  }

  Map<String, dynamic> _map(dynamic v) =>
      v is Map ? Map<String, dynamic>.from(v) : <String, dynamic>{};
  int _int(dynamic v) => v is num ? v.toInt() : int.tryParse('${v ?? ''}') ?? 0;
  String _str(dynamic v, [String fb = '']) {
    final s = v?.toString().trim() ?? '';
    return s.isEmpty ? fb : s;
  }

  Future<void> _loadAll() async {
    await Future.wait([_loadStats(), _loadCustomers(), _loadPaystackAllocation()]);
  }

  Future<void> _loadPaystackAllocation() async {
    try {
      final data = await widget.api.paystackAllocation();
      if (!mounted) return;
      setState(() => _paystackAllocation = data);
    } catch (_) {}
  }

  Future<void> _loadStats() async {
    setState(() => _loadingStats = true);
    try {
      final data = await widget.api.dualStats();
      if (!mounted) return;
      setState(() {
        _stats = data;
        _error = null;
      });
      final bulk = _map(data['bulk']);
      if (bulk['running'] == true && bulk['paused'] != true) {
        _bulkPoll?.cancel();
        _bulkPoll = Timer(const Duration(seconds: 5), () {
          if (mounted) _loadStats();
        });
      } else {
        _bulkPoll?.cancel();
      }
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loadingStats = false);
    }
  }

  Future<void> _loadCustomers({int? page}) async {
    if (page != null) _page = page;
    setState(() => _loadingCustomers = true);
    try {
      final data = await widget.api.dualCustomers(
        q: _search.text,
        provider: _providerFilter,
        status: _statusFilter,
        page: _page,
        limit: 12,
      );
      if (!mounted) return;
      final raw = data['items'];
      final pag = _map(data['pagination']);
      setState(() {
        _customers = raw is List
            ? raw.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList()
            : const [];
        _totalCustomersFiltered = _int(pag['total']);
        _pages = _int(pag['pages']) < 1 ? 1 : _int(pag['pages']);
      });
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loadingCustomers = false);
    }
  }

  Future<void> _updateConfig(Map<String, dynamic> patch, String label) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
      _notice = null;
    });
    try {
      await widget.api.updateDualConfig({...patch, 'reason': label});
      if (!mounted) return;
      setState(() => _notice = '$label saved.');
      await _loadStats();
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _bulkAction(
    String action, {
    List<String>? providers,
    String mode = 'ELIGIBLE',
    String label = 'Bulk dual virtual account provisioning',
  }) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
      _notice = null;
    });
    try {
      if (action == 'start') {
        await widget.api.startDualBulk(
          providers: providers,
          mode: mode,
          reason: label,
        );
        _notice = '$label started.';
      } else if (action == 'pause') {
        await widget.api.pauseDualBulk();
        _notice = 'Bulk provisioning paused.';
      } else {
        await widget.api.resumeDualBulk();
        _notice = 'Bulk provisioning resumed.';
      }
      await _loadStats();
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _syncCustomer(String customerId) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
      _notice = null;
    });
    try {
      await widget.api.syncDualCustomer(customerId);
      if (!mounted) return;
      setState(() => _notice = 'Synchronized existing provider accounts.');
      await Future.wait([_loadStats(), _loadCustomers()]);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _requestAction(String customerId, String kind, String provider) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
      _notice = null;
    });
    try {
      await widget.api.requestCustomerAction(
        customerId: customerId,
        kind: kind,
        provider: provider,
      );
      if (!mounted) return;
      setState(() => _notice = 'In-app $kind request sent to customer.');
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _provisionCustomer(
    String customerId,
    String provider, {
    bool forceRetry = false,
  }) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
      _notice = null;
    });
    try {
      await widget.api.provisionDualCustomer(
        customerId: customerId,
        provider: provider,
        forceRetry: forceRetry,
        reason: 'Head Office manual $provider provisioning',
      );
      if (!mounted) return;
      setState(() => _notice = 'Provisioning request completed for $provider.');
      await Future.wait([_loadStats(), _loadCustomers()]);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _copy(String number) async {
    if (number.trim().isEmpty) return;
    await Clipboard.setData(ClipboardData(text: number.trim()));
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(const SnackBar(content: Text('Account Number Copied')));
  }

  @override
  Widget build(BuildContext context) {
    final s = _stats ?? <String, dynamic>{};
    final cfg = _map(s['config']);
    final bulk = _map(s['bulk']);
    final avail = _map(s['providerAvailability']);
    final psAvail = _map(avail['PAYSTACK']);
    final swAvail = _map(avail['SECUREWAVENG']);
    final rates = _map(s['successRates']);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (_error != null)
          _banner(_error!, isError: true),
        if (_notice != null)
          _banner(_notice!, isError: false),
        _card(
          title: 'Dual Virtual Account Production Statistics',
          subtitle: 'Live Paystack (Wema Bank) & SecureWaveNG coverage across all registered customers',
          trailing: IconButton(
            tooltip: 'Refresh dual statistics',
            onPressed: _loadingStats ? null : _loadAll,
            icon: const Icon(Icons.refresh_rounded, size: 20),
          ),
          child: _loadingStats && _stats == null
              ? const Padding(
                  padding: EdgeInsets.all(16),
                  child: Center(child: CircularProgressIndicator()),
                )
              : Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    _statTile('Total registered', '${_int(s['totalCustomers'])}'),
                    _statTile('With Paystack', '${_int(s['withPaystack'])}',
                        sub: '${rates['paystackCoveragePct'] ?? 0}% coverage'),
                    _statTile('With SecureWaveNG', '${_int(s['withSecureWave'])}',
                        sub: '${rates['secureWaveCoveragePct'] ?? 0}% coverage'),
                    _statTile('With both accounts', '${_int(s['withBoth'])}',
                        sub: '${rates['dualCoveragePct'] ?? 0}% dual'),
                    _statTile('With only one', '${_int(s['withOnlyOne'])}'),
                    _statTile('Without accounts', '${_int(s['withoutAny'])}'),
                    _statTile('Processing / Pending', '${_int(s['processingCount'] ?? s['pendingCount'])}'),
                    _statTile('Consent required', '${_int(s['consentRequiredCount'])}'),
                    _statTile('Identity verification', '${_int(s['identityVerificationRequiredCount'] ?? s['kycRequiredCount'])}'),
                    _statTile('Missing customer info', '${_int(s['missingInfoCount'])}'),
                    _statTile('Provider unavailable', '${_int(s['providerUnavailableCount'])}'),
                    _statTile('Provider limit reached', '${_int(s['providerLimitReachedCount'])}'),
                    _statTile('Other failed', '${_int(s['failedCount'])}'),
                    if (_paystackAllocation != null)
                      _statTile(
                        'Paystack DVA allocation',
                        _paystackAllocation!['ok'] == true
                            ? '${_int(_paystackAllocation!['totalActiveDedicatedAccounts'])} active'
                            : 'CHECK FAILED',
                        sub: _paystackAllocation!['increaseRequired'] == true
                            ? 'Allocation increase needed'
                            : _str(_paystackAllocation!['preferredBank'], 'wema-bank'),
                      ),
                    _statTile(
                      'Paystack availability',
                      psAvail['productionReady'] == true
                          ? (psAvail['circuitOpen'] == true ? 'CIRCUIT OPEN' : 'READY')
                          : 'UNAVAILABLE',
                      sub: _str(psAvail['status'], 'UNCHECKED'),
                    ),
                    _statTile(
                      'SecureWave availability',
                      swAvail['productionReady'] == true
                          ? (swAvail['circuitOpen'] == true ? 'CIRCUIT OPEN' : 'READY')
                          : 'UNAVAILABLE',
                      sub: _str(swAvail['status'], 'UNCHECKED'),
                    ),
                    _statTile(
                      'Runtime success rates',
                      'PS ${rates['paystackRuntimePct'] ?? '—'}% · SW ${rates['secureWaveRuntimePct'] ?? '—'}%',
                    ),
                  ],
                ),
        ),
        const SizedBox(height: 12),
        if (widget.canManageBulk)
          _card(
            title: 'Provider & Automatic Bulk Provisioning Controls',
            subtitle: 'Disabling automatic generation never disables existing accounts or customer wallet funding',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 12,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    _switchChip(
                      'Auto Paystack (Wema Bank)',
                      cfg['autoPaystackEnabled'] == true,
                      (v) => _updateConfig({'autoPaystackEnabled': v}, 'Auto Paystack ${v ? 'ON' : 'OFF'}'),
                    ),
                    _switchChip(
                      'Auto SecureWaveNG',
                      cfg['autoSecureWaveEnabled'] == true,
                      (v) => _updateConfig({'autoSecureWaveEnabled': v}, 'Auto SecureWaveNG ${v ? 'ON' : 'OFF'}'),
                    ),
                    _switchChip(
                      'Existing Bulk Provisioning',
                      cfg['bulkProvisioningEnabled'] == true,
                      (v) => _updateConfig({'bulkProvisioningEnabled': v}, 'Bulk Provisioning ${v ? 'ON' : 'OFF'}'),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 12,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text('Batch size: ${_int(cfg['batchSize'])}',
                        style: const TextStyle(fontWeight: FontWeight.w700, color: _ink)),
                    for (final b in const [5, 10, 20, 30])
                      ChoiceChip(
                        label: Text('$b'),
                        selected: _int(cfg['batchSize']) == b,
                        onSelected: _busy ? null : (_) => _updateConfig({'batchSize': b}, 'Batch size $b'),
                      ),
                    const SizedBox(width: 8),
                    Text('Retry limit: ${_int(cfg['retryLimit'])}',
                        style: const TextStyle(fontWeight: FontWeight.w700, color: _ink)),
                    for (final r in const [3, 5, 8])
                      ChoiceChip(
                        label: Text('$r'),
                        selected: _int(cfg['retryLimit']) == r,
                        onSelected: _busy ? null : (_) => _updateConfig({'retryLimit': r}, 'Retry limit $r'),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    FilledButton.icon(
                      key: const Key('dual-bulk-start'),
                      style: FilledButton.styleFrom(backgroundColor: _teal),
                      onPressed: _busy || bulk['running'] == true
                          ? null
                          : () => _bulkAction(
                                'start',
                                providers: const ['PAYSTACK', 'SECUREWAVENG'],
                                mode: 'ELIGIBLE',
                                label: 'Bulk Generate Eligible (Both)',
                              ),
                      icon: const Icon(Icons.play_arrow_rounded),
                      label: const Text('Bulk Generate Eligible (Both)'),
                    ),
                    OutlinedButton.icon(
                      onPressed: _busy || bulk['running'] == true
                          ? null
                          : () => _bulkAction(
                                'start',
                                providers: const ['PAYSTACK'],
                                mode: 'ELIGIBLE',
                                label: 'Bulk Paystack Only',
                              ),
                      icon: const Icon(Icons.account_balance_rounded, size: 18),
                      label: const Text('Bulk Paystack Only'),
                    ),
                    OutlinedButton.icon(
                      onPressed: _busy || bulk['running'] == true
                          ? null
                          : () => _bulkAction(
                                'start',
                                providers: const ['SECUREWAVENG'],
                                mode: 'ELIGIBLE',
                                label: 'Bulk SecureWaveNG Only',
                              ),
                      icon: const Icon(Icons.account_balance_wallet_rounded, size: 18),
                      label: const Text('Bulk SecureWaveNG Only'),
                    ),
                    OutlinedButton.icon(
                      onPressed: _busy || bulk['running'] == true
                          ? null
                          : () => _bulkAction(
                                'start',
                                providers: const ['PAYSTACK', 'SECUREWAVENG'],
                                mode: 'RETRY_FAILED',
                                label: 'Retry Failed Accounts',
                              ),
                      icon: const Icon(Icons.replay_rounded, size: 18),
                      label: const Text('Retry Failed'),
                    ),
                    OutlinedButton.icon(
                      onPressed: _busy || bulk['running'] == true
                          ? null
                          : () => _bulkAction(
                                'start',
                                providers: const ['PAYSTACK'],
                                mode: 'SYNC_EXISTING',
                                label: 'Synchronize Existing Accounts',
                              ),
                      icon: const Icon(Icons.sync_rounded, size: 18),
                      label: const Text('Sync Existing'),
                    ),
                    OutlinedButton.icon(
                      key: const Key('dual-bulk-pause'),
                      onPressed: _busy || bulk['running'] != true || bulk['paused'] == true
                          ? null
                          : () => _bulkAction('pause'),
                      icon: const Icon(Icons.pause_rounded),
                      label: const Text('Pause'),
                    ),
                    OutlinedButton.icon(
                      key: const Key('dual-bulk-resume'),
                      onPressed: _busy || bulk['paused'] != true
                          ? null
                          : () => _bulkAction('resume'),
                      icon: const Icon(Icons.play_circle_outline_rounded),
                      label: const Text('Resume'),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  'Bulk status: ${bulk['running'] == true ? (bulk['paused'] == true ? 'PAUSED' : 'RUNNING') : 'IDLE'} (${_str(bulk['mode'], 'ELIGIBLE')})  ·  '
                  'Processed ${_int(bulk['processed'])}  ·  Created PS +${_int(bulk['accountCreatedPaystack'] ?? bulk['provisionedPaystack'])}  ·  '
                  'Created SW +${_int(bulk['accountCreatedSecureWave'] ?? bulk['provisionedSecureWave'])}  ·  '
                  'Already exists ${_int(bulk['alreadyExists'] ?? bulk['skippedBoth'])}  ·  '
                  'Consent ${_int(bulk['consentRequired'])}  ·  ID Verify ${_int(bulk['identityVerificationRequired'] ?? bulk['kycRequired'])}  ·  '
                  'Missing Info ${_int(bulk['missingCustomerInformation'])}  ·  Unavailable ${_int(bulk['providerUnavailable'])}  ·  '
                  'Limit ${_int(bulk['providerLimitReached'])}  ·  Failed ${_int(bulk['failed'])}',
                  style: const TextStyle(fontSize: 12.5, color: _muted, fontWeight: FontWeight.w600),
                ),
              ],
            ),
          ),
        const SizedBox(height: 12),
        _card(
          title: 'Customer Dual Virtual Account Directory ($_totalCustomersFiltered)',
          subtitle: 'Search by name, phone, email, or customer ID; filter by provider and status',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  SizedBox(
                    width: 260,
                    child: TextField(
                      key: const Key('dual-va-search'),
                      controller: _search,
                      onChanged: (_) {
                        _searchDebounce?.cancel();
                        _searchDebounce = Timer(const Duration(milliseconds: 350), () {
                          _loadCustomers(page: 1);
                        });
                      },
                      decoration: const InputDecoration(
                        isDense: true,
                        prefixIcon: Icon(Icons.search, size: 18),
                        hintText: 'Name, phone, email, or ID',
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
                  DropdownButton<String>(
                    value: _providerFilter,
                    items: const [
                      DropdownMenuItem(value: 'ALL', child: Text('All providers')),
                      DropdownMenuItem(value: 'PAYSTACK', child: Text('Paystack')),
                      DropdownMenuItem(value: 'SECUREWAVENG', child: Text('SecureWaveNG')),
                      DropdownMenuItem(value: 'BOTH', child: Text('Both accounts')),
                      DropdownMenuItem(value: 'NONE', child: Text('No accounts')),
                    ],
                    onChanged: (v) {
                      setState(() => _providerFilter = v ?? 'ALL');
                      _loadCustomers(page: 1);
                    },
                  ),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 280),
                    child: DropdownButton<String>(
                    isExpanded: true,
                    value: _statusFilter,
                    items: const [
                      DropdownMenuItem(value: 'ALL', child: Text('All statuses')),
                      DropdownMenuItem(value: 'ACTIVE', child: Text('Account Created / Active')),
                      DropdownMenuItem(value: 'MISSING', child: Text('Missing account')),
                      DropdownMenuItem(value: 'CONSENT_REQUIRED', child: Text('Consent Required')),
                      DropdownMenuItem(value: 'IDENTITY_VERIFICATION_REQUIRED', child: Text('Identity Verification Required')),
                      DropdownMenuItem(value: 'MISSING_CUSTOMER_INFORMATION', child: Text('Missing Customer Info')),
                      DropdownMenuItem(value: 'PROVIDER_UNAVAILABLE', child: Text('Provider Unavailable')),
                      DropdownMenuItem(value: 'PROVIDER_LIMIT_REACHED', child: Text('Provider Limit Reached')),
                      DropdownMenuItem(value: 'PROCESSING', child: Text('Processing / Pending')),
                      DropdownMenuItem(value: 'FAILED', child: Text('Failed')),
                    ],
                    onChanged: (v) {
                      setState(() => _statusFilter = v ?? 'ALL');
                      _loadCustomers(page: 1);
                    },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              if (_loadingCustomers)
                const Padding(
                  padding: EdgeInsets.all(16),
                  child: Center(child: CircularProgressIndicator()),
                )
              else if (_customers.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(12),
                  child: Text('No customers match the current filter.',
                      style: TextStyle(color: _muted)),
                )
              else
                for (final c in _customers) _customerRow(c),
              const SizedBox(height: 8),
              Wrap(
                alignment: WrapAlignment.end,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 6,
                runSpacing: 6,
                children: [
                  Text('Page $_page of $_pages',
                      style: const TextStyle(fontSize: 12.5, color: _muted)),
                  const SizedBox(width: 8),
                  OutlinedButton(
                    onPressed: _page > 1 ? () => _loadCustomers(page: _page - 1) : null,
                    child: const Text('Previous'),
                  ),
                  const SizedBox(width: 6),
                  OutlinedButton(
                    onPressed: _page < _pages ? () => _loadCustomers(page: _page + 1) : null,
                    child: const Text('Next'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _customerRow(Map<String, dynamic> c) {
    final id = _str(c['customerId']);
    final ps = _map(c['paystack']);
    final sw = _map(c['securewave']);
    final hasPs = ps['hasAccount'] == true;
    final hasSw = sw['hasAccount'] == true;

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xfff7faf8),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xffdce7e3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 12,
            runSpacing: 4,
            children: [
              Text(_str(c['fullName'], 'Customer'),
                  style: const TextStyle(fontWeight: FontWeight.w800, color: _ink)),
              Text(_str(c['phone']), style: const TextStyle(color: _muted, fontSize: 12.5)),
              Text(_str(c['email']), style: const TextStyle(color: _muted, fontSize: 12.5)),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: _providerBadge('Paystack (Wema Bank)', ps)),
              const SizedBox(width: 10),
              Expanded(child: _providerBadge('SecureWaveNG', sw)),
            ],
          ),
          if (widget.canGenerate && (!hasPs || !hasSw)) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                if (!hasPs)
                  OutlinedButton(
                    onPressed: _busy
                        ? null
                        : () => _provisionCustomer(id, 'PAYSTACK',
                            forceRetry: _str(ps['status']) == 'FAILED'),
                    child: Text(_str(ps['status']) == 'FAILED'
                        ? 'Retry Paystack'
                        : 'Generate Paystack'),
                  ),
                if (!hasSw)
                  OutlinedButton(
                    onPressed: _busy
                        ? null
                        : () => _provisionCustomer(id, 'SECUREWAVENG',
                            forceRetry: _str(sw['status']) == 'FAILED'),
                    child: Text(_str(sw['status']) == 'FAILED'
                        ? 'Retry SecureWaveNG'
                        : 'Generate SecureWaveNG'),
                  ),
                if (!hasPs && !hasSw)
                  FilledButton(
                    style: FilledButton.styleFrom(backgroundColor: _teal),
                    onPressed: _busy
                        ? null
                        : () => _provisionCustomer(id, 'BOTH', forceRetry: true),
                    child: const Text('Generate Both'),
                  ),
                OutlinedButton(
                  onPressed: _busy ? null : () => _syncCustomer(id),
                  child: const Text('Sync Existing'),
                ),
                if (_str(ps['status']) == 'CONSENT_REQUIRED')
                  OutlinedButton(
                    onPressed: _busy ? null : () => _requestAction(id, 'CONSENT', 'PAYSTACK'),
                    child: const Text('Send Consent Request'),
                  ),
                if (_str(ps['status']) == 'IDENTITY_VERIFICATION_REQUIRED')
                  OutlinedButton(
                    onPressed: _busy ? null : () => _requestAction(id, 'IDENTITY_VERIFICATION', 'PAYSTACK'),
                    child: const Text('Send Verification Request'),
                  ),
                if (_str(ps['status']) == 'MISSING_CUSTOMER_INFORMATION' ||
                    _str(sw['status']) == 'MISSING_CUSTOMER_INFORMATION')
                  OutlinedButton(
                    onPressed: _busy ? null : () => _requestAction(id, 'MISSING_INFO', 'PAYSTACK'),
                    child: const Text('Request Profile Info'),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _providerBadge(String label, Map<String, dynamic> rec) {
    final hasAcc = rec['hasAccount'] == true;
    final number = _str(rec['accountNumber']);
    final status = _str(rec['status'], 'NOT_CREATED');
    final err = _str(rec['failureReason']);
    return Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: hasAcc ? const Color(0xffb7dfd2) : const Color(0xffe1e8e5)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label,
              style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: _muted)),
          const SizedBox(height: 3),
          if (hasAcc)
            Row(
              children: [
                Expanded(
                  child: Text(
                    '$number · ${_str(rec['bankName'])}',
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w800, color: _ink, fontSize: 13),
                  ),
                ),
                IconButton(
                  visualDensity: VisualDensity.compact,
                  tooltip: 'Copy account number',
                  onPressed: () => _copy(number),
                  icon: const Icon(Icons.copy_rounded, size: 16, color: _teal),
                ),
              ],
            )
          else
            Text(status.replaceAll('_', ' '),
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: status == 'FAILED' || status == 'KYC_REQUIRED'
                      ? const Color(0xffa9423d)
                      : _muted,
                )),
          if (err.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(err,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 11, color: Color(0xffa9423d))),
            ),
        ],
      ),
    );
  }

  Widget _statTile(String title, String value, {String? sub}) => Container(
        width: 175,
        padding: const EdgeInsets.all(11),
        decoration: BoxDecoration(
          color: const Color(0xfff4f8f6),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: const Color(0xffdce7e3)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: const TextStyle(fontSize: 11.5, color: _muted, fontWeight: FontWeight.w600)),
            const SizedBox(height: 4),
            Text(value, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: _ink)),
            if (sub != null)
              Text(sub, style: const TextStyle(fontSize: 11, color: _muted)),
          ],
        ),
      );

  Widget _switchChip(String label, bool value, ValueChanged<bool> onChanged) =>
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: const Color(0xfff4f8f6),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: const Color(0xffdce7e3)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(child: Text(label, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: _ink))),
            const SizedBox(width: 6),
            Switch(
              value: value,
              activeColor: _teal,
              onChanged: _busy ? null : onChanged,
            ),
          ],
        ),
      );

  Widget _card({
    required String title,
    required String subtitle,
    required Widget child,
    Widget? trailing,
  }) =>
      Container(
        width: double.infinity,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: const Color(0xffdce7e3)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title,
                          style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800, color: _ink)),
                      const SizedBox(height: 2),
                      Text(subtitle, style: const TextStyle(fontSize: 12, color: _muted)),
                    ],
                  ),
                ),
                if (trailing != null) trailing,
              ],
            ),
            const SizedBox(height: 12),
            child,
          ],
        ),
      );

  Widget _banner(String text, {required bool isError}) => Container(
        width: double.infinity,
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: isError ? const Color(0xffffece8) : const Color(0xffe7f6ef),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Text(text,
            style: TextStyle(
              color: isError ? const Color(0xff9c302b) : _ink,
              fontWeight: FontWeight.w600,
              fontSize: 13,
            )),
      );
}
