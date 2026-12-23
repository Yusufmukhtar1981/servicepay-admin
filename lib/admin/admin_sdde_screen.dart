import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'admin_sdde_api.dart';
import 'admin_sdde_command.dart';
import 'admin_sdde_real_lab.dart';

const Color _sddeGreen = Color(0xFF0B6E4F);
const Color _sddeDark = Color(0xFF073B2A);

class AdminSddeScreen extends StatefulWidget {
  const AdminSddeScreen({super.key, this.api});
  final AdminSddeApi? api;

  @override
  State<AdminSddeScreen> createState() => _AdminSddeScreenState();
}

class _AdminSddeScreenState extends State<AdminSddeScreen> with SingleTickerProviderStateMixin {
  late final AdminSddeApi _api;
  late final TabController _tabs;

  String _mode = 'SANDBOX';
  String _profitPeriod = 'monthly';
  String _txFilterProvider = 'ALL';
  String _txFilterStatus = 'ALL';
  String _txFilterNetwork = 'ALL';
  bool _loading = true;
  String _error = '';

  Map<String, dynamic> _overview = <String, dynamic>{};
  List<Map<String, dynamic>> _inventory = <Map<String, dynamic>>[];
  List<Map<String, dynamic>> _devices = <Map<String, dynamic>>[];
  List<Map<String, dynamic>> _pricing = <Map<String, dynamic>>[];
  Map<String, dynamic> _profitReport = <String, dynamic>{};
  List<Map<String, dynamic>> _transactions = <Map<String, dynamic>>[];
  List<Map<String, dynamic>> _resellers = <Map<String, dynamic>>[];
  List<Map<String, dynamic>> _audits = <Map<String, dynamic>>[];

  @override
  void initState() {
    super.initState();
    _api = widget.api ?? AdminSddeApi();
    _tabs = TabController(length: 10, vsync: this);
    _loadAll();
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  Future<void> _loadAll() async {
    setState(() {
      _loading = true;
      _error = '';
    });
    try {
      final results = await Future.wait<dynamic>(<Future<dynamic>>[
        _api.getOverview(mode: _mode),
        _api.getInventory(mode: _mode),
        _api.getSimDevices(mode: _mode),
        _api.getPricing(mode: _mode),
        _api.getProfitReport(mode: _mode, period: _profitPeriod),
        _api.getTransactions(mode: _mode),
        _api.getResellers(),
        _api.getAuditLogs(),
      ]);
      if (!mounted) return;
      setState(() {
        _overview = Map<String, dynamic>.from(results[0] as Map);
        _inventory = List<Map<String, dynamic>>.from(results[1] as List);
        _devices = List<Map<String, dynamic>>.from(results[2] as List);
        _pricing = List<Map<String, dynamic>>.from(results[3] as List);
        _profitReport = Map<String, dynamic>.from(results[4] as Map);
        _transactions = List<Map<String, dynamic>>.from(results[5] as List);
        _resellers = List<Map<String, dynamic>>.from(results[6] as List);
        _audits = List<Map<String, dynamic>>.from(results[7] as List);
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

  void _snack(String msg, {bool error = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(msg), backgroundColor: error ? Colors.red.shade700 : _sddeGreen),
    );
  }

  String _naira(dynamic v) => '₦${(num.tryParse('${v ?? 0}') ?? 0).toStringAsFixed(2)}';

  Future<void> _toggleKillSwitch(bool nextState) async {
    try {
      await _api.updateSettings(<String, dynamic>{
        'emergencyKillSwitch': nextState,
        'emergencyKillSwitchReason': nextState ? 'Activated by Head Office from SDDE dashboard' : '',
      });
      _snack(nextState ? 'Emergency Kill Switch ACTIVATED.' : 'Emergency Kill Switch cleared.');
      await _loadAll();
    } catch (e) {
      _snack(e.toString(), error: true);
    }
  }

  Future<void> _openCreateInventoryDialog() async {
    String network = 'MTN';
    String category = 'SME';
    final supplierCtrl = TextEditingController();
    final qtyCtrl = TextEditingController(text: '100');
    final costCtrl = TextEditingController(text: '25000');
    final sellCtrl = TextEditingController(text: '300');
    final thresholdCtrl = TextEditingController(text: '10');
    bool busy = false;

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          title: Text('Add $_mode Data Inventory'),
          content: SizedBox(
            width: 440,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  DropdownButtonFormField<String>(
                    // ignore: deprecated_member_use
                    value: network,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Network *'),
                    items: const <String>['MTN', 'AIRTEL', 'GLO', '9MOBILE']
                        .map((n) => DropdownMenuItem(value: n, child: Text(n == '9MOBILE' ? '9mobile / T2' : n)))
                        .toList(),
                    onChanged: (v) => setDlg(() => network = v ?? network),
                  ),
                  DropdownButtonFormField<String>(
                    // ignore: deprecated_member_use
                    value: category,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Data Category *'),
                    items: const <String>['SME', 'CORPORATE_GIFTING', 'DIRECT_DATA', 'OTHER']
                        .map((c) => DropdownMenuItem(value: c, child: Text(c)))
                        .toList(),
                    onChanged: (v) => setDlg(() => category = v ?? category),
                  ),
                  TextField(controller: supplierCtrl, decoration: const InputDecoration(labelText: 'Authorized Supplier *')),
                  TextField(controller: qtyCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Purchased Quantity (GB) *')),
                  TextField(controller: costCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Total Purchase Cost (₦) *')),
                  TextField(controller: sellCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Normal Selling Price per GB (₦) *')),
                  TextField(controller: thresholdCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Low Stock Alert Threshold (GB)')),
                ],
              ),
            ),
          ),
          actions: <Widget>[
            TextButton(onPressed: busy ? null : () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: _sddeGreen, foregroundColor: Colors.white),
              onPressed: busy
                  ? null
                  : () async {
                      setDlg(() => busy = true);
                      try {
                        await _api.createInventory(<String, dynamic>{
                          'mode': _mode,
                          'network': network,
                          'category': category,
                          'supplierName': supplierCtrl.text.trim(),
                          'unit': 'GB',
                          'totalQuantity': double.tryParse(qtyCtrl.text.trim()) ?? 0,
                          'purchaseCostTotal': double.tryParse(costCtrl.text.trim()) ?? 0,
                          'sellingPriceNormal': double.tryParse(sellCtrl.text.trim()) ?? 0,
                          'lowStockThreshold': double.tryParse(thresholdCtrl.text.trim()) ?? 10,
                        });
                        if (ctx.mounted) Navigator.pop(ctx, true);
                        _snack('Inventory record added.');
                      } catch (e) {
                        setDlg(() => busy = false);
                        _snack(e.toString(), error: true);
                      }
                    },
              child: Text(busy ? 'Saving...' : 'Create Inventory'),
            ),
          ],
        ),
      ),
    );
    if (ok == true) await _loadAll();
  }

  Future<void> _openRegisterSimDialog() async {
    String network = 'MTN';
    String deviceType = 'ANDROID_CONTROLLER';
    final labelCtrl = TextEditingController();
    final phoneCtrl = TextEditingController();
    final urlCtrl = TextEditingController();
    bool busy = false;

    final reg = await showDialog<Map<String, dynamic>>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          title: const Text('Register Controller / SIM Hosting Device'),
          content: SizedBox(
            width: 440,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  DropdownButtonFormField<String>(
                    // ignore: deprecated_member_use
                    value: network,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Network *'),
                    items: const <String>['MTN', 'AIRTEL', 'GLO', '9MOBILE']
                        .map((n) => DropdownMenuItem(value: n, child: Text(n == '9MOBILE' ? '9mobile / T2' : n)))
                        .toList(),
                    onChanged: (v) => setDlg(() => network = v ?? network),
                  ),
                  DropdownButtonFormField<String>(
                    // ignore: deprecated_member_use
                    value: deviceType,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Controller / Integration Type'),
                    items: const <String>['ANDROID_CONTROLLER', 'GSM_GATEWAY', 'CLOUD_SIM_HOSTING', 'DIRECT_TELCO_API']
                        .map((t) => DropdownMenuItem(value: t, child: Text(t)))
                        .toList(),
                    onChanged: (v) => setDlg(() => deviceType = v ?? deviceType),
                  ),
                  TextField(controller: labelCtrl, decoration: const InputDecoration(labelText: 'Device Label *')),
                  TextField(controller: phoneCtrl, decoration: const InputDecoration(labelText: 'SIM Phone Number (stored masked) *')),
                  TextField(controller: urlCtrl, decoration: const InputDecoration(labelText: 'Authorized Adapter Endpoint URL (optional)')),
                ],
              ),
            ),
          ),
          actions: <Widget>[
            TextButton(onPressed: busy ? null : () => Navigator.pop(ctx, null), child: const Text('Cancel')),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: _sddeGreen, foregroundColor: Colors.white),
              onPressed: busy
                  ? null
                  : () async {
                      setDlg(() => busy = true);
                      try {
                        final result = await _api.registerSimDevice(<String, dynamic>{
                          'mode': _mode,
                          'network': network,
                          'deviceType': deviceType,
                          'label': labelCtrl.text.trim(),
                          'simPhone': phoneCtrl.text.trim(),
                          'endpointUrl': urlCtrl.text.trim(),
                        });
                        if (ctx.mounted) Navigator.pop(ctx, result);
                      } catch (e) {
                        setDlg(() => busy = false);
                        _snack(e.toString(), error: true);
                      }
                    },
              child: Text(busy ? 'Registering...' : 'Register Device'),
            ),
          ],
        ),
      ),
    );

    if (reg == null || !mounted) return;

    final Map<String, dynamic> creds =
        reg['pairingCredentials'] is Map ? Map<String, dynamic>.from(reg['pairingCredentials'] as Map) : <String, dynamic>{};
    final Map<String, dynamic> device =
        reg['device'] is Map ? Map<String, dynamic>.from(reg['device'] as Map) : <String, dynamic>{};
    final String deviceCode = (creds['deviceCode'] ?? device['deviceCode'] ?? '').toString();
    final String authToken = (creds['oneTimeDeviceAuthToken'] ?? reg['oneTimeDeviceAuthToken'] ?? '').toString();
    final String label = (creds['deviceLabel'] ?? device['label'] ?? '').toString();
    final String apiBaseUrl = (creds['apiBaseUrl'] ?? 'https://api.servicepay.ng/api/sdde').toString();

    if (deviceCode.isNotEmpty && authToken.isNotEmpty) {
      await _showPairingCredentialsDialog(
        deviceCode: deviceCode,
        authToken: authToken,
        label: label,
        apiBaseUrl: apiBaseUrl,
      );
    } else {
      _snack('Device registered, but pairing token was not returned. Use "Generate New Pairing Token".', error: true);
    }
    if (mounted) await _loadAll();
  }

  Future<void> _openSandboxSimDialog() async {
    String network = 'MTN';
    String outcome = 'SUCCESS';
    final settings = _overview['settings'] as Map? ?? const <String, dynamic>{};
    String sandboxRoute = (settings['sandboxExecutionRoute'] ?? 'SERVICEPAY_DIRECT_INVENTORY').toString();
    if (!const <String>['SERVICEPAY_DIRECT_INVENTORY', 'TELECOM_ABODE', 'VTUGATE'].contains(sandboxRoute)) {
      sandboxRoute = 'SERVICEPAY_DIRECT_INVENTORY';
    }
    final phoneCtrl = TextEditingController(text: '08030001234');
    final planCtrl = TextEditingController(text: 'MTN_1GB_SME');
    bool busy = false;

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          title: const Text('Sandbox Data Vending Simulator'),
          content: SizedBox(
            width: 460,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  const Text(
                    'Simulates routing, atomic direct inventory reservation/consumption, and provider outcomes with ZERO real wallet debits or telecom delivery.',
                    style: TextStyle(fontSize: 12.5, color: Colors.black54),
                  ),
                  const SizedBox(height: 8),
                  DropdownButtonFormField<String>(
                    // ignore: deprecated_member_use
                    value: sandboxRoute,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Sandbox Execution Route'),
                    items: const <MapEntry<String, String>>[
                      MapEntry('SERVICEPAY_DIRECT_INVENTORY', 'SERVICEPAY_DIRECT_INVENTORY (Atomic Direct Pool)'),
                      MapEntry('TELECOM_ABODE', 'TELECOM_ABODE (Simulated External Provider)'),
                      MapEntry('VTUGATE', 'VTUGATE (Simulated External Provider)'),
                    ]
                        .map((e) => DropdownMenuItem(value: e.key, child: Text(e.value)))
                        .toList(),
                    onChanged: (v) => setDlg(() => sandboxRoute = v ?? sandboxRoute),
                  ),
                  DropdownButtonFormField<String>(
                    // ignore: deprecated_member_use
                    value: network,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Network'),
                    items: const <String>['MTN', 'AIRTEL', 'GLO', '9MOBILE']
                        .map((n) => DropdownMenuItem(value: n, child: Text(n)))
                        .toList(),
                    onChanged: (v) => setDlg(() => network = v ?? network),
                  ),
                  TextField(controller: planCtrl, decoration: const InputDecoration(labelText: 'Plan Code')),
                  TextField(controller: phoneCtrl, decoration: const InputDecoration(labelText: 'Test Recipient Phone')),
                  DropdownButtonFormField<String>(
                    // ignore: deprecated_member_use
                    value: outcome,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Simulated Provider Outcome'),
                    items: const <String>['SUCCESS', 'DEFINITIVE_FAILURE', 'TIMEOUT', 'PENDING']
                        .map((o) => DropdownMenuItem(value: o, child: Text(o)))
                        .toList(),
                    onChanged: (v) => setDlg(() => outcome = v ?? outcome),
                  ),
                ],
              ),
            ),
          ),
          actions: <Widget>[
            TextButton(onPressed: busy ? null : () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: _sddeGreen, foregroundColor: Colors.white),
              onPressed: busy
                  ? null
                  : () async {
                      setDlg(() => busy = true);
                      try {
                        final res = await _api.simulateSandboxPurchase(<String, dynamic>{
                          'network': network,
                          'planCode': planCtrl.text.trim(),
                          'recipientPhone': phoneCtrl.text.trim(),
                          'volumeMb': 1024,
                          'sandboxRoute': sandboxRoute,
                          'requireInventoryStrict': sandboxRoute == 'SERVICEPAY_DIRECT_INVENTORY',
                          'simulatedOutcome': outcome,
                          'idempotencyKey': 'sbx-${DateTime.now().millisecondsSinceEpoch}',
                        });
                        if (ctx.mounted) Navigator.pop(ctx, true);
                        final tx = res['transaction'] as Map? ?? const <String, dynamic>{};
                        _snack('Sandbox simulation ${tx['reference']} -> ${tx['status']} (${tx['providerUsed']})');
                      } catch (e) {
                        setDlg(() => busy = false);
                        _snack(e.toString(), error: true);
                      }
                    },
              child: Text(busy ? 'Running...' : 'Run Simulation'),
            ),
          ],
        ),
      ),
    );
    if (ok == true) await _loadAll();
  }

  Widget _kpiCard(String label, String value, IconData icon, {Color color = _sddeGreen}) {
    return SizedBox(
      width: 205,
      child: Card(
        elevation: 1,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Icon(icon, color: color, size: 20),
              const SizedBox(height: 8),
              Text(value, style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: color)),
              const SizedBox(height: 4),
              Text(label, style: const TextStyle(fontSize: 12, color: Colors.black54)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildOverviewTab() {
    final kpis = _overview['kpis'] as Map? ?? const <String, dynamic>{};
    final providers = _overview['providerAvailability'] as Map? ?? const <String, dynamic>{};
    final providerPerf = _overview['providerPerformance'] as List? ?? const <dynamic>[];
    final invUtil = _overview['inventoryUtilization'] as List? ?? const <dynamic>[];
    final alerts = _overview['lowInventoryAlerts'] as List? ?? const <dynamic>[];
    final bool isSandbox = _mode == 'SANDBOX';
    final String revTitle = isSandbox ? 'Simulated Sales Revenue' : 'Actual Production Revenue';
    final String profitTitle = isSandbox ? 'Simulated Gross Profit' : 'Actual Gross Profit';

    return ListView(
      padding: const EdgeInsets.all(16),
      children: <Widget>[
        Container(
          padding: const EdgeInsets.all(12),
          margin: const EdgeInsets.only(bottom: 14),
          decoration: BoxDecoration(
            color: isSandbox ? Colors.amber.shade50 : Colors.green.shade50,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: isSandbox ? Colors.amber.shade300 : _sddeGreen),
          ),
          child: Text(
            isSandbox
                ? 'SANDBOX SIMULATION MODE — All revenue, costs, and Simulated Gross Profit below are strictly isolated from customer wallets, production inventory, provider balances, and live financial reports.'
                : 'PRODUCTION MODE — Live Telecom Abode & VTUGATE routing remains protected; real direct data execution requires verified supplier approval.',
            style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
          ),
        ),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: <Widget>[
            _kpiCard('Available Direct Inventory', '${kpis['totalAvailableInventoryGb'] ?? 0} GB', Icons.inventory_2_outlined),
            _kpiCard('Reserved Inventory', '${kpis['totalReservedInventoryGb'] ?? 0} GB', Icons.lock_clock_outlined, color: Colors.orange.shade800),
            _kpiCard('Consumed Inventory', '${kpis['totalConsumedInventoryGb'] ?? 0} GB', Icons.data_usage_rounded, color: _sddeDark),
            _kpiCard(revTitle, _naira(kpis['totalSalesRevenue']), Icons.payments_outlined),
            _kpiCard(isSandbox ? 'Simulated Fulfillment Cost' : 'Fulfillment Cost', _naira(kpis['totalFulfillmentCost']), Icons.account_balance_wallet_outlined),
            _kpiCard(profitTitle, _naira(kpis['grossProfit']), Icons.trending_up_rounded),
            _kpiCard('Successful Transactions', '${kpis['successfulTransactions'] ?? 0}', Icons.check_circle_outline),
            _kpiCard('Pending / Ambiguous', '${kpis['pendingTransactions'] ?? 0}', Icons.hourglass_top_rounded, color: Colors.orange.shade800),
            _kpiCard('Failed Transactions', '${kpis['failedTransactions'] ?? 0}', Icons.error_outline, color: Colors.red.shade700),
            _kpiCard('Refunded Transactions', '${kpis['refundedTransactions'] ?? 0}', Icons.replay_rounded, color: Colors.blueGrey),
            _kpiCard('Success Rate', '${kpis['transactionSuccessRate'] ?? 0}%', Icons.verified_outlined),
            _kpiCard('Avg Processing Time', '${kpis['averageProcessingTimeMs'] ?? 0} ms', Icons.speed_rounded),
            _kpiCard('Connected Devices', '${kpis['connectedDevicesCount'] ?? 0} / ${kpis['totalDevicesCount'] ?? 0}', Icons.android_rounded),
            _kpiCard('Low Inventory Alerts', '${kpis['lowInventoryAlertsCount'] ?? 0}', Icons.warning_amber_rounded, color: Colors.amber.shade800),
          ],
        ),
        if (invUtil.isNotEmpty) ...<Widget>[
          const SizedBox(height: 18),
          const Text('Inventory Utilization', style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          for (final item in invUtil)
            Builder(
              builder: (_) {
                final m = item is Map ? item : const <String, dynamic>{};
                final double pct = ((num.tryParse('${m['utilizationPercent'] ?? 0}') ?? 0).toDouble() / 100.0).clamp(0.0, 1.0);
                return Card(
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: <Widget>[
                            Text('${m['network']} ${m['category']} — ${m['supplierName']}', style: const TextStyle(fontWeight: FontWeight.w700)),
                            Text('${m['utilizationPercent'] ?? 0}% used', style: const TextStyle(fontWeight: FontWeight.w700, color: _sddeGreen)),
                          ],
                        ),
                        const SizedBox(height: 6),
                        LinearProgressIndicator(value: pct, minHeight: 8, color: _sddeGreen, backgroundColor: Colors.grey.shade200),
                        const SizedBox(height: 6),
                        Text(
                          'Available: ${m['availableQuantity']} ${m['unit']}  •  Reserved: ${m['reservedQuantity']} ${m['unit']}  •  Consumed: ${m['consumedQuantity']} ${m['unit']}  •  Total: ${m['totalQuantity']} ${m['unit']}',
                          style: const TextStyle(fontSize: 12, color: Colors.black54),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
        ],
        if (providerPerf.isNotEmpty) ...<Widget>[
          const SizedBox(height: 18),
          const Text('Provider Performance Breakdown', style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          for (final p in providerPerf)
            Builder(
              builder: (_) {
                final m = p is Map ? p : const <String, dynamic>{};
                return Card(
                  child: ListTile(
                    leading: Icon(
                      m['provider'] == 'SERVICEPAY_DIRECT_INVENTORY' ? Icons.inventory_rounded : Icons.hub_outlined,
                      color: _sddeGreen,
                    ),
                    title: Text('${m['provider']} — ${m['transactions']} txns (${m['successRate']}% success)', style: const TextStyle(fontWeight: FontWeight.w700)),
                    subtitle: Text(
                      '$revTitle: ${_naira(m['revenue'])}  •  Cost: ${_naira(m['cost'])}  •  $profitTitle: ${_naira(m['grossProfit'])}  •  Avg: ${m['avgLatencyMs']}ms',
                    ),
                  ),
                );
              },
            ),
        ],
        const SizedBox(height: 18),
        const Text('Provider Availability & Health', style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
        const SizedBox(height: 8),
        Wrap(
          spacing: 10,
          runSpacing: 8,
          children: providers.entries.map((e) {
            final info = e.value is Map ? e.value as Map : const <String, dynamic>{};
            final st = '${info['status'] ?? 'UNCONFIGURED'}';
            return Chip(
              avatar: Icon(Icons.circle, size: 12, color: st == 'HEALTHY' ? _sddeGreen : Colors.orange),
              label: Text('${e.key}: $st'),
            );
          }).toList(),
        ),
        if (alerts.isNotEmpty) ...<Widget>[
          const SizedBox(height: 18),
          const Text('Low Inventory Alerts', style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: Colors.deepOrange)),
          for (final a in alerts)
            Card(
              color: Colors.orange.shade50,
              child: ListTile(
                leading: const Icon(Icons.warning_amber_rounded, color: Colors.deepOrange),
                title: Text('${a['network']} ${a['category']} — ${a['supplierName']}'),
                subtitle: Text('Available: ${a['availableQuantity']} ${a['unit']} (Threshold: ${a['lowStockThreshold']} ${a['unit']})'),
              ),
            ),
        ],
      ],
    );
  }

  Widget _buildInventoryTab() {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: <Widget>[
        Row(
          children: <Widget>[
            const Expanded(
              child: Text(
                'Atomic Data Inventory (not proof of transferable data until verified with authorized supplier)',
                style: TextStyle(fontSize: 13, color: Colors.black54),
              ),
            ),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(backgroundColor: _sddeGreen, foregroundColor: Colors.white),
              onPressed: _openCreateInventoryDialog,
              icon: const Icon(Icons.add),
              label: const Text('Add Inventory'),
            ),
          ],
        ),
        const SizedBox(height: 12),
        if (_inventory.isEmpty)
          const Card(child: Padding(padding: EdgeInsets.all(20), child: Text('No inventory records in this mode yet.'))),
        for (final inv in _inventory)
          Card(
            child: ListTile(
              title: Text('${inv['network']} • ${inv['category']} • ${inv['supplierName']} (${inv['status']})'),
              subtitle: Text(
                'Available: ${inv['availableQuantity']} ${inv['unit']} | Reserved: ${inv['reservedQuantity']} | Consumed: ${inv['consumedQuantity']} | Cost: ${_naira(inv['purchaseCostTotal'])} | Sell: ${_naira(inv['sellingPriceNormal'])}',
              ),
              trailing: Chip(
                label: Text(inv['supplierVerified'] == true ? 'Verified' : 'Unverified'),
                backgroundColor: inv['supplierVerified'] == true ? Colors.green.shade100 : Colors.orange.shade100,
              ),
            ),
          ),
      ],
    );
  }

  Widget _copyableCredentialRow(String fieldLabel, String value, {bool monospace = false}) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.grey.shade50,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Colors.grey.shade300),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: <Widget>[
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(fieldLabel, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Colors.black54)),
                const SizedBox(height: 3),
                SelectableText(
                  value,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    fontFamily: monospace ? 'monospace' : null,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          OutlinedButton.icon(
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: value));
              _snack('$fieldLabel copied.');
            },
            icon: const Icon(Icons.copy_rounded, size: 15),
            label: const Text('Copy'),
          ),
        ],
      ),
    );
  }

  Future<void> _showPairingCredentialsDialog({
    required String deviceCode,
    required String authToken,
    required String label,
    String apiBaseUrl = 'https://api.servicepay.ng/api/sdde',
  }) async {
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        title: const Text('Android Controller Pairing Credentials'),
        content: SizedBox(
          width: 500,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Container(
                  padding: const EdgeInsets.all(10),
                  margin: const EdgeInsets.only(bottom: 12),
                  decoration: BoxDecoration(
                    color: Colors.amber.shade50,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: Colors.amber.shade300),
                  ),
                  child: const Text(
                    'Enter these credentials into the "ServicePay Data Controller" Android app on the authorized company device. The secret pairing token is shown ONCE — you can always copy the Device Code or generate a new pairing token later.',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                  ),
                ),
                _copyableCredentialRow('Device Label', label),
                _copyableCredentialRow('Device Code', deviceCode, monospace: true),
                _copyableCredentialRow('One-Time Device Auth Token', authToken, monospace: true),
                _copyableCredentialRow('API Base URL', apiBaseUrl, monospace: true),
              ],
            ),
          ),
        ),
        actions: <Widget>[
          TextButton.icon(
            onPressed: () async {
              await Clipboard.setData(
                ClipboardData(
                  text: 'Device Label: $label\nDevice Code: $deviceCode\nDevice Auth Token: $authToken\nAPI Base URL: $apiBaseUrl',
                ),
              );
              _snack('All pairing credentials copied.');
            },
            icon: const Icon(Icons.copy_all_rounded, size: 17),
            label: const Text('Copy All'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: _sddeGreen, foregroundColor: Colors.white),
            onPressed: () => Navigator.pop(ctx),
            child: const Text('I Have Saved These Credentials'),
          ),
        ],
      ),
    );
  }

  Future<void> _openDeviceLogsDialog(Map<String, dynamic> device) async {
    try {
      final logs = await _api.getSimDeviceLogs(device['_id'].toString());
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text('Device Activity Logs — ${device['deviceCode']}'),
          content: SizedBox(
            width: 520,
            height: 360,
            child: logs.isEmpty
                ? const Center(child: Text('No device activity logged yet.'))
                : ListView.separated(
                    itemCount: logs.length,
                    separatorBuilder: (_, __) => const Divider(height: 1),
                    itemBuilder: (_, i) {
                      final l = logs[i];
                      return ListTile(
                        dense: true,
                        title: Text('${l['eventType']} (${l['status'] ?? 'OK'})', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                        subtitle: Text('${l['message'] ?? ''}\n${l['createdAt'] ?? ''}', style: const TextStyle(fontSize: 11.5)),
                      );
                    },
                  ),
          ),
          actions: <Widget>[TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Close'))],
        ),
      );
    } catch (e) {
      _snack(e.toString(), error: true);
    }
  }

  Color _deviceStatusColor(String status) {
    switch (status) {
      case 'ONLINE':
        return _sddeGreen;
      case 'DEGRADED':
        return Colors.orange.shade800;
      case 'REVOKED':
        return Colors.red.shade700;
      default:
        return Colors.blueGrey;
    }
  }

  Widget _buildSimHostingTab() {
    final int onlineCount = _devices.where((d) => (d['actualConnectionStatus'] ?? d['onlineStatus']) == 'ONLINE').length;
    final int degradedCount = _devices.where((d) => (d['actualConnectionStatus'] ?? d['onlineStatus']) == 'DEGRADED').length;
    final int revokedCount = _devices.where((d) => (d['actualConnectionStatus'] ?? d['credentialStatus']) == 'REVOKED').length;
    final int offlineCount = _devices.length - onlineCount - degradedCount - revokedCount;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: <Widget>[
        Container(
          padding: const EdgeInsets.all(12),
          margin: const EdgeInsets.only(bottom: 12),
          decoration: BoxDecoration(
            color: Colors.amber.shade50,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: Colors.amber.shade300),
          ),
          child: const Text(
            'SIM Hosting & Android Data Controller Device Management — Real data-transfer execution remains strictly DISABLED until an authorized telecom or supplier integration is verified and approved. Sandbox inventory and simulations are isolated from production customer wallets.',
            style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
          ),
        ),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: <Widget>[
            _kpiCard('Connected (Online)', '$onlineCount', Icons.wifi_tethering_rounded, color: _sddeGreen),
            _kpiCard('Degraded Heartbeat', '$degradedCount', Icons.network_check_rounded, color: Colors.orange.shade800),
            _kpiCard('Offline Devices', '$offlineCount', Icons.portable_wifi_off_rounded, color: Colors.blueGrey),
            _kpiCard('Revoked Credentials', '$revokedCount', Icons.block_rounded, color: Colors.red.shade700),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: <Widget>[
            const Expanded(
              child: Text(
                'Device Management (Actual Connection Status from Live Heartbeats)',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
              ),
            ),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(backgroundColor: _sddeGreen, foregroundColor: Colors.white),
              onPressed: _openRegisterSimDialog,
              icon: const Icon(Icons.add_to_home_screen_rounded),
              label: const Text('Register Controller / SIM Device'),
            ),
          ],
        ),
        const SizedBox(height: 10),
        if (_devices.isEmpty)
          const Card(child: Padding(padding: EdgeInsets.all(20), child: Text('No SIM Hosting or Android Controller devices registered yet.'))),
        for (final d in _devices)
          Builder(
            builder: (_) {
              final String actualStatus = (d['actualConnectionStatus'] ?? d['onlineStatus'] ?? 'OFFLINE').toString();
              final Color badgeColor = _deviceStatusColor(actualStatus);
              final String battery = d['batteryLevel'] != null
                  ? '${d['batteryLevel']}%${d['isCharging'] == true ? ' (Charging)' : ''}'
                  : 'n/a';
              final String conn = (d['connectivityType'] ?? 'UNKNOWN').toString();
              final String operatorName = (d['networkOperator'] ?? '').toString().isNotEmpty
                  ? '${d['network']} (${d['networkOperator']})'
                  : '${d['network']}';
              final String lastHb = d['lastHeartbeatAt'] != null ? d['lastHeartbeatAt'].toString() : 'Never';
              final bool revoked = d['credentialStatus'] == 'REVOKED';

              return Card(
                margin: const EdgeInsets.only(bottom: 10),
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Row(
                        children: <Widget>[
                          Icon(
                            d['deviceType'] == 'ANDROID_CONTROLLER' ? Icons.android_rounded : Icons.sim_card_rounded,
                            color: badgeColor,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              '${d['label']} (${d['deviceCode']})',
                              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5),
                            ),
                          ),
                          Chip(
                            label: Text(actualStatus, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 11)),
                            backgroundColor: badgeColor,
                            visualDensity: VisualDensity.compact,
                          ),
                          const SizedBox(width: 8),
                          Switch(
                            value: d['enabled'] == true,
                            onChanged: revoked
                                ? null
                                : (v) async {
                                    try {
                                      await _api.updateSimDevice(d['_id'].toString(), <String, dynamic>{'enabled': v});
                                      await _loadAll();
                                    } catch (e) {
                                      _snack(e.toString(), error: true);
                                    }
                                  },
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Type: ${d['deviceType']}  •  Network: $operatorName  •  SIM: ${d['simPhoneMasked']}  •  Real Execution: DISABLED',
                        style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Battery: $battery  •  Internet: $conn  •  Device UID: ${(d['deviceUid'] ?? '').toString().isEmpty ? 'Unpaired' : d['deviceUid']}  •  Model: ${(d['deviceModel'] ?? '').toString().isEmpty ? 'n/a' : d['deviceModel']} (${d['appVersion'] ?? 'n/a'})',
                        style: const TextStyle(fontSize: 12, color: Colors.black54),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Last Heartbeat: $lastHb  •  Sandbox Simulations: ${d['transactionCount'] ?? 0}  •  Credential: ${d['credentialStatus'] ?? 'ACTIVE'}',
                        style: const TextStyle(fontSize: 12, color: Colors.black54),
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        children: <Widget>[
                          OutlinedButton.icon(
                            onPressed: () async {
                              final code = (d['deviceCode'] ?? '').toString();
                              await Clipboard.setData(ClipboardData(text: code));
                              _snack('Device Code ($code) copied.');
                            },
                            icon: const Icon(Icons.copy_rounded, size: 16),
                            label: Text('Copy Device Code (${d['deviceCode']})'),
                          ),
                          OutlinedButton.icon(
                            onPressed: () => _openDeviceLogsDialog(d),
                            icon: const Icon(Icons.list_alt_rounded, size: 16),
                            label: const Text('Activity Logs'),
                          ),
                          ElevatedButton.icon(
                            style: ElevatedButton.styleFrom(backgroundColor: _sddeGreen, foregroundColor: Colors.white),
                            onPressed: () async {
                              try {
                                final rot = await _api.rotateSimDeviceToken(d['_id'].toString());
                                await _loadAll();
                                final Map<String, dynamic> creds = rot['pairingCredentials'] is Map
                                    ? Map<String, dynamic>.from(rot['pairingCredentials'] as Map)
                                    : <String, dynamic>{};
                                final String tok = (creds['oneTimeDeviceAuthToken'] ?? rot['oneTimeDeviceAuthToken'] ?? '').toString();
                                final String code = (creds['deviceCode'] ?? d['deviceCode'] ?? '').toString();
                                final String apiUrl = (creds['apiBaseUrl'] ?? 'https://api.servicepay.ng/api/sdde').toString();
                                if (tok.isNotEmpty && mounted) {
                                  await _showPairingCredentialsDialog(
                                    deviceCode: code,
                                    authToken: tok,
                                    label: (creds['deviceLabel'] ?? d['label'] ?? '').toString(),
                                    apiBaseUrl: apiUrl,
                                  );
                                }
                              } catch (e) {
                                _snack(e.toString(), error: true);
                              }
                            },
                            icon: const Icon(Icons.key_rounded, size: 16),
                            label: const Text('Generate New Pairing Token'),
                          ),
                          if (!revoked)
                            OutlinedButton.icon(
                              style: OutlinedButton.styleFrom(foregroundColor: Colors.red.shade700),
                              onPressed: () async {
                                try {
                                  await _api.revokeSimDevice(d['_id'].toString(), reason: 'Revoked from Head Office Device Management');
                                  _snack('Device credentials revoked for ${d['deviceCode']}.');
                                  await _loadAll();
                                } catch (e) {
                                  _snack(e.toString(), error: true);
                                }
                              },
                              icon: const Icon(Icons.block_rounded, size: 16),
                              label: const Text('Revoke Credentials'),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
      ],
    );
  }

  Widget _buildRoutingTab() {
    final settings = _overview['settings'] as Map? ?? const <String, dynamic>{};
    final routing = settings['networkRouting'] as Map? ?? const <String, dynamic>{};
    final String selectedSandboxRoute = (settings['sandboxExecutionRoute'] ?? 'SERVICEPAY_DIRECT_INVENTORY').toString();

    return ListView(
      padding: const EdgeInsets.all(16),
      children: <Widget>[
        Card(
          color: Colors.green.shade50,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                const Text('Sandbox Execution Route (Head Office Controlled)', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
                const SizedBox(height: 4),
                const Text(
                  'Choose which provider handles Sandbox simulations (including Android Controller simulations). Selecting SERVICEPAY_DIRECT_INVENTORY enforces atomic inventory reservation and consumption. Production Telecom Abode & VTUGATE routing remains untouched.',
                  style: TextStyle(fontSize: 12.5, color: Colors.black87),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  // ignore: deprecated_member_use
                  value: const <String>['SERVICEPAY_DIRECT_INVENTORY', 'TELECOM_ABODE', 'VTUGATE', 'AUTO_ROUTING'].contains(selectedSandboxRoute)
                      ? selectedSandboxRoute
                      : 'SERVICEPAY_DIRECT_INVENTORY',
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Active Sandbox Execution Route',
                    filled: true,
                    fillColor: Colors.white,
                  ),
                  items: const <MapEntry<String, String>>[
                    MapEntry('SERVICEPAY_DIRECT_INVENTORY', 'SERVICEPAY_DIRECT_INVENTORY — Atomic Direct Inventory Pool'),
                    MapEntry('TELECOM_ABODE', 'TELECOM_ABODE — Simulated External Provider'),
                    MapEntry('VTUGATE', 'VTUGATE — Simulated External Provider'),
                    MapEntry('AUTO_ROUTING', 'AUTO_ROUTING — Use Per-Network Routing Table'),
                  ].map((e) => DropdownMenuItem(value: e.key, child: Text(e.value))).toList(),
                  onChanged: (v) async {
                    if (v == null) return;
                    try {
                      await _api.updateSettings(<String, dynamic>{'sandboxExecutionRoute': v});
                      _snack('Sandbox execution route updated to $v.');
                      await _loadAll();
                    } catch (e) {
                      _snack(e.toString(), error: true);
                    }
                  },
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),
        const Text(
          'Per-Network Routing Table (Live Telecom Abode & VTUGATE production routing remains untouched while liveRoutingEnabled = false)',
          style: TextStyle(fontSize: 13, color: Colors.black54),
        ),
        const SizedBox(height: 8),
        for (final net in const <String>['MTN', 'AIRTEL', 'GLO', '9MOBILE'])
          Builder(
            builder: (_) {
              final cfg = routing[net] is Map ? routing[net] as Map : const <String, dynamic>{};
              return Card(
                child: ListTile(
                  title: Text(net == '9MOBILE' ? '9mobile / T2' : net, style: const TextStyle(fontWeight: FontWeight.bold)),
                  subtitle: Text(
                    'Primary: ${cfg['primaryProvider'] ?? 'TELECOM_ABODE'} | Secondary: ${cfg['secondaryProvider'] ?? 'VTUGATE'} | Strategy: ${cfg['strategy'] ?? 'PRIMARY_SECONDARY'} | Auto-Fallback (definitive failure only): ${cfg['autoFallbackOnDefinitiveFailure'] == true ? 'ON' : 'OFF'}',
                  ),
                ),
              );
            },
          ),
      ],
    );
  }

  Future<void> _openPricingRuleDialog({Map<String, dynamic>? existing}) async {
    String network = (existing?['network'] ?? 'MTN').toString();
    String category = (existing?['category'] ?? 'SME').toString();
    final planCodeCtrl = TextEditingController(text: (existing?['planCode'] ?? 'MTN_1GB_SME').toString());
    final planNameCtrl = TextEditingController(text: (existing?['planName'] ?? 'MTN 1GB SME').toString());
    final supplierCtrl = TextEditingController(text: (existing?['supplierName'] ?? 'ServicePay Direct Inventory').toString());
    final volCtrl = TextEditingController(text: (existing?['volumeMb'] ?? 1024).toString());
    final costCtrl = TextEditingController(text: (existing?['costPrice'] ?? 250).toString());
    final sellCtrl = TextEditingController(text: (existing?['sellingPriceNormal'] ?? 300).toString());
    final aggCtrl = TextEditingController(text: (existing?['sellingPriceAggregator'] ?? 290).toString());
    final merchCtrl = TextEditingController(text: (existing?['sellingPriceMerchant'] ?? 285).toString());
    final resCtrl = TextEditingController(text: (existing?['sellingPriceReseller'] ?? 280).toString());
    bool active = existing?['active'] != false;
    bool busy = false;

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          title: Text(existing == null ? 'Create SDDE Pricing Rule' : 'Edit SDDE Pricing Rule'),
          content: SizedBox(
            width: 460,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  DropdownButtonFormField<String>(
                    // ignore: deprecated_member_use
                    value: network,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Network'),
                    items: const <String>['MTN', 'AIRTEL', 'GLO', '9MOBILE']
                        .map((n) => DropdownMenuItem(value: n, child: Text(n)))
                        .toList(),
                    onChanged: (v) => setDlg(() => network = v ?? network),
                  ),
                  DropdownButtonFormField<String>(
                    // ignore: deprecated_member_use
                    value: category,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Category'),
                    items: const <String>['SME', 'CORPORATE_GIFTING', 'DIRECT_DATA', 'OTHER']
                        .map((c) => DropdownMenuItem(value: c, child: Text(c)))
                        .toList(),
                    onChanged: (v) => setDlg(() => category = v ?? category),
                  ),
                  TextField(controller: planCodeCtrl, decoration: const InputDecoration(labelText: 'Plan Code *')),
                  TextField(controller: planNameCtrl, decoration: const InputDecoration(labelText: 'Plan Name *')),
                  TextField(controller: supplierCtrl, decoration: const InputDecoration(labelText: 'Authorized Supplier')),
                  TextField(controller: volCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Volume (MB, e.g. 1024 = 1GB)')),
                  TextField(controller: costCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Purchase Cost (₦)')),
                  TextField(controller: sellCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Normal Selling Price (₦)')),
                  TextField(controller: aggCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Aggregator Price (₦)')),
                  TextField(controller: merchCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Merchant Price (₦)')),
                  TextField(controller: resCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Reseller Price (₦)')),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Rule Enabled'),
                    value: active,
                    onChanged: (v) => setDlg(() => active = v),
                  ),
                ],
              ),
            ),
          ),
          actions: <Widget>[
            TextButton(onPressed: busy ? null : () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: _sddeGreen, foregroundColor: Colors.white),
              onPressed: busy
                  ? null
                  : () async {
                      setDlg(() => busy = true);
                      try {
                        await _api.upsertPricing(<String, dynamic>{
                          'mode': _mode,
                          'network': network,
                          'category': category,
                          'planCode': planCodeCtrl.text.trim(),
                          'planName': planNameCtrl.text.trim(),
                          'supplierName': supplierCtrl.text.trim(),
                          'volumeMb': num.tryParse(volCtrl.text.trim()) ?? 1024,
                          'costPrice': num.tryParse(costCtrl.text.trim()) ?? 0,
                          'sellingPriceNormal': num.tryParse(sellCtrl.text.trim()) ?? 0,
                          'sellingPriceAggregator': num.tryParse(aggCtrl.text.trim()) ?? 0,
                          'sellingPriceMerchant': num.tryParse(merchCtrl.text.trim()) ?? 0,
                          'sellingPriceReseller': num.tryParse(resCtrl.text.trim()) ?? 0,
                          'active': active,
                        });
                        if (ctx.mounted) Navigator.pop(ctx, true);
                        _snack('Pricing rule saved.');
                      } catch (e) {
                        setDlg(() => busy = false);
                        _snack(e.toString(), error: true);
                      }
                    },
              child: Text(busy ? 'Saving...' : 'Save Pricing Rule'),
            ),
          ],
        ),
      ),
    );
    if (ok == true) await _loadAll();
  }

  Widget _buildPricingTab() {
    final totals = _profitReport['totals'] as Map? ?? const <String, dynamic>{};
    final bool isSandbox = _mode == 'SANDBOX';
    final String profitLabel = isSandbox ? 'Simulated Gross Profit' : 'Actual Gross Profit';

    return ListView(
      padding: const EdgeInsets.all(16),
      children: <Widget>[
        Row(
          children: <Widget>[
            Expanded(
              child: Text(
                '$profitLabel ($_profitPeriod) — ${isSandbox ? 'Simulated Revenue' : 'Revenue'}: ${_naira(totals['revenue'])} | Cost: ${_naira(totals['cost'])} | $profitLabel: ${_naira(totals['grossProfit'])} (Commissions remain disabled)',
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
            DropdownButton<String>(
              value: _profitPeriod,
              items: const <String>['daily', 'weekly', 'monthly', 'yearly']
                  .map((p) => DropdownMenuItem(value: p, child: Text(p.toUpperCase())))
                  .toList(),
              onChanged: (v) async {
                if (v == null) return;
                setState(() => _profitPeriod = v);
                await _loadAll();
              },
            ),
            const SizedBox(width: 10),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(backgroundColor: _sddeGreen, foregroundColor: Colors.white),
              onPressed: () => _openPricingRuleDialog(),
              icon: const Icon(Icons.add),
              label: const Text('Add Pricing Rule'),
            ),
          ],
        ),
        const SizedBox(height: 12),
        if (_pricing.isEmpty)
          const Card(child: Padding(padding: EdgeInsets.all(20), child: Text('No SDDE pricing rules configured in this mode yet.'))),
        for (final r in _pricing)
          Builder(
            builder: (_) {
              final double cost = (num.tryParse('${r['costPrice'] ?? 0}') ?? 0).toDouble();
              final double sell = (num.tryParse('${r['sellingPriceNormal'] ?? 0}') ?? 0).toDouble();
              final double volGb = ((num.tryParse('${r['volumeMb'] ?? 1024}') ?? 1024).toDouble() / 1024.0).clamp(0.001, 10000);
              final double profitPerGb = (num.tryParse('${r['profitPerGb'] ?? ((sell - cost) / volGb)}') ?? 0).toDouble();
              final double marginPct = (num.tryParse('${r['profitMarginPercent'] ?? (sell > 0 ? ((sell - cost) / sell) * 100 : 0)}') ?? 0).toDouble();
              return Card(
                child: ListTile(
                  title: Text('${r['network']} • ${r['planName']} (${r['planCode']}) — ${r['supplierName'] ?? 'Direct Inventory'}', style: const TextStyle(fontWeight: FontWeight.w700)),
                  subtitle: Text(
                    'Purchase Cost: ${_naira(cost)}  |  Selling Price: ${_naira(sell)}  |  Profit/GB: ${_naira(profitPerGb)}  |  Margin: ${marginPct.toStringAsFixed(1)}%\nAggregator: ${_naira(r['sellingPriceAggregator'])}  •  Merchant: ${_naira(r['sellingPriceMerchant'])}  •  Reseller: ${_naira(r['sellingPriceReseller'])}',
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      IconButton(
                        tooltip: 'Edit Pricing Rule',
                        icon: const Icon(Icons.edit_outlined),
                        onPressed: () => _openPricingRuleDialog(existing: r),
                      ),
                      Switch(
                        value: r['active'] != false,
                        onChanged: (v) async {
                          try {
                            await _api.updatePricingStatus(r['_id'].toString(), <String, dynamic>{'active': v});
                            await _loadAll();
                          } catch (e) {
                            _snack(e.toString(), error: true);
                          }
                        },
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
      ],
    );
  }

  Widget _buildTransactionsTab() {
    final filtered = _transactions.where((tx) {
      if (_txFilterProvider != 'ALL' && (tx['providerUsed'] ?? '').toString() != _txFilterProvider) return false;
      if (_txFilterStatus != 'ALL' && (tx['status'] ?? '').toString() != _txFilterStatus) return false;
      if (_txFilterNetwork != 'ALL' && (tx['network'] ?? '').toString() != _txFilterNetwork) return false;
      return true;
    }).toList();

    return ListView(
      padding: const EdgeInsets.all(16),
      children: <Widget>[
        Row(
          children: <Widget>[
            Expanded(
              child: Text(
                'Unified SDDE Transaction Monitor (${filtered.length} of ${_transactions.length})',
                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
              ),
            ),
            if (_mode == 'SANDBOX')
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(backgroundColor: _sddeGreen, foregroundColor: Colors.white),
                onPressed: _openSandboxSimDialog,
                icon: const Icon(Icons.science_outlined),
                label: const Text('Run Sandbox Simulation'),
              ),
          ],
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 10,
          runSpacing: 8,
          children: <Widget>[
            DropdownButton<String>(
              value: _txFilterProvider,
              items: const <String>['ALL', 'SERVICEPAY_DIRECT_INVENTORY', 'TELECOM_ABODE', 'VTUGATE']
                  .map((p) => DropdownMenuItem(value: p, child: Text('Provider: $p')))
                  .toList(),
              onChanged: (v) => setState(() => _txFilterProvider = v ?? 'ALL'),
            ),
            DropdownButton<String>(
              value: _txFilterStatus,
              items: const <String>['ALL', 'SUCCESS', 'PENDING', 'AMBIGUOUS_TIMEOUT', 'FAILED', 'REFUNDED']
                  .map((s) => DropdownMenuItem(value: s, child: Text('Status: $s')))
                  .toList(),
              onChanged: (v) => setState(() => _txFilterStatus = v ?? 'ALL'),
            ),
            DropdownButton<String>(
              value: _txFilterNetwork,
              items: const <String>['ALL', 'MTN', 'AIRTEL', 'GLO', '9MOBILE']
                  .map((n) => DropdownMenuItem(value: n, child: Text('Network: $n')))
                  .toList(),
              onChanged: (v) => setState(() => _txFilterNetwork = v ?? 'ALL'),
            ),
          ],
        ),
        const SizedBox(height: 10),
        if (filtered.isEmpty)
          const Card(child: Padding(padding: EdgeInsets.all(20), child: Text('No transactions match the current filter.'))),
        for (final tx in filtered)
          Card(
            child: ListTile(
              title: Text('${tx['reference']} — ${tx['network']} ${tx['planCode']} (${tx['status']})'),
              subtitle: Text(
                'Recipient: ${tx['recipientPhone']} | Provider: ${tx['providerUsed']} | Sell: ${_naira(tx['sellingPrice'])} | Cost: ${_naira(tx['costPrice'])} | Profit: ${_naira(tx['grossProfit'])} | ${tx['processingDurationMs']}ms${tx['reconciliationRequired'] == true ? ' • RECONCILIATION REQUIRED' : ''}',
              ),
              trailing: Wrap(
                spacing: 6,
                children: <Widget>[
                  OutlinedButton(
                    onPressed: () async {
                      try {
                        await _api.requeryTransaction(tx['_id'].toString());
                        _snack('Requery completed for ${tx['reference']}.');
                        await _loadAll();
                      } catch (e) {
                        _snack(e.toString(), error: true);
                      }
                    },
                    child: const Text('Requery'),
                  ),
                  if (tx['status'] != 'SUCCESS' && tx['status'] != 'REFUNDED')
                    OutlinedButton(
                      onPressed: () async {
                        try {
                          await _api.refundTransaction(tx['_id'].toString(), 'Head Office manual refund');
                          _snack('Refund recorded for ${tx['reference']}.');
                          await _loadAll();
                        } catch (e) {
                          _snack(e.toString(), error: true);
                        }
                      },
                      child: const Text('Refund'),
                    ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildResellersTab() {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: <Widget>[
        const Text(
          'ServicePay Reseller Data API (/api/v1/sdde) — Sandbox enabled; external Production API access remains disabled until authorized by Head Office.',
          style: TextStyle(fontSize: 13, color: Colors.black54),
        ),
        const SizedBox(height: 12),
        if (_resellers.isEmpty)
          const Card(child: Padding(padding: EdgeInsets.all(20), child: Text('No reseller API clients registered yet.'))),
        for (final c in _resellers)
          Card(
            child: ListTile(
              title: Text('${c['name']} (${c['clientCode']}) — Key: ${c['apiKeyPrefix']}...'),
              subtitle: Text('Sandbox Balance: ${_naira(c['sandboxBalance'])} | Prod Enabled: ${c['productionEnabled'] == true ? 'YES' : 'NO'} | Rate Limit: ${c['rateLimitPerMinute']}/min'),
            ),
          ),
        const SizedBox(height: 18),
        const Text('Recent SDDE Audit Trail', style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
        for (final a in _audits.take(15))
          ListTile(
            dense: true,
            leading: const Icon(Icons.history, size: 16),
            title: Text('${a['action']} — ${a['summary']}'),
            subtitle: Text('${a['actorRole']} • ${a['mode']}'),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final settings = _overview['settings'] as Map? ?? const <String, dynamic>{};
    final bool killSwitch = settings['emergencyKillSwitch'] == true;

    return Scaffold(
      appBar: AppBar(
        backgroundColor: _sddeDark,
        foregroundColor: Colors.white,
        title: const Text('ServicePay Direct Data Engine (SDDE)'),
        actions: <Widget>[
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
            child: ChoiceChip(
              label: Text(_mode, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
              selected: true,
              selectedColor: _mode == 'SANDBOX' ? Colors.amber.shade700 : _sddeGreen,
              onSelected: (_) {
                setState(() => _mode = _mode == 'SANDBOX' ? 'PRODUCTION' : 'SANDBOX');
                _loadAll();
              },
            ),
          ),
          TextButton.icon(
            style: TextButton.styleFrom(foregroundColor: killSwitch ? Colors.red.shade200 : Colors.white),
            onPressed: () => _toggleKillSwitch(!killSwitch),
            icon: Icon(killSwitch ? Icons.power_off : Icons.shield_outlined, size: 18),
            label: Text(killSwitch ? 'Kill Switch ON' : 'Kill Switch'),
          ),
          IconButton(icon: const Icon(Icons.refresh), onPressed: _loadAll),
        ],
        bottom: TabBar(
          controller: _tabs,
          isScrollable: true,
          indicatorColor: Colors.white,
          labelColor: Colors.white,
          unselectedLabelColor: Colors.white70,
          tabs: const <Tab>[
            Tab(text: 'Command Center'),
            Tab(text: 'Overview'),
            Tab(text: 'Real Transfer Lab'),
            Tab(text: 'Real Test Inventory'),
            Tab(text: 'Inventory'),
            Tab(text: 'SIM Hosting'),
            Tab(text: 'Smart Routing'),
            Tab(text: 'Pricing & Profit'),
            Tab(text: 'Transactions'),
            Tab(text: 'Reseller API & Audit'),
          ],
        ),
      ),
      body: Column(
        children: <Widget>[
          if (killSwitch)
            Container(
              width: double.infinity,
              color: Colors.red.shade700,
              padding: const EdgeInsets.all(10),
              child: const Text(
                'EMERGENCY KILL SWITCH ACTIVE — All SDDE data routing and execution is paused.',
                style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                textAlign: TextAlign.center,
              ),
            ),
          if (_error.isNotEmpty)
            Container(
              width: double.infinity,
              color: Colors.red.shade50,
              padding: const EdgeInsets.all(10),
              child: Text(_error, style: TextStyle(color: Colors.red.shade900)),
            ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator(color: _sddeGreen))
                : TabBarView(
                    controller: _tabs,
                    children: <Widget>[
                      SddeCommandTab(api: _api),
                      _buildOverviewTab(),
                      SddeRealLabTab(api: _api),
                      SddeRealLabTab(api: _api, inventorySection: true),
                      _buildInventoryTab(),
                      _buildSimHostingTab(),
                      _buildRoutingTab(),
                      _buildPricingTab(),
                      _buildTransactionsTab(),
                      _buildResellersTab(),
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}
