import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'admin_api_configuration.dart';
import 'admin_control_center_download.dart';

class WorkforceManagementScreen extends StatefulWidget {
  const WorkforceManagementScreen({super.key});

  @override
  State<WorkforceManagementScreen> createState() =>
      _WorkforceManagementScreenState();
}

class _WorkforceManagementScreenState extends State<WorkforceManagementScreen>
    with SingleTickerProviderStateMixin {
  static const Color _forestDark = Color(0xFF0B3D24);
  static const Color _forestMid = Color(0xFF14532D);
  static const Color _surface = Color(0xFFF4F7F5);
  static const Color _ink = Color(0xFF0F172A);
  static const Color _muted = Color(0xFF64748B);

  late final TabController _tabs;
  bool _loading = true;
  String? _error;

  String _preset = 'this_month';
  DateTimeRange? _customRange;
  String _roleFilter = 'ALL';
  String _search = '';
  final String _periodMonth =
      '${DateTime.now().year}-${DateTime.now().month.toString().padLeft(2, '0')}';
  String? _exportedCsvRaw;
  String? _exportedCsvPreview;
  int _exportedCsvRowCount = 0;
  String? _reportError;
  bool _exportingCsv = false;

  List<String> _zones = <String>[];
  List<Map<String, dynamic>> _statesDir = <Map<String, dynamic>>[];

  Map<String, dynamic> _overview = <String, dynamic>{};
  List<Map<String, dynamic>> _staff = <Map<String, dynamic>>[];
  List<Map<String, dynamic>> _territories = <Map<String, dynamic>>[];
  Map<String, dynamic> _performance = <String, dynamic>{};
  Map<String, dynamic> _leaderboard = <String, dynamic>{};
  List<Map<String, dynamic>> _salaryConfigs = <Map<String, dynamic>>[];
  List<Map<String, dynamic>> _payrolls = <Map<String, dynamic>>[];
  List<Map<String, dynamic>> _auditLogs = <Map<String, dynamic>>[];

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 8, vsync: this);
    _loadAll();
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  Future<String> _token() async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    for (final String k in const <String>[
      'auth_token',
      'token',
      'access_token',
      'accessToken',
      'jwt_token',
      'jwt',
      'admin_token',
    ]) {
      final String? v = prefs.getString(k);
      if (v != null && v.trim().isNotEmpty) return v.trim();
    }
    throw Exception('Sign in again to access Workforce Management.');
  }

  String get _base => AdminApiConfiguration.baseUrl.replaceAll(RegExp(r'/+$'), '');

  Future<dynamic> _req(
    String method,
    String path, {
    Map<String, String>? query,
    Map<String, dynamic>? body,
  }) async {
    final String tok = await _token();
    final Uri uri = Uri.parse('$_base/admin/workforce$path')
        .replace(queryParameters: query);
    final Map<String, String> headers = <String, String>{
      'Accept': 'application/json',
      'Content-Type': 'application/json',
      'Authorization': 'Bearer $tok',
    };
    http.Response res;
    if (method == 'POST') {
      res = await http.post(uri, headers: headers, body: jsonEncode(body ?? <String, dynamic>{})).timeout(const Duration(seconds: 30));
    } else if (method == 'PUT') {
      res = await http.put(uri, headers: headers, body: jsonEncode(body ?? <String, dynamic>{})).timeout(const Duration(seconds: 30));
    } else if (method == 'PATCH') {
      res = await http.patch(uri, headers: headers, body: jsonEncode(body ?? <String, dynamic>{})).timeout(const Duration(seconds: 30));
    } else if (method == 'DELETE') {
      res = await http.delete(uri, headers: headers, body: jsonEncode(body ?? <String, dynamic>{})).timeout(const Duration(seconds: 30));
    } else {
      res = await http.get(uri, headers: headers).timeout(const Duration(seconds: 30));
    }
    final Map<String, dynamic> decoded = res.body.isNotEmpty
        ? Map<String, dynamic>.from(jsonDecode(res.body) as Map)
        : <String, dynamic>{};
    if (res.statusCode < 200 || res.statusCode >= 300 || decoded['success'] != true) {
      throw Exception(decoded['message']?.toString() ?? 'Request failed (${res.statusCode}).');
    }
    return decoded['data'];
  }

  List<Map<String, dynamic>> _asMaps(dynamic raw) {
    if (raw is! List) return <Map<String, dynamic>>[];
    return raw.whereType<Map>().map((m) => Map<String, dynamic>.from(m)).toList();
  }

  String _fmtDateParam(DateTime dt) =>
      '${dt.year.toString().padLeft(4, '0')}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}';

  Map<String, String> _rangeQuery() => <String, String>{
        'preset': _preset,
        if (_roleFilter != 'ALL') 'role': _roleFilter,
        if (_preset == 'custom' && _customRange != null) ...<String, String>{
          'startDate': _fmtDateParam(_customRange!.start),
          'endDate': _fmtDateParam(_customRange!.end),
        },
      };

  Future<void> _loadAll() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final Map<String, String> rangeQ = _rangeQuery();
      final List<dynamic> results = await Future.wait<dynamic>(<Future<dynamic>>[
        _req('GET', '/territories/directory'),
        _req('GET', '/overview', query: rangeQ),
        _req('GET', '/staff', query: <String, String>{
          if (_roleFilter != 'ALL') 'role': _roleFilter,
          if (_search.trim().isNotEmpty) 'search': _search.trim(),
        }),
        _req('GET', '/territories'),
        _req('GET', '/performance', query: rangeQ),
        _req('GET', '/leaderboard', query: rangeQ),
        _req('GET', '/salary-configs').catchError((_) => <dynamic>[]),
        _req('GET', '/payroll', query: <String, String>{'periodMonth': _periodMonth}),
        _req('GET', '/audit-logs'),
      ]);
      if (!mounted) return;
      final Map<String, dynamic> dir = Map<String, dynamic>.from(results[0] as Map);
      setState(() {
        _zones = (dir['zones'] as List? ?? <dynamic>[]).map((e) => e.toString()).toList();
        _statesDir = _asMaps(dir['states']);
        _overview = Map<String, dynamic>.from(results[1] as Map);
        _staff = _asMaps(results[2]);
        _territories = _asMaps(results[3]);
        _performance = Map<String, dynamic>.from(results[4] as Map);
        _leaderboard = Map<String, dynamic>.from(results[5] as Map);
        _salaryConfigs = _asMaps(results[6]);
        _payrolls = _asMaps(results[7]);
        _auditLogs = _asMaps(results[8]);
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

  void _snack(String msg, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        backgroundColor: isError ? Colors.red.shade700 : _forestMid,
      ),
    );
  }

  String _naira(dynamic raw) {
    final num v = raw is num ? raw : (num.tryParse(raw?.toString() ?? '') ?? 0);
    return '₦${v.toStringAsFixed(0)}';
  }

  Future<void> _showCreateStaffDialog() async {
    final TextEditingController nameCtrl = TextEditingController();
    final TextEditingController phoneCtrl = TextEditingController();
    final TextEditingController emailCtrl = TextEditingController();
    final TextEditingController passCtrl = TextEditingController();
    String role = 'AGENT';
    String? selectedState;
    String? selectedLga;
    String? selectedZone;

    await showDialog<void>(
      context: context,
      builder: (BuildContext ctx) => StatefulBuilder(
        builder: (BuildContext ctx, StateSetter setDlg) {
          final List<String> lgas = selectedState == null
              ? <String>[]
              : (_statesDir.firstWhere(
                    (s) => s['state'] == selectedState,
                    orElse: () => <String, dynamic>{'lgas': <String>[]},
                  )['lgas'] as List? ??
                  <dynamic>[])
                  .map((e) => e.toString())
                  .toList();
          return AlertDialog(
            title: const Text('Appoint Workforce Staff'),
            content: SizedBox(
              width: 420,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    DropdownButtonFormField<String>(
                      value: role,
                      decoration: const InputDecoration(labelText: 'Role'),
                      items: const [
                        DropdownMenuItem(value: 'ZONAL_MANAGER', child: Text('Zonal Manager')),
                        DropdownMenuItem(value: 'STATE_MANAGER', child: Text('State Manager')),
                        DropdownMenuItem(value: 'AGENT', child: Text('Aggregator')),
                      ],
                      onChanged: (v) => setDlg(() => role = v ?? 'AGENT'),
                    ),
                    TextField(controller: nameCtrl, decoration: const InputDecoration(labelText: 'Full Name')),
                    TextField(controller: phoneCtrl, decoration: const InputDecoration(labelText: 'Phone Number')),
                    TextField(controller: emailCtrl, decoration: const InputDecoration(labelText: 'Email (Optional)')),
                    TextField(controller: passCtrl, decoration: const InputDecoration(labelText: 'Initial Password (min 6 chars)'), obscureText: true),
                    const SizedBox(height: 8),
                    DropdownButtonFormField<String>(
                      value: selectedZone,
                      decoration: const InputDecoration(labelText: 'Assigned Zone'),
                      items: _zones.map((z) => DropdownMenuItem(value: z, child: Text(z))).toList(),
                      onChanged: (v) => setDlg(() => selectedZone = v),
                    ),
                    DropdownButtonFormField<String>(
                      value: selectedState,
                      decoration: const InputDecoration(labelText: 'Assigned State (36 States + FCT)'),
                      items: _statesDir
                          .map((s) => DropdownMenuItem<String>(
                                value: s['state'].toString(),
                                child: Text('${s['state']} (${s['zone']})'),
                              ))
                          .toList(),
                      onChanged: (v) => setDlg(() {
                        selectedState = v;
                        selectedLga = null;
                        final Map<String, dynamic>? match = _statesDir.cast<Map<String, dynamic>?>().firstWhere(
                              (s) => s?['state'] == v,
                              orElse: () => null,
                            );
                        if (match != null) selectedZone = match['zone']?.toString();
                      }),
                    ),
                    if (lgas.isNotEmpty)
                      DropdownButtonFormField<String>(
                        value: selectedLga,
                        decoration: const InputDecoration(labelText: 'Assigned LGA'),
                        items: lgas.map((l) => DropdownMenuItem(value: l, child: Text(l))).toList(),
                        onChanged: (v) => setDlg(() => selectedLga = v),
                      ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
              FilledButton(
                onPressed: () async {
                  try {
                    await _req('POST', '/staff', body: <String, dynamic>{
                      'role': role,
                      'fullName': nameCtrl.text.trim(),
                      'phone': phoneCtrl.text.trim(),
                      'email': emailCtrl.text.trim(),
                      'password': passCtrl.text.trim(),
                      'zone': selectedZone,
                      'state': selectedState,
                      'lga': selectedLga,
                    });
                    if (ctx.mounted) Navigator.pop(ctx);
                    _snack('Staff appointed successfully.');
                    _loadAll();
                  } catch (e) {
                    _snack(e.toString().replaceFirst('Exception: ', ''), isError: true);
                  }
                },
                child: const Text('Create Staff'),
              ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _showAssignTerritoryDialog(Map<String, dynamic>? preselectedStaff) async {
    String? staffId = preselectedStaff?['_id']?.toString() ?? (_staff.isNotEmpty ? _staff.first['_id'].toString() : null);
    String? selectedZone;
    String? selectedState;
    String? selectedLga;
    bool exclusive = true;
    final TextEditingController reasonCtrl = TextEditingController(text: 'Territory assignment');

    await showDialog<void>(
      context: context,
      builder: (BuildContext ctx) => StatefulBuilder(
        builder: (BuildContext ctx, StateSetter setDlg) {
          final List<String> lgas = selectedState == null
              ? <String>[]
              : (_statesDir.firstWhere(
                    (s) => s['state'] == selectedState,
                    orElse: () => <String, dynamic>{'lgas': <String>[]},
                  )['lgas'] as List? ??
                  <dynamic>[])
                  .map((e) => e.toString())
                  .toList();
          return AlertDialog(
            title: const Text('Assign / Transfer Territory'),
            content: SizedBox(
              width: 420,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    DropdownButtonFormField<String>(
                      value: staffId,
                      decoration: const InputDecoration(labelText: 'Staff Member'),
                      items: _staff
                          .map((s) => DropdownMenuItem<String>(
                                value: s['_id'].toString(),
                                child: Text('${s['fullName']} (${s['displayRole']})'),
                              ))
                          .toList(),
                      onChanged: (v) => setDlg(() => staffId = v),
                    ),
                    DropdownButtonFormField<String>(
                      value: selectedZone,
                      decoration: const InputDecoration(labelText: 'Zone'),
                      items: _zones.map((z) => DropdownMenuItem(value: z, child: Text(z))).toList(),
                      onChanged: (v) => setDlg(() => selectedZone = v),
                    ),
                    DropdownButtonFormField<String>(
                      value: selectedState,
                      decoration: const InputDecoration(labelText: 'State'),
                      items: _statesDir
                          .map((s) => DropdownMenuItem<String>(
                                value: s['state'].toString(),
                                child: Text(s['state'].toString()),
                              ))
                          .toList(),
                      onChanged: (v) => setDlg(() {
                        selectedState = v;
                        selectedLga = null;
                        final Map<String, dynamic>? match = _statesDir.cast<Map<String, dynamic>?>().firstWhere(
                              (s) => s?['state'] == v,
                              orElse: () => null,
                            );
                        if (match != null) selectedZone = match['zone']?.toString();
                      }),
                    ),
                    if (lgas.isNotEmpty)
                      DropdownButtonFormField<String>(
                        value: selectedLga,
                        decoration: const InputDecoration(labelText: 'LGA (Optional)'),
                        items: lgas.map((l) => DropdownMenuItem(value: l, child: Text(l))).toList(),
                        onChanged: (v) => setDlg(() => selectedLga = v),
                      ),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Exclusive Ownership'),
                      subtitle: const Text('Prevent conflicting active assignment for this role'),
                      value: exclusive,
                      onChanged: (v) => setDlg(() => exclusive = v),
                    ),
                    TextField(controller: reasonCtrl, decoration: const InputDecoration(labelText: 'Reason / Audit Note')),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
              FilledButton(
                onPressed: () async {
                  if (staffId == null) return;
                  try {
                    await _req('POST', '/territories/assign', body: <String, dynamic>{
                      'staffId': staffId,
                      'zone': selectedZone,
                      'state': selectedState,
                      'lga': selectedLga,
                      'exclusive': exclusive,
                      'reason': reasonCtrl.text.trim(),
                    });
                    if (ctx.mounted) Navigator.pop(ctx);
                    _snack('Territory updated (historical records preserved).');
                    _loadAll();
                  } catch (e) {
                    _snack(e.toString().replaceFirst('Exception: ', ''), isError: true);
                  }
                },
                child: const Text('Save Assignment'),
              ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _showStaffProfileModal(String staffId) async {
    try {
      final Map<String, dynamic> data =
          Map<String, dynamic>.from(await _req('GET', '/staff/$staffId/profile', query: <String, String>{'preset': _preset}) as Map);
      if (!mounted) return;
      final Map<String, dynamic> p = Map<String, dynamic>.from(data['profile'] as Map);
      final Map<String, dynamic> daily = Map<String, dynamic>.from(data['dailyPerformance'] as Map? ?? <String, dynamic>{});
      final Map<String, dynamic> weekly = Map<String, dynamic>.from(data['weeklyPerformance'] as Map? ?? <String, dynamic>{});
      final Map<String, dynamic> monthly = Map<String, dynamic>.from(data['monthlyPerformance'] as Map? ?? <String, dynamic>{});
      final List<Map<String, dynamic>> histTerr = _asMaps(data['territoryHistory']);
      final List<Map<String, dynamic>> payHist = _asMaps(data['payrollHistory']);
      final List<Map<String, dynamic>> team = _asMaps(data['teamMembers']);

      await showDialog<void>(
        context: context,
        builder: (BuildContext ctx) => AlertDialog(
          title: Text('${p['fullName']} (${p['staffId']})'),
          content: SizedBox(
            width: 560,
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('${p['displayRole']} • ${p['accountStatus']} • ${p['phone']} • ${p['email']}'),
                  const SizedBox(height: 6),
                  Text('Current Territory: ${p['currentTerritory']?['lga'] ?? '-'}, ${p['currentTerritory']?['state'] ?? '-'} (${p['currentTerritory']?['zone'] ?? '-'})'),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      _miniChip('KPI Score', '${data['performanceScore'] ?? 0}%'),
                      _miniChip('Today Regs', '${daily['customerRegistrations'] ?? 0}'),
                      _miniChip('Week Tx', '${weekly['successfulTransactions'] ?? 0}'),
                      _miniChip('Month Tx', '${monthly['successfulTransactions'] ?? 0}'),
                      _miniChip('Month Volume', _naira(monthly['transactionVolume'])),
                      _miniChip('Team Size', '${team.length}'),
                    ],
                  ),
                  const Divider(height: 20),
                  const Text('Territory History', style: TextStyle(fontWeight: FontWeight.w700)),
                  if (histTerr.isEmpty)
                    const Text('No territory history logged yet.', style: TextStyle(color: _muted))
                  else
                    ...histTerr.take(6).map((t) => Text('• ${t['status']} — ${t['lga'] ?? t['state'] ?? t['zone']} (${t['effectiveDate'] ?? ''})')),
                  const Divider(height: 20),
                  const Text('Payroll & Payment History', style: TextStyle(fontWeight: FontWeight.w700)),
                  if (payHist.isEmpty)
                    const Text('No payroll records yet.', style: TextStyle(color: _muted))
                  else
                    ...payHist.take(6).map((pr) => Text('• ${pr['periodMonth']}: ${_naira(pr['finalPayable'])} (${pr['status']}) ${pr['paymentReference'] ?? ''}')),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Close')),
          ],
        ),
      );
    } catch (e) {
      _snack(e.toString().replaceFirst('Exception: ', ''), isError: true);
    }
  }

  Future<void> _showSalaryConfigDialog() async {
    String role = 'AGENT';
    final TextEditingController baseCtrl = TextEditingController(text: '50000');
    final TextEditingController bonusCtrl = TextEditingController(text: '30000');
    final TextEditingController maxBonusCtrl = TextEditingController(text: '30000');
    final TextEditingController commCtrl = TextEditingController(text: '0');
    final TextEditingController acqCtrl = TextEditingController(text: '50');
    final TextEditingController activeCtrl = TextEditingController(text: '30');
    final TextEditingController txCtrl = TextEditingController(text: '200');
    final TextEditingController volCtrl = TextEditingController(text: '500000');

    await showDialog<void>(
      context: context,
      builder: (BuildContext ctx) => StatefulBuilder(
        builder: (BuildContext ctx, StateSetter setDlg) => AlertDialog(
          title: const Text('Configure Role Salary & KPI Targets'),
          content: SizedBox(
            width: 420,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  DropdownButtonFormField<String>(
                    value: role,
                    decoration: const InputDecoration(labelText: 'Staff Role'),
                    items: const [
                      DropdownMenuItem(value: 'ZONAL_MANAGER', child: Text('Zonal Manager')),
                      DropdownMenuItem(value: 'STATE_MANAGER', child: Text('State Manager')),
                      DropdownMenuItem(value: 'AGENT', child: Text('Aggregator')),
                    ],
                    onChanged: (v) => setDlg(() => role = v ?? 'AGENT'),
                  ),
                  TextField(controller: baseCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Monthly Base Salary (NGN)')),
                  TextField(controller: bonusCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Performance Bonus Pool (NGN)')),
                  TextField(controller: maxBonusCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Max Payable Bonus (NGN)')),
                  TextField(controller: commCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Commission Rate (%)')),
                  TextField(controller: acqCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Target: Customer Acquisition')),
                  TextField(controller: activeCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Target: Active Customers')),
                  TextField(controller: txCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Target: Successful Transactions')),
                  TextField(controller: volCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Target: Transaction Volume (NGN)')),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            FilledButton(
              onPressed: () async {
                try {
                  await _req('PUT', '/salary-configs', body: <String, dynamic>{
                    'role': role,
                    'monthlyBaseSalary': num.tryParse(baseCtrl.text) ?? 0,
                    'performanceBonusPool': num.tryParse(bonusCtrl.text) ?? 0,
                    'maxPayableBonus': num.tryParse(maxBonusCtrl.text) ?? 0,
                    'commissionRatePct': num.tryParse(commCtrl.text) ?? 0,
                    'targets': <String, dynamic>{
                      'customerAcquisition': num.tryParse(acqCtrl.text) ?? 50,
                      'activeCustomers': num.tryParse(activeCtrl.text) ?? 30,
                      'transactionCount': num.tryParse(txCtrl.text) ?? 200,
                      'transactionVolume': num.tryParse(volCtrl.text) ?? 500000,
                    },
                  });
                  if (ctx.mounted) Navigator.pop(ctx);
                  _snack('Salary & KPI configuration saved.');
                  _loadAll();
                } catch (e) {
                  _snack(e.toString().replaceFirst('Exception: ', ''), isError: true);
                }
              },
              child: const Text('Save Config'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _surface,
      appBar: AppBar(
        backgroundColor: _forestDark,
        foregroundColor: Colors.white,
        title: const Text('Workforce Management'),
        actions: [
          IconButton(icon: const Icon(Icons.refresh_rounded), onPressed: _loadAll),
        ],
        bottom: TabBar(
          controller: _tabs,
          isScrollable: true,
          indicatorColor: Colors.white,
          labelColor: Colors.white,
          unselectedLabelColor: Colors.white70,
          tabs: const [
            Tab(text: '1. Overview'),
            Tab(text: '2. Staff Management'),
            Tab(text: '3. Territory Management'),
            Tab(text: '4. Daily Performance'),
            Tab(text: '5. Leaderboard'),
            Tab(text: '6. Salary & Payroll'),
            Tab(text: '7. Reports'),
            Tab(text: '8. Audit Logs'),
          ],
        ),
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
                      FilledButton(onPressed: _loadAll, child: const Text('Retry')),
                    ],
                  ),
                )
              : TabBarView(
                  controller: _tabs,
                  children: [
                    _buildOverviewTab(),
                    _buildStaffTab(),
                    _buildTerritoryTab(),
                    _buildPerformanceTab(),
                    _buildLeaderboardTab(),
                    _buildPayrollTab(),
                    _buildReportsTab(),
                    _buildAuditTab(),
                  ],
                ),
    );
  }

  Widget _dateFilterBar() => Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final p in const <List<String>>[
            ['today', 'Today'],
            ['yesterday', 'Yesterday'],
            ['this_week', 'This Week'],
            ['this_month', 'This Month'],
            ['last_month', 'Last Month'],
          ])
            ChoiceChip(
              label: Text(p[1]),
              selected: _preset == p[0],
              onSelected: (_) {
                setState(() => _preset = p[0]);
                _loadAll();
              },
            ),
          DropdownButton<String>(
            value: _roleFilter,
            items: const [
              DropdownMenuItem(value: 'ALL', child: Text('All Roles')),
              DropdownMenuItem(value: 'ZONAL_MANAGER', child: Text('Zonal Managers')),
              DropdownMenuItem(value: 'STATE_MANAGER', child: Text('State Managers')),
              DropdownMenuItem(value: 'AGENT', child: Text('Aggregators')),
            ],
            onChanged: (v) {
              if (v != null) {
                setState(() => _roleFilter = v);
                _loadAll();
              }
            },
          ),
          OutlinedButton.icon(
            icon: const Icon(Icons.date_range_rounded, size: 16),
            label: Text(
              _preset == 'custom' && _customRange != null
                  ? '${_fmtDateParam(_customRange!.start)} → ${_fmtDateParam(_customRange!.end)}'
                  : 'Custom Range',
            ),
            onPressed: () async {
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
                _loadAll();
              }
            },
          ),
        ],
      );

  Widget _buildOverviewTab() {
    final Map<String, dynamic> c = Map<String, dynamic>.from(_overview['counts'] as Map? ?? <String, dynamic>{});
    final Map<String, dynamic> t = Map<String, dynamic>.from(_overview['totals'] as Map? ?? <String, dynamic>{});
    final Map<String, dynamic> pay = Map<String, dynamic>.from(_overview['payrollSummary'] as Map? ?? <String, dynamic>{});
    final List<Map<String, dynamic>> top = _asMaps(_overview['topPerformers']);
    final List<Map<String, dynamic>> byState = _asMaps(_overview['staffByState']);
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        _dateFilterBar(),
        const SizedBox(height: 14),
        Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            _kpi('Zonal Managers', '${c['totalZonalManagers'] ?? 0}'),
            _kpi('State Managers', '${c['totalStateManagers'] ?? 0}'),
            _kpi('Aggregators', '${c['totalAggregators'] ?? 0}'),
            _kpi('Active Staff', '${c['activeStaff'] ?? 0}'),
            _kpi('Inactive Staff', '${c['inactiveStaff'] ?? 0}'),
            _kpi('Customer Acquisition', '${t['customerRegistrations'] ?? 0}'),
            _kpi('Successful Tx', '${t['successfulTransactions'] ?? 0}'),
            _kpi('Tx Volume', _naira(t['transactionVolume'])),
            _kpi('Avg KPI Score', '${t['averagePerformanceScore'] ?? 0}%'),
            _kpi('Paid Payroll', _naira(pay['monthlyPayrollExpenditure'])),
            _kpi('Outstanding Payroll', _naira(pay['outstandingPayroll'])),
          ],
        ),
        const SizedBox(height: 16),
        _card(
          'Top Performers',
          Column(
            children: top
                .map((r) => ListTile(
                      dense: true,
                      title: Text('${r['fullName']} (${r['displayRole']})'),
                      subtitle: Text('${r['state'] ?? r['zone'] ?? 'Unassigned'} • Tx: ${r['metrics']?['successfulTransactions'] ?? 0}'),
                      trailing: Text('${r['performanceScore']}%', style: const TextStyle(fontWeight: FontWeight.w800, color: _forestMid)),
                      onTap: () => _showStaffProfileModal(r['_id'].toString()),
                    ))
                .toList(),
          ),
        ),
        const SizedBox(height: 12),
        _card(
          'Staff Distribution by State',
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: byState.map((s) => _miniChip(s['state'].toString(), '${s['count']}')).toList(),
          ),
        ),
      ],
    );
  }

  Widget _buildStaffTab() => ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Wrap(
            spacing: 10,
            runSpacing: 10,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: _forestDark),
                icon: const Icon(Icons.person_add_alt_1_rounded),
                label: const Text('Appoint Staff'),
                onPressed: _showCreateStaffDialog,
              ),
              SizedBox(
                width: 240,
                child: TextField(
                  decoration: const InputDecoration(
                    hintText: 'Search name, phone, Staff ID...',
                    isDense: true,
                    border: OutlineInputBorder(),
                  ),
                  onSubmitted: (v) {
                    _search = v;
                    _loadAll();
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          ..._staff.map(
            (s) => Card(
              child: ListTile(
                title: Text('${s['fullName']} • ${s['staffId']}', style: const TextStyle(fontWeight: FontWeight.w700)),
                subtitle: Text(
                  '${s['displayRole']} • ${s['accountStatus']} • ${s['lga'] ?? s['state'] ?? s['zone'] ?? 'Unassigned'}\n${s['phone']} ${s['email'] ?? ''}',
                ),
                isThreeLine: true,
                onTap: () => _showStaffProfileModal(s['_id'].toString()),
                trailing: PopupMenuButton<String>(
                  onSelected: (act) async {
                    try {
                      if (act == 'PROFILE') {
                        await _showStaffProfileModal(s['_id'].toString());
                      } else if (act == 'EDIT') {
                        await _showEditStaffDialog(s);
                      } else if (act == 'RESET_PW') {
                        await _showResetPasswordDialog(s);
                      } else if (act == 'TERRITORY') {
                        await _showAssignTerritoryDialog(s);
                      } else if (act == 'ACTIVE' || act == 'SUSPENDED' || act == 'INACTIVE') {
                        await _req('PATCH', '/staff/${s['_id']}/status', body: <String, dynamic>{
                          'status': act,
                          'reason': 'Updated from Workforce Management',
                        });
                        _snack('Staff status updated to $act.');
                        _loadAll();
                      }
                    } catch (e) {
                      _snack(e.toString().replaceFirst('Exception: ', ''), isError: true);
                    }
                  },
                  itemBuilder: (_) => const [
                    PopupMenuItem(value: 'PROFILE', child: Text('View Full Performance Profile')),
                    PopupMenuItem(value: 'EDIT', child: Text('Edit Staff Profile')),
                    PopupMenuItem(value: 'TERRITORY', child: Text('Reassign Territory')),
                    PopupMenuItem(value: 'RESET_PW', child: Text('Reset Staff Password')),
                    PopupMenuItem(value: 'ACTIVE', child: Text('Activate / Reinstate')),
                    PopupMenuItem(value: 'SUSPENDED', child: Text('Suspend Staff')),
                    PopupMenuItem(value: 'INACTIVE', child: Text('Deactivate Staff')),
                  ],
                ),
              ),
            ),
          ),
        ],
      );

  Widget _buildTerritoryTab() => ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Align(
            alignment: Alignment.centerLeft,
            child: FilledButton.icon(
              style: FilledButton.styleFrom(backgroundColor: _forestDark),
              icon: const Icon(Icons.map_rounded),
              label: const Text('Assign / Transfer Territory'),
              onPressed: () => _showAssignTerritoryDialog(null),
            ),
          ),
          const SizedBox(height: 12),
          if (_territories.isEmpty)
            const Text('No territory assignments recorded yet. Click "Assign / Transfer Territory" above.', style: TextStyle(color: _muted))
          else
            ..._territories.map(
              (t) => Card(
                child: ListTile(
                  title: Text('${t['staffId']?['fullName'] ?? 'Staff'} — ${t['lga'] ?? t['state'] ?? t['zone']}'),
                  subtitle: Text('${t['staffRole']} • ${t['status']} • Effective: ${t['effectiveDate'] ?? ''}\nReason: ${t['reason'] ?? '-'}'),
                  isThreeLine: true,
                  trailing: t['status'] == 'ACTIVE'
                      ? TextButton(
                          onPressed: () async {
                            try {
                              await _req('DELETE', '/territories/${t['_id']}', body: <String, dynamic>{'reason': 'Removed by Head Office'});
                              _snack('Territory assignment ended (history preserved).');
                              _loadAll();
                            } catch (e) {
                              _snack(e.toString().replaceFirst('Exception: ', ''), isError: true);
                            }
                          },
                          child: const Text('Remove'),
                        )
                      : null,
                ),
              ),
            ),
        ],
      );

  Widget _buildPerformanceTab() {
    final List<Map<String, dynamic>> rows = _asMaps(_performance['staffPerformance']);
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        _dateFilterBar(),
        const SizedBox(height: 12),
        ...rows.map((r) {
          final Map<String, dynamic> m = Map<String, dynamic>.from(r['metrics'] as Map? ?? <String, dynamic>{});
          return Card(
            child: ListTile(
              title: Text('${r['fullName']} (${r['displayRole']})', style: const TextStyle(fontWeight: FontWeight.w700)),
              subtitle: Text(
                'Regs: ${m['customerRegistrations']} • Active: ${m['activeCustomers']} • Tx: ${m['successfulTransactions']} (Failed/Rev: ${m['failedOrReversedTransactions']})\nVol: ${_naira(m['transactionVolume'])} • Rev: ${_naira(m['revenueGenerated'])} • Retention: ${m['customerRetentionPct']}%',
              ),
              isThreeLine: true,
              trailing: Text('${r['performanceScore']}%', style: const TextStyle(fontWeight: FontWeight.w800, color: _forestDark)),
              onTap: () => _showStaffProfileModal(r['_id'].toString()),
            ),
          );
        }),
      ],
    );
  }

  Widget _buildLeaderboardTab() {
    Widget board(String title, String key) {
      final List<Map<String, dynamic>> items = _asMaps(_leaderboard[key]);
      return _card(
        title,
        items.isEmpty
            ? const Text('No data in selected range.', style: TextStyle(color: _muted))
            : Column(
                children: items
                    .take(5)
                    .map((r) => ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          title: Text('${r['fullName']} (${r['state'] ?? r['zone'] ?? '-'})'),
                          trailing: Text('${r['performanceScore']}% • ${_naira(r['metrics']?['transactionVolume'])}'),
                          onTap: () => _showStaffProfileModal(r['_id'].toString()),
                        ))
                    .toList(),
              ),
      );
    }

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        _dateFilterBar(),
        const SizedBox(height: 12),
        board('Top State Managers', 'topStateManagers'),
        const SizedBox(height: 10),
        board('Top Zonal Managers', 'topZonalManagers'),
        const SizedBox(height: 10),
        board('Top Aggregators', 'topAggregators'),
        const SizedBox(height: 10),
        board('Best Customer Acquisition', 'bestCustomerAcquisition'),
        const SizedBox(height: 10),
        board('Highest Successful Transaction Volume', 'highestTransactionVolume'),
      ],
    );
  }

  Widget _buildPayrollTab() => ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: _forestDark),
                icon: const Icon(Icons.tune_rounded),
                label: const Text('Configure Role Salary & KPIs'),
                onPressed: _showSalaryConfigDialog,
              ),
              OutlinedButton.icon(
                icon: const Icon(Icons.visibility_rounded),
                label: Text('Preview Payroll ($_periodMonth)'),
                onPressed: _showPayrollPreviewDialog,
              ),
              OutlinedButton.icon(
                icon: const Icon(Icons.calculate_rounded),
                label: Text('Generate Payroll ($_periodMonth)'),
                onPressed: () async {
                  try {
                    await _req('POST', '/payroll/generate', body: <String, dynamic>{'periodMonth': _periodMonth});
                    _snack('Payroll generated for $_periodMonth and submitted for approval.');
                    _loadAll();
                  } catch (e) {
                    _snack(e.toString().replaceFirst('Exception: ', ''), isError: true);
                  }
                },
              ),
            ],
          ),
          const SizedBox(height: 14),
          _card(
            'Active Salary Configurations (${_salaryConfigs.length})',
            _salaryConfigs.isEmpty
                ? const Text('No salary rules configured yet.', style: TextStyle(color: _muted))
                : Column(
                    children: _salaryConfigs
                        .map((c) => ListTile(
                              dense: true,
                              contentPadding: EdgeInsets.zero,
                              title: Text('${c['role']} (${c['scope']})'),
                              subtitle: Text('Base: ${_naira(c['monthlyBaseSalary'])} • Bonus Pool: ${_naira(c['performanceBonusPool'])} • Comm: ${c['commissionRatePct']}%'),
                            ))
                        .toList(),
                  ),
          ),
          const SizedBox(height: 14),
          ..._payrolls.map(
            (pr) => Card(
              child: ListTile(
                title: Text('${pr['staffName']} (${pr['periodMonth']}) — ${_naira(pr['finalPayable'])}',
                    style: const TextStyle(fontWeight: FontWeight.w700)),
                subtitle: Text(
                  '${pr['status']} • Base ${_naira(pr['baseSalary'])} + Bonus ${_naira(pr['approvedBonus'])} + Comm ${_naira(pr['approvedCommission'])} • Score: ${pr['metricsSnapshot']?['performanceScore'] ?? 0}%'
                  '${(pr['paymentReference']?.toString().isNotEmpty ?? false) ? '\nRef: ${pr['paymentReference']}' : ''}',
                ),
                isThreeLine: true,
                trailing: Wrap(
                  spacing: 4,
                  children: [
                    if (pr['status'] == 'PENDING_APPROVAL') ...[
                      TextButton(
                        onPressed: () => _showPayrollAdjustDialog(pr),
                        child: const Text('Adjust'),
                      ),
                      TextButton(
                        onPressed: () async {
                          await _req('POST', '/payroll/${pr['_id']}/approve', body: <String, dynamic>{'reason': 'Approved by Head Office'});
                          _snack('Payroll approved.');
                          _loadAll();
                        },
                        child: const Text('Approve'),
                      ),
                      TextButton(
                        onPressed: () => _showPayrollRejectDialog(pr),
                        child: const Text('Reject'),
                      ),
                    ],
                    if (pr['status'] == 'APPROVED')
                      TextButton(
                        onPressed: () async {
                          final String ref = 'PAY-${DateTime.now().millisecondsSinceEpoch}';
                          await _req('POST', '/payroll/${pr['_id']}/mark-paid', body: <String, dynamic>{'paymentReference': ref});
                          _snack('Marked paid ($ref).');
                          _loadAll();
                        },
                        child: const Text('Mark Paid'),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ],
      );

  Widget _buildReportsTab() {
    final Map<String, dynamic> totals = Map<String, dynamic>.from(
      _performance['totals'] as Map? ?? <String, dynamic>{},
    );
    final List<Map<String, dynamic>> rows =
        _asMaps(_performance['staffPerformance']);

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        _dateFilterBar(),
        const SizedBox(height: 14),
        Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            _kpi('Total Staff Records', '${rows.length}'),
            _kpi('Customer Registrations', '${totals['customerRegistrations'] ?? 0}'),
            _kpi('Verified Customers', '${totals['verifiedCustomers'] ?? 0}'),
            _kpi('Active Customers', '${totals['activeCustomers'] ?? 0}'),
            _kpi('Inactive Customers', '${totals['inactiveCustomers'] ?? 0}'),
            _kpi('Successful Transactions', '${totals['successfulTransactions'] ?? 0}'),
            _kpi('Failed & Reversed Tx', '${totals['failedOrReversedTransactions'] ?? 0}'),
            _kpi('Transaction Volume', _naira(totals['transactionVolume'])),
          ],
        ),
        const SizedBox(height: 16),
        _card(
          'Export Workforce Performance Report (CSV)',
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Generate a real production CSV file from live ServicePay records or copy the full CSV content to your clipboard.',
                style: TextStyle(color: _muted),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  FilledButton.icon(
                    style: FilledButton.styleFrom(backgroundColor: _forestDark),
                    icon: _exportingCsv
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(Icons.download_rounded),
                    label: const Text('Generate CSV Report'),
                    onPressed: _exportingCsv
                        ? null
                        : () => _exportCsvReport(downloadFile: true),
                  ),
                  OutlinedButton.icon(
                    icon: const Icon(Icons.copy_rounded),
                    label: const Text('Copy CSV Report'),
                    onPressed: _exportingCsv ? null : _copyCsvReport,
                  ),
                ],
              ),
              if (_reportError != null) ...[
                const SizedBox(height: 12),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFEF2F2),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: const Color(0xFFFECACA)),
                  ),
                  child: Text(
                    _reportError!,
                    style: const TextStyle(color: Color(0xFFB91C1C), fontSize: 12),
                  ),
                ),
              ],
              if (_exportedCsvPreview != null) ...[
                const SizedBox(height: 12),
                Text(
                  'Generated CSV Preview ($_exportedCsvRowCount staff rows)',
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 12,
                    color: _forestMid,
                  ),
                ),
                const SizedBox(height: 6),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: _surface,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: const Color(0xFFCBD5E1)),
                  ),
                  child: SelectableText(
                    _exportedCsvPreview!,
                    style: const TextStyle(fontFamily: 'monospace', fontSize: 11),
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 16),
        _card(
          'Live Report Preview (${rows.length} Staff Records)',
          rows.isEmpty
              ? const Padding(
                  padding: EdgeInsets.symmetric(vertical: 16),
                  child: Text(
                    'No workforce records match the selected date range and role filter.',
                    style: TextStyle(color: _muted),
                  ),
                )
              : SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: DataTable(
                    headingRowColor: WidgetStateProperty.all(const Color(0xFFECFDF5)),
                    columnSpacing: 16,
                    columns: const [
                      DataColumn(label: Text('Staff ID', style: TextStyle(fontWeight: FontWeight.w700))),
                      DataColumn(label: Text('Full Name', style: TextStyle(fontWeight: FontWeight.w700))),
                      DataColumn(label: Text('Role', style: TextStyle(fontWeight: FontWeight.w700))),
                      DataColumn(label: Text('Zone', style: TextStyle(fontWeight: FontWeight.w700))),
                      DataColumn(label: Text('State', style: TextStyle(fontWeight: FontWeight.w700))),
                      DataColumn(label: Text('LGA', style: TextStyle(fontWeight: FontWeight.w700))),
                      DataColumn(label: Text('Regs', style: TextStyle(fontWeight: FontWeight.w700)), numeric: true),
                      DataColumn(label: Text('Verified', style: TextStyle(fontWeight: FontWeight.w700)), numeric: true),
                      DataColumn(label: Text('Active', style: TextStyle(fontWeight: FontWeight.w700)), numeric: true),
                      DataColumn(label: Text('Inactive', style: TextStyle(fontWeight: FontWeight.w700)), numeric: true),
                      DataColumn(label: Text('Success Tx', style: TextStyle(fontWeight: FontWeight.w700)), numeric: true),
                      DataColumn(label: Text('Failed/Rev', style: TextStyle(fontWeight: FontWeight.w700)), numeric: true),
                      DataColumn(label: Text('Volume', style: TextStyle(fontWeight: FontWeight.w700)), numeric: true),
                      DataColumn(label: Text('Score', style: TextStyle(fontWeight: FontWeight.w700)), numeric: true),
                    ],
                    rows: rows.map((r) {
                      final Map<String, dynamic> m = Map<String, dynamic>.from(
                        r['metrics'] as Map? ?? <String, dynamic>{},
                      );
                      return DataRow(
                        cells: [
                          DataCell(Text('${r['staffId'] ?? '-'}')),
                          DataCell(Text('${r['fullName'] ?? '-'}')),
                          DataCell(Text('${r['displayRole'] ?? r['role'] ?? '-'}')),
                          DataCell(Text('${r['zone'] ?? '-'}')),
                          DataCell(Text('${r['state'] ?? '-'}')),
                          DataCell(Text('${r['lga'] ?? '-'}')),
                          DataCell(Text('${m['customerRegistrations'] ?? 0}')),
                          DataCell(Text('${m['verifiedCustomers'] ?? 0}')),
                          DataCell(Text('${m['activeCustomers'] ?? 0}')),
                          DataCell(Text('${m['inactiveCustomers'] ?? 0}')),
                          DataCell(Text('${m['successfulTransactions'] ?? 0}')),
                          DataCell(Text('${m['failedOrReversedTransactions'] ?? 0}')),
                          DataCell(Text(_naira(m['transactionVolume']))),
                          DataCell(Text('${r['performanceScore'] ?? 0}%')),
                        ],
                      );
                    }).toList(),
                  ),
                ),
        ),
      ],
    );
  }

  Widget _buildAuditTab() => ListView(
        padding: const EdgeInsets.all(16),
        children: _auditLogs.isEmpty
            ? const [Text('No Workforce audit logs yet.', style: TextStyle(color: _muted))]
            : _auditLogs
                .map((l) => Card(
                      child: ListTile(
                        dense: true,
                        title: Text('${l['action']} — ${l['targetUserName'] ?? ''}'),
                        subtitle: Text('By ${l['actorName']} (${l['actorRole']}) • ${l['reason'] ?? l['metadata']?['reason'] ?? ''}\n${l['createdAt'] ?? ''}'),
                        isThreeLine: true,
                      ),
                    ))
                .toList(),
      );

  Future<String?> _exportCsvReport({bool downloadFile = true}) async {
    setState(() {
      _exportingCsv = true;
      _reportError = null;
    });
    try {
      final String tok = await _token();
      final Uri uri = Uri.parse('$_base/admin/workforce/reports/export')
          .replace(queryParameters: _rangeQuery());
      final http.Response res = await http.get(
        uri,
        headers: <String, String>{
          'Authorization': 'Bearer $tok',
          'Accept': 'text/csv, text/plain, */*',
        },
      ).timeout(const Duration(seconds: 30));
      if (res.statusCode != 200) {
        throw Exception('CSV export failed (HTTP ${res.statusCode}).');
      }
      final String csvBody = res.body.trim();
      final List<String> lines = csvBody.isEmpty ? <String>[] : csvBody.split('\n');
      final int rowCount = lines.length > 1 ? lines.length - 1 : 0;

      if (downloadFile && csvBody.isNotEmpty) {
        final String filename = 'servicepay-workforce-report-$_preset.csv';
        await downloadControlCenterCsv(csvBody, filename);
      }

      if (!mounted) return csvBody;
      setState(() {
        _exportedCsvRaw = csvBody;
        _exportedCsvRowCount = rowCount;
        _exportedCsvPreview = lines.isEmpty
            ? 'No rows returned.'
            : lines.take(12).join('\n') +
                (lines.length > 12 ? '\n... ($rowCount staff rows total)' : '');
      });
      if (downloadFile) {
        _snack('CSV report generated and downloaded ($rowCount staff rows).');
      }
      return csvBody;
    } catch (e) {
      final String msg = e.toString().replaceFirst('Exception: ', '');
      if (mounted) {
        setState(() => _reportError = msg);
        _snack(msg, isError: true);
      }
      return null;
    } finally {
      if (mounted) setState(() => _exportingCsv = false);
    }
  }

  Future<void> _copyCsvReport() async {
    String? csv = _exportedCsvRaw;
    if (csv == null || csv.isEmpty) {
      csv = await _exportCsvReport(downloadFile: false);
    }
    if (csv == null || csv.isEmpty) return;
    await Clipboard.setData(ClipboardData(text: csv));
    _snack('CSV report copied to clipboard ($_exportedCsvRowCount staff rows).');
  }

  Future<void> _showEditStaffDialog(Map<String, dynamic> s) async {
    final TextEditingController nameCtrl = TextEditingController(text: s['fullName']?.toString() ?? '');
    final TextEditingController phoneCtrl = TextEditingController(text: s['phone']?.toString() ?? '');
    final TextEditingController emailCtrl = TextEditingController(text: s['email']?.toString() ?? '');
    final TextEditingController reasonCtrl = TextEditingController(text: 'Profile updated by Head Office');
    await showDialog<void>(
      context: context,
      builder: (BuildContext ctx) => AlertDialog(
        title: Text('Edit ${s['fullName']}'),
        content: SizedBox(
          width: 400,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(controller: nameCtrl, decoration: const InputDecoration(labelText: 'Full Name')),
              TextField(controller: phoneCtrl, decoration: const InputDecoration(labelText: 'Phone')),
              TextField(controller: emailCtrl, decoration: const InputDecoration(labelText: 'Email')),
              TextField(controller: reasonCtrl, decoration: const InputDecoration(labelText: 'Audit Reason')),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(
            onPressed: () async {
              try {
                await _req('PUT', '/staff/${s['_id']}', body: <String, dynamic>{
                  'fullName': nameCtrl.text.trim(),
                  'phone': phoneCtrl.text.trim(),
                  'email': emailCtrl.text.trim(),
                  'reason': reasonCtrl.text.trim(),
                });
                if (ctx.mounted) Navigator.pop(ctx);
                _snack('Staff profile updated.');
                _loadAll();
              } catch (e) {
                _snack(e.toString().replaceFirst('Exception: ', ''), isError: true);
              }
            },
            child: const Text('Save Changes'),
          ),
        ],
      ),
    );
  }

  Future<void> _showResetPasswordDialog(Map<String, dynamic> s) async {
    final TextEditingController pwCtrl = TextEditingController();
    final TextEditingController reasonCtrl = TextEditingController(text: 'Authorized access reset');
    await showDialog<void>(
      context: context,
      builder: (BuildContext ctx) => AlertDialog(
        title: Text('Reset Access — ${s['fullName']}'),
        content: SizedBox(
          width: 380,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(controller: pwCtrl, obscureText: true, decoration: const InputDecoration(labelText: 'Temporary Password (min 6 chars)')),
              TextField(controller: reasonCtrl, decoration: const InputDecoration(labelText: 'Reason')),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(
            onPressed: () async {
              try {
                await _req('POST', '/staff/${s['_id']}/reset-password', body: <String, dynamic>{
                  'temporaryPassword': pwCtrl.text.trim(),
                  'reason': reasonCtrl.text.trim(),
                });
                if (ctx.mounted) Navigator.pop(ctx);
                _snack('Staff password reset and active sessions revoked.');
              } catch (e) {
                _snack(e.toString().replaceFirst('Exception: ', ''), isError: true);
              }
            },
            child: const Text('Reset Password'),
          ),
        ],
      ),
    );
  }

  Future<void> _showPayrollPreviewDialog() async {
    try {
      final Map<String, dynamic> data = Map<String, dynamic>.from(
        await _req('POST', '/payroll/preview', body: <String, dynamic>{'periodMonth': _periodMonth}) as Map,
      );
      final List<Map<String, dynamic>> items = _asMaps(data['items']);
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (BuildContext ctx) => AlertDialog(
          title: Text('Payroll Preview — $_periodMonth (${items.length} staff)'),
          content: SizedBox(
            width: 560,
            height: 420,
            child: ListView.builder(
              itemCount: items.length,
              itemBuilder: (_, int i) {
                final Map<String, dynamic> it = items[i];
                return ListTile(
                  dense: true,
                  title: Text('${it['staffName']} (${it['staffRole']})'),
                  subtitle: Text('Base ${_naira(it['baseSalary'])} + Bonus ${_naira(it['calculatedBonus'])} + Comm ${_naira(it['approvedCommission'])} • Score ${it['metricsSnapshot']?['performanceScore'] ?? 0}%'),
                  trailing: Text(_naira(it['finalPayable']), style: const TextStyle(fontWeight: FontWeight.w800)),
                );
              },
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Close')),
          ],
        ),
      );
    } catch (e) {
      _snack(e.toString().replaceFirst('Exception: ', ''), isError: true);
    }
  }

  Future<void> _showPayrollAdjustDialog(Map<String, dynamic> pr) async {
    String type = 'CORRECTION';
    final TextEditingController amtCtrl = TextEditingController();
    final TextEditingController reasonCtrl = TextEditingController();
    await showDialog<void>(
      context: context,
      builder: (BuildContext ctx) => StatefulBuilder(
        builder: (BuildContext ctx, StateSetter setDlg) => AlertDialog(
          title: Text('Manual Adjustment — ${pr['staffName']}'),
          content: SizedBox(
            width: 380,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<String>(
                  value: type,
                  decoration: const InputDecoration(labelText: 'Adjustment Type'),
                  items: const [
                    DropdownMenuItem(value: 'BONUS_ADDITION', child: Text('Bonus Addition (+)')),
                    DropdownMenuItem(value: 'CORRECTION', child: Text('Correction (+/-)')),
                    DropdownMenuItem(value: 'PENALTY', child: Text('Authorized Penalty (-)')),
                  ],
                  onChanged: (v) => setDlg(() => type = v ?? 'CORRECTION'),
                ),
                TextField(controller: amtCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Amount (NGN)')),
                TextField(controller: reasonCtrl, decoration: const InputDecoration(labelText: 'Mandatory Reason')),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            FilledButton(
              onPressed: () async {
                try {
                  await _req('POST', '/payroll/${pr['_id']}/adjust', body: <String, dynamic>{
                    'type': type,
                    'amount': num.tryParse(amtCtrl.text) ?? 0,
                    'reason': reasonCtrl.text.trim(),
                  });
                  if (ctx.mounted) Navigator.pop(ctx);
                  _snack('Payroll adjustment recorded.');
                  _loadAll();
                } catch (e) {
                  _snack(e.toString().replaceFirst('Exception: ', ''), isError: true);
                }
              },
              child: const Text('Apply Adjustment'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showPayrollRejectDialog(Map<String, dynamic> pr) async {
    final TextEditingController reasonCtrl = TextEditingController();
    await showDialog<void>(
      context: context,
      builder: (BuildContext ctx) => AlertDialog(
        title: Text('Reject Payroll — ${pr['staffName']}'),
        content: TextField(controller: reasonCtrl, decoration: const InputDecoration(labelText: 'Rejection Reason (Required)')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(
            onPressed: () async {
              try {
                await _req('POST', '/payroll/${pr['_id']}/reject', body: <String, dynamic>{'reason': reasonCtrl.text.trim()});
                if (ctx.mounted) Navigator.pop(ctx);
                _snack('Payroll rejected.');
                _loadAll();
              } catch (e) {
                _snack(e.toString().replaceFirst('Exception: ', ''), isError: true);
              }
            },
            child: const Text('Reject'),
          ),
        ],
      ),
    );
  }

  Widget _kpi(String label, String value) => Container(
        width: 168,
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
            Text(value, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: _forestDark)),
          ],
        ),
      );

  Widget _miniChip(String k, String v) => Chip(
        label: Text('$k: $v', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
        backgroundColor: Colors.white,
      );

  Widget _card(String title, Widget child) => Card(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: _ink)),
              const SizedBox(height: 10),
              child,
            ],
          ),
        ),
      );
}
