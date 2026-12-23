import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'admin_sdde_api.dart';

const Color _green = Color(0xFF0B6E4F);
const List<String> _networks = <String>['MTN', 'AIRTEL', 'GLO', '9MOBILE'];
const List<String> _beforeAccept = <String>['CREATED', 'QUEUED', 'DEVICE_RECEIVED', 'AWAITING_OPERATOR'];

List<Map<String, dynamic>> _maps(dynamic v) =>
    v is List ? v.whereType<Map>().map((m) => Map<String, dynamic>.from(m)).toList() : <Map<String, dynamic>>[];

String _duration(dynamic ms) => ms is num ? '${(ms / 1000).toStringAsFixed(1)}s' : '—';

/// Controlled, operator-assisted real transfers. Separate from sandbox and customer records.
class SddeRealLabTab extends StatefulWidget {
  const SddeRealLabTab({super.key, required this.api, this.inventorySection = false});
  final AdminSddeApi api;
  final bool inventorySection;

  @override
  State<SddeRealLabTab> createState() => _SddeRealLabTabState();
}

class _SddeRealLabTabState extends State<SddeRealLabTab> {
  Map<String, dynamic>? _lab;
  String _error = '';
  Timer? _timer;
  bool _loading = false;
  bool _creating = false;
  bool _confirmReal = false;
  String? _deviceId;
  String? _recipient;
  String _network = 'MTN';
  // Kept until the server answers, so a retry after a lost response cannot create a second transfer.
  String? _requestKey;
  final TextEditingController _quantity = TextEditingController(text: '100');

  @override
  void initState() {
    super.initState();
    _load();
    if (!widget.inventorySection) {
      _timer = Timer.periodic(const Duration(seconds: 5), (_) => _load());
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _quantity.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    if (_loading) return;
    _loading = true;
    try {
      final lab = await widget.api.getRealLab();
      if (mounted) {
        setState(() {
          _lab = lab;
          _error = '';
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = e.toString().replaceFirst('Exception: ', ''));
    } finally {
      _loading = false;
    }
  }

  void _snack(String message, {bool error = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), backgroundColor: error ? Colors.red.shade700 : _green),
    );
  }

  Future<bool> _run(Future<void> Function() action, String success) async {
    try {
      await action();
      _snack(success);
      await _load();
      return true;
    } catch (e) {
      _snack(e.toString().replaceFirst('Exception: ', ''), error: true);
      await _load();
      return false;
    }
  }

  /// A form dialog that submits while open: a rejected save shows the server's
  /// reason and keeps everything that was typed.
  Future<void> _form(
    String title,
    Map<String, String> fields, {
    Map<String, String> initial = const <String, String>{},
    String? confirmation,
    String? option,
    required Future<void> Function(Map<String, String> values) onSubmit,
    required String success,
  }) async {
    final controllers = <String, TextEditingController>{
      for (final key in fields.keys) key: TextEditingController(text: initial[key] ?? ''),
    };
    var confirmed = confirmation == null;
    var saving = false;
    var optionOn = false;
    var problem = '';
    final saved = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          title: Text(title),
          content: SizedBox(
            width: 460,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  for (final f in fields.entries)
                    TextField(controller: controllers[f.key], decoration: InputDecoration(labelText: f.value)),
                  if (option != null)
                    CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      controlAffinity: ListTileControlAffinity.leading,
                      title: Text(option, style: const TextStyle(fontSize: 13)),
                      value: optionOn,
                      onChanged: (v) => setDlg(() => optionOn = v ?? false),
                    ),
                  if (confirmation != null)
                    CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      controlAffinity: ListTileControlAffinity.leading,
                      title: Text(confirmation, style: const TextStyle(fontSize: 13)),
                      value: confirmed,
                      onChanged: (v) => setDlg(() => confirmed = v ?? false),
                    ),
                ],
              ),
            ),
          ),
          actions: <Widget>[
            // Outside the scroll area so the reason is visible on a small screen.
            if (problem.isNotEmpty)
              SizedBox(
                width: 460,
                child: Text(problem, style: TextStyle(color: Colors.red.shade700, fontWeight: FontWeight.w700)),
              ),
            TextButton(onPressed: saving ? null : () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            ElevatedButton(
              onPressed: confirmed && !saving
                  ? () async {
                      setDlg(() {
                        saving = true;
                        problem = '';
                      });
                      try {
                        await onSubmit(<String, String>{
                          for (final c in controllers.entries) c.key: c.value.text.trim(),
                          if (optionOn) 'option': 'true',
                        });
                        if (ctx.mounted) Navigator.pop(ctx, true);
                      } catch (e) {
                        if (ctx.mounted) {
                          setDlg(() {
                            saving = false;
                            problem = e.toString().replaceFirst('Exception: ', '');
                          });
                        }
                      }
                    }
                  : null,
              child: Text(saving ? 'Saving…' : 'Save'),
            ),
          ],
        ),
      ),
    );
    if (saved == true) {
      _snack(success);
      await _load();
    }
  }

  Widget _title(String text) => Padding(
        padding: const EdgeInsets.only(top: 18, bottom: 8),
        child: Text(text, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
      );

  Widget _notice(String text, Color color) => Container(
        width: double.infinity,
        padding: const EdgeInsets.all(12),
        margin: const EdgeInsets.only(bottom: 10),
        decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(8)),
        child: Text(text, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
      );

  @override
  Widget build(BuildContext context) {
    final lab = _lab;
    if (lab == null) {
      if (_error.isEmpty) return const Center(child: CircularProgressIndicator());
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[Text(_error), TextButton(onPressed: _load, child: const Text('Retry'))],
        ),
      );
    }
    return ListView(
      padding: const EdgeInsets.all(16),
      children: <Widget>[
        if (_error.isNotEmpty) _notice('Status may be out of date: $_error', Colors.red.shade50),
        ...widget.inventorySection ? _inventorySection(lab) : _labSection(lab),
      ],
    );
  }

  List<Widget> _labSection(Map<String, dynamic> lab) {
    final devices = _maps(lab['devices']);
    final inventory = _maps(lab['inventory']);
    final recipients = _maps(lab['approvedRecipients']);
    final transfers = _maps(lab['transfers']);
    final stopped = lab['emergencyStop'] == true;
    final enabled = lab['networkEnabled'] is Map ? lab['networkEnabled'] as Map : const <String, dynamic>{};
    final auto = _deviceId == 'AUTO';
    final deviceId = auto || devices.any((d) => d['_id'] == _deviceId) ? _deviceId : null;
    final recipient = recipients.any((r) => r['phone'] == _recipient) ? _recipient : null;
    final device = devices.where((d) => d['_id'] == deviceId).firstOrNull;
    final stock = inventory.where((i) => i['deviceId'] == deviceId && i['network'] == _network).firstOrNull;
    final quantity = int.tryParse(_quantity.text.trim()) ?? 0;
    final cost = stock == null ? null : quantity / 1024 * (stock['costPerGb'] as num);
    final ready = !stopped && !_creating && (auto || (device != null && stock != null)) && recipient != null && quantity > 0 && _confirmReal;

    return <Widget>[
      _notice(
        'REAL DATA — a successful test moves actual data from a company SIM. An operator sends it through MTN\'s official app or menu. '
        'Automatic execution is DISABLED pending MTN authorization. No customer wallet or revenue report is affected.',
        Colors.orange.shade100,
      ),
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: const Text('Emergency stop', style: TextStyle(fontWeight: FontWeight.bold)),
        subtitle: Text(stopped ? 'ACTIVE — no transfer can be created or accepted.' : 'Off'),
        value: stopped,
        activeColor: Colors.red.shade700,
        onChanged: (v) => _run(() => widget.api.updateRealLabControls(<String, dynamic>{'emergencyStop': v}),
            v ? 'Emergency stop activated.' : 'Emergency stop cleared.'),
      ),
      Wrap(
        spacing: 8,
        children: <Widget>[
          for (final n in _networks)
            FilterChip(
              label: Text('$n real tests'),
              selected: enabled[n] == true,
              onSelected: (v) => _run(
                  () => widget.api.updateRealLabControls(<String, dynamic>{
                        'networkEnabled': <String, bool>{n: v},
                      }),
                  '$n real tests ${v ? 'enabled' : 'disabled'}.'),
            ),
        ],
      ),
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: const Text('Automatic controller assignment'),
        subtitle: const Text('Queued requests go to the first eligible online controller. Sending stays manual.'),
        value: lab['autoAssignEnabled'] != false,
        activeColor: _green,
        onChanged: (v) => _run(() => widget.api.updateRealLabControls(<String, dynamic>{'autoAssignEnabled': v}),
            'Automatic assignment ${v ? 'on' : 'off'}.'),
      ),
      Align(
        alignment: Alignment.centerLeft,
        child: TextButton.icon(
          icon: const Icon(Icons.timer_outlined),
          label: Text('Timeouts: waiting ${lab['queueTimeoutMinutes'] ?? 30} min, operator ${lab['processingTimeoutMinutes'] ?? 30} min'),
          onPressed: () => _form(
            'Transaction timeouts',
            <String, String>{
              'queueTimeoutMinutes': 'Expire unaccepted requests after (5–240 min)',
              'processingTimeoutMinutes': 'Reconcile accepted requests after (5–120 min)',
            },
            initial: <String, String>{
              'queueTimeoutMinutes': '${lab['queueTimeoutMinutes'] ?? 30}',
              'processingTimeoutMinutes': '${lab['processingTimeoutMinutes'] ?? 30}',
            },
            onSubmit: (v) => widget.api.updateRealLabControls(v),
            success: 'Timeouts saved.',
          ),
        ),
      ),
      _title('Approved test phone numbers'),
      Wrap(
        spacing: 8,
        runSpacing: 6,
        children: <Widget>[
          for (final r in recipients)
            InputChip(
              label: Text('${r['label']} • ${r['phone']}'),
              onDeleted: () => _run(() => widget.api.removeRealRecipient('${r['_id']}'), 'Number removed.'),
            ),
          ActionChip(
            avatar: const Icon(Icons.add, size: 16),
            label: const Text('Add test number'),
            onPressed: () async {
              await _form(
                'Approve a test number',
                <String, String>{'label': 'Name', 'phone': 'Phone number'},
                onSubmit: (v) => widget.api.addRealRecipient(v['label']!, v['phone']!),
                success: 'Number approved.',
              );
            },
          ),
        ],
      ),
      _title('New test transfer'),
      DropdownButtonFormField<String>(
        key: ValueKey<String?>('device-$deviceId'),
        value: deviceId,
        isExpanded: true,
        decoration: const InputDecoration(labelText: 'Android Controller'),
        items: <DropdownMenuItem<String>>[
          const DropdownMenuItem<String>(value: 'AUTO', child: Text('Automatic — first eligible online controller')),
          for (final d in devices)
            DropdownMenuItem<String>(
              value: '${d['_id']}',
              child: Text(
                  '${d['label']} (${d['deviceCode']}) • ${d['connectionStatus']}${d['enabled'] == true ? '' : ' • remote disabled'}${d['busy'] == true ? ' • unresolved transfer' : ''}'),
            ),
        ],
        onChanged: (v) => setState(() {
          _deviceId = v;
          _confirmReal = false;
        }),
      ),
      DropdownButtonFormField<String>(
        value: _network,
        decoration: const InputDecoration(labelText: 'Network'),
        items: <DropdownMenuItem<String>>[for (final n in _networks) DropdownMenuItem<String>(value: n, child: Text(n))],
        onChanged: (v) => setState(() {
          _network = v ?? _network;
          _confirmReal = false;
        }),
      ),
      Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Text(auto
            ? 'The server picks a controller with enough verified balance. The request waits if none is available.'
            : stock == null
            ? 'Verified transferable balance: none recorded for this device and network.'
            : 'Verified transferable balance: ${stock['availableMb']} MB (checked ${stock['lastVerifiedAt']}${stock['balanceStale'] == true ? ' — STALE, verify again' : ''})'),
      ),
      DropdownButtonFormField<String>(
        key: ValueKey<String?>('recipient-$recipient'),
        value: recipient,
        isExpanded: true,
        decoration: const InputDecoration(labelText: 'Recipient phone number'),
        items: <DropdownMenuItem<String>>[
          for (final r in recipients)
            DropdownMenuItem<String>(value: '${r['phone']}', child: Text('${r['phone']} (${r['label']})')),
        ],
        onChanged: (v) => setState(() {
          _recipient = v;
          _confirmReal = false;
        }),
      ),
      TextField(
        controller: _quantity,
        keyboardType: TextInputType.number,
        decoration: const InputDecoration(labelText: 'Data quantity (MB, 1GB = 1024)'),
        onChanged: (_) => setState(() => _confirmReal = false),
      ),
      Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Text('Estimated transfer cost: ${cost == null ? '—' : '₦${cost.toStringAsFixed(2)}'}'),
      ),
      CheckboxListTile(
        contentPadding: EdgeInsets.zero,
        controlAffinity: ListTileControlAffinity.leading,
        title: const Text('I understand this will move real data.'),
        value: _confirmReal,
        onChanged: (v) => setState(() => _confirmReal = v ?? false),
      ),
      Align(
        alignment: Alignment.centerLeft,
        child: ElevatedButton.icon(
          style: ElevatedButton.styleFrom(backgroundColor: _green, foregroundColor: Colors.white),
          icon: const Icon(Icons.send_rounded),
          label: Text(_creating ? 'Creating…' : 'Create Test Transfer'),
          onPressed: ready
              ? () async {
                  setState(() => _creating = true);
                  final payload = <String, dynamic>{
                    'deviceId': deviceId,
                    'network': _network,
                    'recipientPhone': recipient,
                    'quantityMb': quantity,
                    'confirmRealData': true,
                  };
                  final signature = jsonEncode(payload);
                  if (_requestKey == null || !_requestKey!.endsWith(signature)) {
                    _requestKey = '${DateTime.now().microsecondsSinceEpoch}|$signature';
                  }
                  payload['idempotencyKey'] = 'rtl-${_requestKey!.split('|').first}';
                  final ok = await _run(() async => widget.api.createRealTransfer(payload), 'Test transfer queued.');
                  if (ok) _requestKey = null;
                  if (mounted) {
                    setState(() {
                      _creating = false;
                      _confirmReal = false;
                    });
                  }
                }
              : null,
        ),
      ),
      _title('Transactions and live status'),
      if (transfers.isEmpty) const Text('No real test transfers yet.'),
      for (final t in transfers) _transferCard(t),
    ];
  }

  Widget _transferCard(Map<String, dynamic> t) {
    final status = '${t['status']}';
    final id = '${t['_id']}';
    final history = _maps(t['history']);
    final canVerify = status == 'AWAITING_VERIFICATION' || status == 'PENDING_RECONCILIATION';
    return Card(
      child: ExpansionTile(
        key: ValueKey<String>(id),
        title: Text('${t['reference']} • $status', style: const TextStyle(fontWeight: FontWeight.w700)),
        subtitle: Text('${t['quantityMb']} MB ${t['network']} → ${t['recipientPhone']} • ${t['deviceCode']}'),
        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
        expandedCrossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          if (status == 'CREATED') Text('Waiting: ${t['waitingReason'] ?? ''}'),
          Text('Estimated cost: ₦${t['estimatedCost']}'),
          if (t['timing'] is Map)
            Text('Queue ${_duration(t['timing']['queueMs'])} • Dispatch ${_duration(t['timing']['dispatchMs'])} • '
                'Response ${_duration(t['timing']['controllerResponseMs'])} • Execution ${_duration(t['timing']['executionMs'])} • '
                'Confirmation ${_duration(t['timing']['confirmationMs'])}'),
          Text('Operator time: ${_duration(t['operatorDurationMs'])} • Total time: ${_duration(t['totalDurationMs'])}'),
          Text('Operator report: ${'${t['operatorOutcome'] ?? ''}'.isEmpty ? 'none yet' : t['operatorOutcome']}'),
          SelectableText('Network response: ${'${t['networkResponse'] ?? ''}'.isEmpty ? '—' : t['networkResponse']}'),
          Text('Recipient confirmed: ${t['recipientConfirmed'] == true ? 'Yes' : 'No'}'),
          if ('${t['verificationNote'] ?? ''}'.isNotEmpty) Text('Head Office note: ${t['verificationNote']}'),
          const SizedBox(height: 6),
          for (final h in history)
            Text('${h['at']}  ${h['status']}  (${h['actor']})', style: const TextStyle(fontSize: 11.5, color: Colors.black54)),
          Wrap(
            spacing: 8,
            children: <Widget>[
              if (t['hasEvidenceImage'] == true)
                TextButton(onPressed: () => _showEvidence(id), child: const Text('View evidence picture')),
              if (_beforeAccept.contains(status))
                TextButton(
                  onPressed: () => _run(() => widget.api.cancelRealTransfer(id), 'Transfer cancelled.'),
                  child: const Text('Cancel'),
                ),
              if (canVerify) ElevatedButton(onPressed: () => _resolve(t, 'SUCCESS'), child: const Text('Confirm success')),
              if (canVerify) OutlinedButton(onPressed: () => _resolve(t, 'FAILED'), child: const Text('Confirm failed')),
              if (status == 'PROCESSING' || status == 'AWAITING_VERIFICATION')
                TextButton(
                  onPressed: () => _resolve(t, 'PENDING_RECONCILIATION'),
                  child: const Text('Mark for reconciliation'),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _resolve(Map<String, dynamic> t, String outcome) async {
    final success = outcome == 'SUCCESS';
    final needsBalance = outcome != 'PENDING_RECONCILIATION';
    final needsResponse = success && '${t['networkResponse'] ?? ''}'.length < 5;
    await _form(
      success ? 'Confirm success' : (needsBalance ? 'Confirm failed' : 'Mark for reconciliation'),
      <String, String>{
        'note': 'How you verified this',
        if (needsBalance) 'balanceAfterMb': 'Balance on the SIM now (MB)',
        if (needsResponse) 'networkResponse': 'Actual network response',
      },
      confirmation: success ? 'The recipient confirmed they received the data.' : null,
      onSubmit: (v) => widget.api.resolveRealTransfer('${t['_id']}', <String, dynamic>{
        ...v,
        'outcome': outcome,
        if (success) 'recipientConfirmed': true,
      }),
      success: 'Transfer updated.',
    );
  }

  Future<void> _showEvidence(String id) async {
    try {
      final image = await widget.api.getRealEvidence(id);
      if (!mounted || image.isEmpty) return;
      await showDialog<void>(
        context: context,
        builder: (ctx) => Dialog(child: InteractiveViewer(child: Image.memory(base64Decode(image)))),
      );
    } catch (e) {
      _snack(e.toString(), error: true);
    }
  }

  List<Widget> _inventorySection(Map<String, dynamic> lab) {
    final devices = _maps(lab['devices']);
    final inventory = _maps(lab['inventory']);
    String name(dynamic id) {
      final d = devices.where((x) => x['_id'] == id).firstOrNull;
      return d == null ? 'Unknown device' : '${d['label']} (${d['deviceCode']})';
    }

    return <Widget>[
      _notice(
        'Real test stock only — separate from sandbox and customer inventory. Check the SIM balance yourself before recording it; '
        'the original bundle size is never assumed to still be available.',
        Colors.orange.shade100,
      ),
      Align(
        alignment: Alignment.centerLeft,
        child: ElevatedButton.icon(
          onPressed: () => _editInventory(devices),
          icon: const Icon(Icons.add),
          label: const Text('Record real test bundle'),
        ),
      ),
      for (final i in inventory)
        Card(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
          ListTile(
            title: Text('${i['network']} • ${name(i['deviceId'])} • SIM ${i['simPhoneMasked']}'),
            subtitle: Text(
              'Original: ${i['originalBundleMb']} MB • Verified balance: ${i['verifiedBalanceMb']} MB • Reserved: ${i['reservedMb']} MB • Transferable: ${i['availableMb']} MB\n'
              'Cost: ₦${i['purchaseCost']} (₦${i['costPerGb']}/GB) • Expires: ${i['expiresAt']}${i['expired'] == true ? ' (EXPIRED)' : ''}\n'
              'Keep at least ${i['minRemainingMb']} MB • Per transfer ${i['minTransferMb']}–${i['maxTransferMb']} MB • Daily ${i['dailyMaxTransfers']} transfers / ${i['dailyMaxMb']} MB\n'
              'Last verified: ${i['lastVerifiedAt']}${i['balanceStale'] == true ? ' — STALE' : ''}${i['enabled'] == true ? '' : ' • DISABLED'}',
            ),
            trailing: Wrap(
              children: <Widget>[
                IconButton(
                  tooltip: 'Verify balance / edit',
                  icon: const Icon(Icons.fact_check_outlined),
                  onPressed: () => _editInventory(devices, existing: i),
                ),
              ],
            ),
          ),
          for (final m in _maps(i['movements']).where((m) => m['status'] == 'PENDING_INVESTIGATION'))
            ListTile(
              tileColor: Colors.red.shade50,
              leading: Icon(Icons.report_problem_outlined, color: Colors.red.shade700),
              title: Text('Unexplained ${m['deltaMb']} MB — pending investigation'),
              subtitle: Text('Expected ${m['expectedMb']} MB, verified ${m['observedMb']} MB • ${m['at']}\n${m['note'] ?? ''}'),
              trailing: TextButton(
                onPressed: () => _form(
                  'Explain difference',
                  <String, String>{'note': 'What the investigation found'},
                  onSubmit: (v) => widget.api.explainAdjustment('${i['_id']}', '${m['_id']}', v['note']!),
                  success: 'Difference explained. The figures are kept in history.',
                ),
                child: const Text('Explain'),
              ),
            ),
          ExpansionTile(
            key: ValueKey<String>('history-${i['_id']}'),
            title: const Text('Stock history'),
            childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            expandedCrossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              for (final m in _maps(i['movements']).reversed.take(30))
                Text(
                  '${m['at']}  ${m['type']}  ${m['type'] == 'BALANCE_VERIFIED' ? '${m['observedMb']} MB' : '${m['deltaMb']} MB'}'
                  '${'${m['status'] ?? ''}'.isEmpty ? '' : '  ${m['status']}'}'
                  '${'${m['resolutionNote'] ?? ''}'.isEmpty ? '' : ' — ${m['resolutionNote']}'}',
                  style: const TextStyle(fontSize: 12),
                ),
            ],
          ),
          ]),
        ),
    ];
  }

  Future<void> _editInventory(List<Map<String, dynamic>> devices, {Map<String, dynamic>? existing}) async {
    String? deviceId = existing?['deviceId'] as String?;
    var network = '${existing?['network'] ?? 'MTN'}';
    if (existing == null) {
      final picked = await showDialog<List<String>>(
        context: context,
        builder: (ctx) => SimpleDialog(
          title: const Text('Which controller and network?'),
          children: <Widget>[
            if (devices.isEmpty) const Padding(padding: EdgeInsets.all(16), child: Text('Register an Android Controller first.')),
            for (final d in devices)
              SimpleDialogOption(
                onPressed: () => Navigator.pop(ctx, <String>['${d['_id']}', '${d['network']}']),
                child: Text('${d['label']} (${d['deviceCode']}) • ${d['network']}'),
              ),
          ],
        ),
      );
      if (picked == null || !mounted) return;
      deviceId = picked[0];
      network = picked[1];
    }
    final expiry = '${existing?['expiresAt'] ?? ''}';
    final initial = <String, String>{
      for (final key in const <String>['lowAlertMb', 'originalBundleMb', 'purchaseCost', 'minRemainingMb', 'minTransferMb', 'maxTransferMb', 'dailyMaxTransfers', 'dailyMaxMb'])
        if (existing?[key] != null) key: '${existing![key]}',
      if (expiry.length >= 10) 'expiresAt': expiry.substring(0, 10),
      if (existing == null) ...<String, String>{
        'minRemainingMb': '500',
        'minTransferMb': '100',
        'maxTransferMb': '1024',
        'dailyMaxTransfers': '5',
        'dailyMaxMb': '2048',
        'lowAlertMb': '1024',
      },
    };
    await _form(
      'Verify real test bundle',
      <String, String>{
        'simPhone': existing == null ? 'SIM number' : 'SIM number (blank keeps current)',
        'originalBundleMb': 'Original bundle (MB, 10GB = 10240)',
        'verifiedBalanceMb': 'Current verified balance (MB)',
        'purchaseCost': 'Purchase cost (₦)',
        'expiresAt': 'Bundle expiry date (YYYY-MM-DD)',
        'minRemainingMb': 'Minimum remaining balance (MB)',
        'minTransferMb': 'Network minimum per transfer (MB)',
        'maxTransferMb': 'Network maximum per transfer (MB)',
        'dailyMaxTransfers': 'Daily transfer count limit',
        'dailyMaxMb': 'Daily data limit (MB)',
        'lowAlertMb': 'Low stock alert below (MB)',
      },
      option: existing == null ? null : 'This is a new or topped-up bundle (not a balance difference).',
      initial: initial,
      confirmation: 'This device and SIM are company owned, and I checked the balance just now.',
      onSubmit: (v) => widget.api.saveRealInventory(<String, dynamic>{
        if (v['option'] == 'true') 'newBundle': true,
        // Accept "10,240" or "₦2,900" as typed.
        for (final e in v.entries.where((e) => e.key != 'option'))
          e.key: e.key == 'simPhone' || e.key == 'expiresAt' ? e.value : e.value.replaceAll(RegExp(r'[,₦\s]'), ''),
        // The bundle is usable until the end of the expiry day in Nigeria.
        'expiresAt': '${v['expiresAt']}T23:59:59+01:00',
        'deviceId': deviceId,
        'network': network,
        'companyOwnedConfirmed': true,
        'balanceCheckedNow': true,
      }),
      success: 'Real test inventory saved.',
    );
  }
}
