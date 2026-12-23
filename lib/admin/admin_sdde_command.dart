import 'dart:async';
import 'package:flutter/material.dart';
import 'admin_sdde_api.dart';

const Color _green = Color(0xFF0B6E4F);
const Color _dark = Color(0xFF073B2A);
const List<String> _networks = <String>['MTN', 'AIRTEL', 'GLO', '9MOBILE'];
const List<String> _providers = <String>['SERVICEPAY_DIRECT', 'TELECOM_ABODE', 'VTUGATE'];

List<Map<String, dynamic>> _maps(dynamic v) =>
    v is List ? v.whereType<Map>().map((m) => Map<String, dynamic>.from(m)).toList() : <Map<String, dynamic>>[];
Map<String, dynamic> _map(dynamic v) => v is Map ? Map<String, dynamic>.from(v) : <String, dynamic>{};
String _seconds(dynamic ms) => ms is num ? '${(ms / 1000).toStringAsFixed(1)} s' : '—';
String _percent(dynamic v) => v == null ? '—' : '$v%';
String _isoDay(DateTime d) => d.toIso8601String().substring(0, 10);

/// Head Office overview of controlled real tests. Customer revenue is never mixed in.
class SddeCommandTab extends StatefulWidget {
  const SddeCommandTab({super.key, required this.api});
  final AdminSddeApi api;

  @override
  State<SddeCommandTab> createState() => _SddeCommandTabState();
}

class _SddeCommandTabState extends State<SddeCommandTab> {
  Map<String, dynamic>? _data;
  Map<String, dynamic>? _routing;
  String _error = '';
  String _preset = 'Daily';
  String _network = 'MTN';
  late DateTimeRange _range;
  Timer? _timer;
  int _request = 0;

  // Nigeria is UTC+1 with no daylight saving.
  DateTime get _today => DateTime.now().toUtc().add(const Duration(hours: 1));

  @override
  void initState() {
    super.initState();
    _range = DateTimeRange(start: _today, end: _today);
    _load();
    _timer = Timer.periodic(const Duration(seconds: 15), (_) => _load(routing: false));
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _load({bool routing = true}) async {
    final request = ++_request;
    try {
      final data = await widget.api.getRealAnalytics(_isoDay(_range.start), _isoDay(_range.end));
      final advice = routing || _routing == null ? await widget.api.getShadowRouting(_network, 1024) : _routing;
      if (!mounted || request != _request) return;
      setState(() {
        _data = data;
        _routing = advice;
        _error = '';
      });
    } catch (e) {
      if (mounted && request == _request) setState(() => _error = e.toString().replaceFirst('Exception: ', ''));
    }
  }

  Future<void> _choose(String preset) async {
    var range = _range;
    if (preset == 'Custom') {
      final picked = await showDateRangePicker(
        context: context,
        firstDate: DateTime(2026),
        lastDate: DateTime(_today.year + 1),
      );
      if (picked == null) return;
      range = picked;
    } else {
      final days = preset == 'Daily' ? 0 : (preset == 'Weekly' ? 6 : 29);
      range = DateTimeRange(start: _today.subtract(Duration(days: days)), end: _today);
    }
    if (!mounted) return;
    setState(() {
      _preset = preset;
      _range = range;
    });
    await _load();
  }

  Widget _title(String text) => Padding(
        padding: const EdgeInsets.only(top: 20, bottom: 8),
        child: Text(text, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: _dark)),
      );

  Widget _metric(String label, String value, {Color color = _green}) => SizedBox(
        width: 165,
        child: Card(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(value, style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: color)),
                const SizedBox(height: 4),
                Text(label, style: const TextStyle(fontSize: 12, color: Colors.black54)),
              ],
            ),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final data = _data;
    if (data == null) {
      if (_error.isEmpty) return const Center(child: CircularProgressIndicator(color: _green));
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[Text(_error), TextButton(onPressed: _load, child: const Text('Retry'))],
        ),
      );
    }
    final controllers = _map(data['controllers']);
    final inventory = _map(data['inventory']);
    final transfers = _map(data['transfers']);
    final timing = _map(data['timing']);
    final readiness = _map(data['readiness']);
    final alerts = _maps(data['alerts']);
    final differences = _maps(data['discrepancies']);
    return ListView(
      padding: const EdgeInsets.all(16),
      children: <Widget>[
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(color: _dark, borderRadius: BorderRadius.circular(12)),
          child: Row(
            children: <Widget>[
              Container(
                color: Colors.white,
                padding: const EdgeInsets.all(4),
                child: Image.asset(
                  'assets/image/servicepay_logo.png',
                  height: 56,
                  width: 56,
                  fit: BoxFit.contain,
                  semanticLabel: 'ServicePay logo',
                ),
              ),
              const SizedBox(width: 12),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text('ServicePay Direct Data Engine',
                        style: TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w800)),
                    Text('Controlled real tests only • Automatic execution DISABLED • No customer revenue',
                        style: TextStyle(color: Colors.white70, fontSize: 12)),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: <Widget>[
            for (final p in const <String>['Daily', 'Weekly', 'Monthly', 'Custom'])
              ChoiceChip(label: Text(p), selected: _preset == p, onSelected: (_) => _choose(p)),
            Text('${data['from']} to ${data['to']}', style: const TextStyle(fontSize: 12)),
          ],
        ),
        if (_error.isNotEmpty) Text('Figures may be out of date: $_error', style: TextStyle(color: Colors.red.shade700)),
        if (alerts.isNotEmpty) _title('System alerts'),
        for (final a in alerts)
          Card(
            color: a['severity'] == 'HIGH' ? Colors.red.shade50 : Colors.amber.shade50,
            child: ListTile(dense: true, leading: const Icon(Icons.notifications_active_outlined), title: Text('${a['message']}')),
          ),
        _title('Controllers and inventory (now)'),
        Wrap(children: <Widget>[
          _metric('Total controllers', '${controllers['total']}'),
          _metric('Online', '${controllers['online']}'),
          _metric('Offline', '${controllers['offline']}', color: Colors.blueGrey),
          _metric('Verified data', '${inventory['verifiedMb']} MB'),
          _metric('Transferable', '${inventory['transferableMb']} MB'),
          _metric('Reserved', '${inventory['reservedMb']} MB', color: Colors.orange.shade800),
        ]),
        _title('Real test transfers (selected dates)'),
        Wrap(children: <Widget>[
          _metric('Successful', '${transfers['successful']}'),
          _metric('Failed', '${transfers['failed']}', color: Colors.red.shade700),
          _metric('Pending reconciliation', '${transfers['pendingReconciliation']}', color: Colors.orange.shade800),
          _metric('Success rate', _percent(transfers['successRate'])),
          _metric('Average total time', _seconds(timing['totalMs'])),
          _metric('Estimated data cost', '₦${transfers['estimatedDataCost']}'),
        ]),
        _title('Speed (measured, successful transfers)'),
        Text('Queue ${_seconds(timing['queueMs'])} • Dispatch ${_seconds(timing['dispatchMs'])} (target 1–3 s) • '
            'Controller response ${_seconds(timing['controllerResponseMs'])} • Execution ${_seconds(timing['executionMs'])} • '
            'Confirmation ${_seconds(timing['confirmationMs'])}'),
        const Text('Execution includes the operator sending by hand. The 3–5 s target needs an authorized API.',
            style: TextStyle(fontSize: 12, color: Colors.black54)),
        _title('Network success rates'),
        for (final n in _maps(data['networks']))
          ListTile(
            dense: true,
            title: Text('${n['network']} — ${_percent(n['successRate'])}'),
            subtitle: LinearProgressIndicator(
              value: ((n['successRate'] as num?) ?? 0) / 100,
              color: _green,
              backgroundColor: Colors.grey.shade200,
            ),
            trailing: Text('${n['transfers']} • ${_seconds(n['avgTotalMs'])}'),
          ),
        _title('Inventory discrepancies'),
        if (differences.isEmpty) const Text('None pending.'),
        for (final d in differences)
          ListTile(
            dense: true,
            leading: Icon(Icons.report_problem_outlined, color: Colors.red.shade700),
            title: Text('${d['network']}: ${d['differenceMb']} MB pending investigation'),
            subtitle: Text('Expected ${d['expectedMb']} MB, verified ${d['observedMb']} MB. Explain it in Real Test Inventory.'),
          ),
        _title('Daily inventory movement'),
        if (_maps(data['movements']).isEmpty) const Text('No movement in these dates.'),
        for (final m in _maps(data['movements']))
          Text('${m['date']}  loaded ${m['loadedMb']} MB • transferred ${m['transferredMb']} MB • unexplained ${m['unexplainedMb']} MB'),
        ..._routingSection(),
        _title('Automatic execution readiness'),
        for (final c in _maps(readiness['checks']))
          ListTile(
            dense: true,
            leading: Icon(c['ready'] == true ? Icons.check_circle : Icons.cancel_outlined,
                color: c['ready'] == true ? _green : Colors.red.shade700),
            title: Text('${c['label']}'),
          ),
        _title('Recent activity'),
        for (final a in _maps(data['recentActivity']))
          Text('${a['createdAt']}  ${a['summary']}', style: const TextStyle(fontSize: 12)),
      ],
    );
  }

  List<Widget> _routingSection() {
    final routing = _routing;
    if (routing == null) return <Widget>[];
    return <Widget>[
      _title('Provider comparison — shadow mode (advice only, customers unaffected)'),
      Wrap(
        spacing: 10,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: <Widget>[
          DropdownButton<String>(
            value: _network,
            items: <DropdownMenuItem<String>>[for (final n in _networks) DropdownMenuItem<String>(value: n, child: Text(n))],
            onChanged: (v) {
              setState(() => _network = v ?? _network);
              _load();
            },
          ),
          Text('Recommended for 1 GB: ${routing['recommended'] ?? 'none'}', style: const TextStyle(fontWeight: FontWeight.w800)),
          TextButton(onPressed: _editRules, child: const Text('Edit priorities and prices')),
        ],
      ),
      for (final c in _maps(routing['candidates']))
        Card(
          child: ListTile(
            dense: true,
            title: Text('${c['priority']}. ${c['provider']}${c['enabled'] == true ? '' : ' (off)'}'),
            subtitle: Text('${c['available'] == true ? 'Available' : 'Not available'} • '
                'Cost/GB ${c['costPerGb'] == null ? 'not set' : '₦${c['costPerGb']}'} • '
                'Expected profit ${c['expectedProfit'] == null ? '—' : '₦${c['expectedProfit']}'} • '
                'Success ${_percent(c['successRate'])} of ${c['attempts']} • ${_seconds(c['avgMs'])}'),
          ),
        ),
    ];
  }

  Future<void> _editRules() async {
    final rules = _map(_routing?['rules']);
    final saved = _map(rules['providers']);
    final priority = <String, TextEditingController>{
      for (final p in _providers) p: TextEditingController(text: '${_map(saved[p])['priority'] ?? ''}'),
    };
    final cost = <String, TextEditingController>{
      for (final p in _providers.skip(1))
        p: TextEditingController(text: '${_map(_map(saved[p])['costPerGb'])[_network] ?? ''}'),
    };
    final price = TextEditingController(text: '${_map(rules['sellingPricePerGb'])[_network] ?? ''}');
    var problem = '';
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          title: Text('Shadow rules — $_network'),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: <Widget>[
              for (final p in _providers)
                TextField(controller: priority[p], decoration: InputDecoration(labelText: '$p priority (1 = first)')),
              for (final p in _providers.skip(1))
                TextField(controller: cost[p], decoration: InputDecoration(labelText: '$p cost per GB (₦)')),
              TextField(controller: price, decoration: const InputDecoration(labelText: 'Selling price per GB (₦)')),
              if (problem.isNotEmpty) Text(problem, style: TextStyle(color: Colors.red.shade700)),
            ]),
          ),
          actions: <Widget>[
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            ElevatedButton(
              onPressed: () async {
                try {
                  await widget.api.saveShadowRules(<String, dynamic>{
                    'providers': <String, dynamic>{
                      for (final p in _providers)
                        p: <String, dynamic>{
                          if (priority[p]!.text.trim().isNotEmpty) 'priority': priority[p]!.text.trim(),
                          if (cost[p] != null) 'costPerGb': <String, String>{_network: cost[p]!.text.trim()},
                        },
                    },
                    'sellingPricePerGb': <String, String>{_network: price.text.trim()},
                  });
                  if (ctx.mounted) Navigator.pop(ctx);
                  await _load();
                } catch (e) {
                  if (ctx.mounted) setDlg(() => problem = e.toString().replaceFirst('Exception: ', ''));
                }
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
  }
}
