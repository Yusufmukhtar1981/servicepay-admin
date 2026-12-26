import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import 'admin_api_configuration.dart';
import 'admin_delivery_pricing_screen.dart';

/// Head Office calls for riders, open orders, remittances and settings.
class RiderManagementApi {
  RiderManagementApi({http.Client? client, this.tokenLoader}) : client = client ?? http.Client();

  final http.Client client;
  final Future<String> Function()? tokenLoader;

  static const String _base = '${AdminApiConfiguration.baseUrl}/rider-network/admin';

  Future<String> token() async {
    if (tokenLoader != null) return tokenLoader!();
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    for (final String key in const <String>['token', 'auth_token', 'authToken', 'access_token', 'jwt', 'servicepay_token']) {
      final String value = (prefs.getString(key) ?? '').trim();
      if (value.isNotEmpty) return value.replaceFirst(RegExp(r'^Bearer\s+', caseSensitive: false), '');
    }
    return '';
  }

  Future<Map<String, dynamic>> send(String method, String path, [Map<String, dynamic>? body]) async {
    final http.Request request = http.Request(method, Uri.parse('$_base$path'))
      ..headers.addAll(<String, String>{
        'Accept': 'application/json',
        'Content-Type': 'application/json',
        'Authorization': 'Bearer ${await token()}',
      });
    if (body != null) request.body = jsonEncode(body);
    final http.Response response = await http.Response.fromStream(await client.send(request).timeout(const Duration(seconds: 30)));
    Map<String, dynamic> root = <String, dynamic>{};
    try {
      final dynamic decoded = jsonDecode(response.body);
      if (decoded is Map) root = Map<String, dynamic>.from(decoded);
    } catch (_) {}
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw StateError('${root['message'] ?? 'Request failed (${response.statusCode}).'}');
    }
    return root['data'] is Map ? Map<String, dynamic>.from(root['data'] as Map) : <String, dynamic>{};
  }
}

String _message(Object e) => e is StateError ? e.message : 'Unable to reach ServicePay. Please try again.';

List<Map<String, dynamic>> _rows(dynamic value) => value is List
    ? value.whereType<Map>().map((Map m) => Map<String, dynamic>.from(m)).toList()
    : <Map<String, dynamic>>[];

Map<String, dynamic> _map(dynamic value) => value is Map ? Map<String, dynamic>.from(value) : <String, dynamic>{};

String _words(dynamic value) => '${value ?? ''}'.replaceAll('_', ' ');

Future<String?> _ask(BuildContext context, String title, String label, {bool required = true}) async {
  final TextEditingController text = TextEditingController();
  final bool? ok = await showDialog<bool>(
    context: context,
    builder: (BuildContext context) => AlertDialog(
      title: Text(title),
      content: TextField(controller: text, autofocus: true, decoration: InputDecoration(labelText: label)),
      actions: <Widget>[
        TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Confirm')),
      ],
    ),
  );
  if (ok != true || (required && text.text.trim().isEmpty)) return null;
  return text.text.trim();
}

class AdminRiderManagementScreen extends StatelessWidget {
  const AdminRiderManagementScreen({super.key, this.api});

  final RiderManagementApi? api;

  @override
  Widget build(BuildContext context) {
    final RiderManagementApi client = api ?? RiderManagementApi();
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Rider Management'),
          bottom: const TabBar(tabs: <Tab>[Tab(text: 'Riders'), Tab(text: 'Orders & Cash'), Tab(text: 'Settings')]),
        ),
        body: TabBarView(children: <Widget>[_RidersTab(api: client), _OrdersTab(api: client), _SettingsTab(api: client)]),
      ),
    );
  }
}

class _RidersTab extends StatefulWidget {
  const _RidersTab({required this.api});
  final RiderManagementApi api;

  @override
  State<_RidersTab> createState() => _RidersTabState();
}

class _RidersTabState extends State<_RidersTab> {
  static const Map<String, String> _views = <String, String>{
    'all': 'All Riders',
    'office': 'Office Riders',
    'independent': 'Independent Riders',
    'pending': 'Pending Approvals',
    'online': 'Online',
    'offline': 'Offline',
    'suspended': 'Suspended',
    'unassigned': 'Unassigned',
  };

  String _view = 'all';
  String _search = '';
  int _page = 1;
  Map<String, dynamic> _data = <String, dynamic>{};
  bool _loading = true;
  String? _error;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _load();
    _timer = Timer.periodic(const Duration(seconds: 20), (_) {
      if (mounted && ModalRoute.of(context)?.isCurrent == true) _load();
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    final String view = _view;
    try {
      final Map<String, dynamic> data = await widget.api
          .send('GET', '/riders?view=$view&page=$_page&search=${Uri.encodeQueryComponent(_search)}');
      if (!mounted || view != _view) return;
      setState(() {
        _data = data;
        _error = null;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = _message(e);
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final Map<String, dynamic> counts = _map(_data['counts']);
    final List<Map<String, dynamic>> riders = _rows(_data['riders']);
    final int total = (_data['total'] as num?)?.toInt() ?? 0;
    return ListView(padding: const EdgeInsets.all(12), children: <Widget>[
      Wrap(spacing: 6, runSpacing: 6, children: <Widget>[
        for (final MapEntry<String, String> view in _views.entries)
          ChoiceChip(
            label: Text('${view.value} (${counts[view.key] ?? '…'})'),
            selected: _view == view.key,
            onSelected: (_) {
              setState(() {
                _view = view.key;
                _page = 1;
                _loading = true;
              });
              _load();
            },
          ),
      ]),
      const SizedBox(height: 10),
      TextField(
        decoration: const InputDecoration(labelText: 'Search name, phone or Rider ID', prefixIcon: Icon(Icons.search), border: OutlineInputBorder()),
        onSubmitted: (String v) {
          _search = v.trim();
          _page = 1;
          _load();
        },
      ),
      if (_loading) const LinearProgressIndicator(),
      if (_error != null) Card(child: ListTile(title: Text(_error!), trailing: TextButton(onPressed: _load, child: const Text('Retry')))),
      if (!_loading && _error == null && riders.isEmpty) const Card(child: ListTile(title: Text('No riders in this list.'))),
      for (final Map<String, dynamic> rider in riders)
        Card(
          child: ListTile(
            title: Text('${rider['fullName'] ?? ''}  •  ${rider['riderId'] ?? ''}'),
            subtitle: Text(<String>[
              _words(rider['riderType']),
              if ('${rider['officeName']}'.isNotEmpty) 'Office: ${rider['officeName']}',
              if ('${rider['managerName']}'.isNotEmpty) 'Manager: ${rider['managerName']}',
              <dynamic>[rider['officeLga'], rider['officeState']].where((dynamic v) => '${v ?? ''}'.isNotEmpty).join(', '),
              '${_words(rider['status'])} • ${_words(rider['riderVerificationStatus'])} • ${_words(rider['availabilityStatus'])}',
            ].where((String v) => v.isNotEmpty).join('\n')),
            trailing: const Icon(Icons.chevron_right),
            onTap: () async {
              await Navigator.of(context).push(MaterialPageRoute<void>(
                builder: (_) => RiderProfileScreen(api: widget.api, riderId: '${rider['_id']}', offices: _rows(_data['offices'])),
              ));
              _load();
            },
          ),
        ),
      if (total > 50)
        Row(mainAxisAlignment: MainAxisAlignment.center, children: <Widget>[
          IconButton(onPressed: _page > 1 ? () { _page--; _load(); } : null, icon: const Icon(Icons.chevron_left)),
          Text('Page $_page of ${(total / 50).ceil()}'),
          IconButton(onPressed: _page * 50 < total ? () { _page++; _load(); } : null, icon: const Icon(Icons.chevron_right)),
        ]),
    ]);
  }
}

class RiderProfileScreen extends StatefulWidget {
  const RiderProfileScreen({super.key, required this.api, required this.riderId, required this.offices});

  final RiderManagementApi api;
  final String riderId;
  final List<Map<String, dynamic>> offices;

  @override
  State<RiderProfileScreen> createState() => _RiderProfileScreenState();
}

class _RiderProfileScreenState extends State<RiderProfileScreen> {
  Map<String, dynamic>? _data;
  String? _error;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _run('GET', '');
  }

  Future<void> _run(String method, String suffix, [Map<String, dynamic>? body]) async {
    setState(() => _busy = true);
    try {
      final Map<String, dynamic> data = await widget.api.send(method, '/riders/${widget.riderId}$suffix', body);
      if (!mounted) return;
      setState(() {
        _data = data;
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = _message(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _assign() async {
    final Map<String, dynamic>? office = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (BuildContext context) => SimpleDialog(
        title: const Text('Choose Delivery Office'),
        children: <Widget>[
          for (final Map<String, dynamic> o in widget.offices)
            SimpleDialogOption(onPressed: () => Navigator.pop(context, o), child: Text('${o['name']} • ${o['lga'] ?? ''} ${o['state'] ?? ''}')),
        ],
      ),
    );
    if (office == null || !mounted) return;
    final String? reason = await _ask(context, 'Assign to ${office['name']}', 'Reason');
    if (reason != null) await _run('POST', '/office', <String, dynamic>{'targetOfficeId': office['_id'], 'reason': reason});
  }

  Future<void> _approve() async {
    final bool? ok = await showDialog<bool>(
      context: context,
      builder: (BuildContext context) => AlertDialog(
        title: const Text('Approve as Independent Rider'),
        content: const Text('Confirm that you have checked this person\'s identity and documents.'),
        actions: <Widget>[
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Approve')),
        ],
      ),
    );
    if (ok == true) await _run('POST', '/decision', <String, dynamic>{'decision': 'APPROVE', 'confirmIndependent': true});
  }

  Widget _section(String title, List<Widget> children) => Card(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
            Text(title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
            const SizedBox(height: 6),
            ...children,
          ]),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final Map<String, dynamic> rider = _map(_data?['rider']);
    final Map<String, dynamic> performance = _map(_data?['performance']);
    final bool hasOffice = rider['riderType'] == 'OFFICE_RIDER';
    final bool suspended = rider['status'] != 'ACTIVE';
    return Scaffold(
      appBar: AppBar(title: Text('${rider['fullName'] ?? 'Rider Profile'}')),
      body: ListView(padding: const EdgeInsets.all(12), children: <Widget>[
        if (_busy) const LinearProgressIndicator(),
        if (_error != null) Card(color: Colors.red.shade50, child: ListTile(title: Text(_error!))),
        if (_data != null) ...<Widget>[
          Wrap(spacing: 8, runSpacing: 8, children: <Widget>[
            FilledButton(onPressed: _busy ? null : _assign, child: Text(hasOffice ? 'Transfer to Another Office' : 'Assign to Delivery Office')),
            if (hasOffice)
              OutlinedButton(
                onPressed: _busy
                    ? null
                    : () async {
                        final String? reason = await _ask(context, 'Remove Office Assignment', 'Reason');
                        if (reason != null) await _run('DELETE', '/office', <String, dynamic>{'reason': reason});
                      },
                child: const Text('Remove Office Assignment'),
              ),
            if (!hasOffice) FilledButton.tonal(onPressed: _busy ? null : _approve, child: const Text('Approve Independent')),
            if (!hasOffice)
              OutlinedButton(
                onPressed: _busy
                    ? null
                    : () async {
                        final String? note = await _ask(context, 'Reject Independent Rider', 'Reason');
                        if (note != null) await _run('POST', '/decision', <String, dynamic>{'decision': 'REJECT', 'note': note});
                      },
                child: const Text('Reject'),
              ),
            OutlinedButton(
              onPressed: _busy
                  ? null
                  : () async {
                      final String? reason = await _ask(context, suspended ? 'Activate Rider' : 'Suspend Rider', 'Reason');
                      if (reason != null) await _run('POST', '/status', <String, dynamic>{'status': suspended ? 'ACTIVE' : 'SUSPENDED', 'reason': reason});
                    },
              child: Text(suspended ? 'Activate Rider' : 'Suspend Rider'),
            ),
          ]),
          _section('Profile', <Widget>[
            for (final MapEntry<String, String> field in const <String, String>{
              'riderId': 'Rider ID',
              'riderType': 'Type',
              'phone': 'Phone',
              'email': 'Email',
              'riderAddress': 'Address',
              'officeState': 'State',
              'officeLga': 'LGA',
              'vehicleType': 'Vehicle',
              'plateNumber': 'Registration',
              'officeName': 'Office',
              'managerName': 'Manager',
              'status': 'Account',
              'riderVerificationStatus': 'Verification',
              'availabilityStatus': 'Availability',
              'riderVerificationNote': 'Note',
            }.entries)
              if ('${rider[field.key] ?? ''}'.isNotEmpty) Text('${field.value}: ${_words(rider[field.key])}'),
          ]),
          _section('Documents', <Widget>[
            if (_rows(_data!['documents']).isEmpty) const Text('No uploaded documents.'),
            for (final Map<String, dynamic> doc in _rows(_data!['documents']))
              TextButton.icon(
                icon: const Icon(Icons.description_outlined),
                onPressed: '${doc['url']}'.isEmpty ? null : () => launchUrl(Uri.parse('${doc['url']}'), mode: LaunchMode.externalApplication),
                label: Text(_words(doc['docType'])),
              ),
          ]),
          _section('Performance and Revenue', <Widget>[
            Text('Deliveries: ${performance['total'] ?? 0}'),
            for (final MapEntry<String, dynamic> row in _map(performance['byStatus']).entries) Text('${_words(row.key)}: ${row.value}'),
            Text('Paid delivery revenue: ₦${performance['paidRevenue'] ?? 0}'),
            Text('Rider earnings credited: ₦${performance['riderEarnings'] ?? 0}'),
          ]),
          _section('Office Assignment History', <Widget>[
            if (_rows(_data!['assignmentHistory']).isEmpty) const Text('No assignment history.'),
            for (final Map<String, dynamic> h in _rows(_data!['assignmentHistory']))
              Text('${h['officeName']}: ${'${h['assignedAt'] ?? ''}'.split('T').first} to ${h['unassignedAt'] == null ? 'now' : '${h['unassignedAt']}'.split('T').first} ${h['reason'] ?? ''}'),
          ]),
          _section('Delivery History', <Widget>[
            if (_rows(_data!['deliveries']).isEmpty) const Text('No deliveries.'),
            for (final Map<String, dynamic> d in _rows(_data!['deliveries']))
              Text('${d['trackingNumber']} • ${_words(d['status'])} • ${_words(d['paymentStatus'])} • ₦${d['deliveryFee']}'),
          ]),
          _section('Cash Remittance History', <Widget>[
            if (_rows(_data!['remittances']).isEmpty) const Text('No cash collections.'),
            for (final Map<String, dynamic> d in _rows(_data!['remittances']))
              Text('${d['trackingNumber']} • ₦${d['deliveryFee']} • ${d['paymentStatus'] == 'PAID' ? 'Verified' : _words(_map(d['cashCollection'])['verificationStatus'] ?? 'NOT REMITTED')}'),
          ]),
        ],
      ]),
    );
  }
}

class _OrdersTab extends StatefulWidget {
  const _OrdersTab({required this.api});
  final RiderManagementApi api;

  @override
  State<_OrdersTab> createState() => _OrdersTabState();
}

class _OrdersTabState extends State<_OrdersTab> {
  Map<String, dynamic> _data = <String, dynamic>{};
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final Map<String, dynamic> data = await widget.api.send('GET', '/orders');
      if (!mounted) return;
      setState(() {
        _data = data;
        _error = null;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = _message(e);
        _loading = false;
      });
    }
  }

  Future<void> _act(Future<void> Function() work, String done) async {
    String result = done;
    try {
      await work();
    } catch (e) {
      result = _message(e);
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(result)));
    await _load();
  }

  Future<void> _reassign(Map<String, dynamic> order) async {
    List<Map<String, dynamic>> riders;
    try {
      riders = _rows((await widget.api.send('GET', '/riders?view=online'))['riders'])
          .where((Map<String, dynamic> r) => r['availabilityStatus'] == 'ONLINE' && r['riderVerificationStatus'] == 'VERIFIED')
          .toList();
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(_message(e))));
      return;
    }
    if (!mounted) return;
    final String? riderId = await showDialog<String>(
      context: context,
      builder: (BuildContext context) => SimpleDialog(
        title: const Text('Assign to an online rider'),
        children: <Widget>[
          if (riders.isEmpty) const Padding(padding: EdgeInsets.all(16), child: Text('No verified rider is online.')),
          for (final Map<String, dynamic> r in riders)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(context, '${r['_id']}'),
              child: Text('${r['fullName']} • ${_words(r['riderType'])} • ${r['officeState'] ?? ''}'),
            ),
        ],
      ),
    );
    if (riderId == null) return;
    await _act(() async => widget.api.send('POST', '/orders/${order['_id']}/reassign', <String, dynamic>{'riderId': riderId}), 'Order assigned.');
  }

  Widget _order(Map<String, dynamic> order, {List<Widget> actions = const <Widget>[]}) => Card(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
            Text('${order['trackingNumber']} • ₦${order['deliveryFee']}', style: const TextStyle(fontWeight: FontWeight.w700)),
            Text('${_words(order['status'])} • ${_words(order['paymentStatus'])} • ${_words(order['orderSource'])}'),
            Text('${order['pickupLga'] ?? ''} ${order['pickupState'] ?? ''} → ${order['deliveryLga'] ?? ''} ${order['deliveryState'] ?? ''}'),
            Text('Rider: ${order['riderName'] ?? 'Unassigned'}  •  Office: ${_map(order['officeSnapshot'])['name'] ?? 'None'}'),
            if (_map(order['priceBreakdown'])['referenceFee'] != null) Text('Standard tariff: ₦${_map(order['priceBreakdown'])['referenceFee']}'),
            if (_map(order['cashCollection'])['declaredReference'] != null)
              Text('${_words(_map(order['cashCollection'])['declaredMethod'])} ref: ${_map(order['cashCollection'])['declaredReference']}'),
            if (actions.isNotEmpty) Wrap(spacing: 8, children: actions),
          ]),
        ),
      );

  List<Widget> _group(String title, String key, List<Widget> Function(Map<String, dynamic>) actions) {
    final List<Map<String, dynamic>> orders = _rows(_data[key]);
    return <Widget>[
      Padding(
        padding: const EdgeInsets.only(top: 12, bottom: 4),
        child: Text('$title (${orders.length})', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
      ),
      for (final Map<String, dynamic> o in orders) _order(o, actions: actions(o)),
    ];
  }

  @override
  Widget build(BuildContext context) => RefreshIndicator(
        onRefresh: _load,
        child: ListView(padding: const EdgeInsets.all(12), children: <Widget>[
          Align(alignment: Alignment.centerRight, child: TextButton.icon(onPressed: _load, icon: const Icon(Icons.refresh), label: const Text('Refresh'))),
          if (_loading) const LinearProgressIndicator(),
          if (_error != null) Card(child: ListTile(title: Text(_error!))),
          ..._group('Remittances to verify', 'remittances', (Map<String, dynamic> o) => <Widget>[
                FilledButton(
                  onPressed: () async {
                    final String? reference = await _ask(context, 'Confirm ₦${o['deliveryFee']} was received', 'Bank / receipt reference');
                    if (reference == null) return;
                    await _act(() async {
                      final http.Response response = await widget.api.client.post(
                        Uri.parse('${AdminApiConfiguration.baseUrl}/delivery-center/orders/${o['_id']}/confirm-payment'),
                        headers: <String, String>{'Content-Type': 'application/json', 'Authorization': 'Bearer ${await widget.api.token()}'},
                        body: jsonEncode(<String, dynamic>{
                          'paymentMethod': _map(o['cashCollection'])['declaredMethod'],
                          'paymentReference': reference,
                          'amountReceived': o['deliveryFee'],
                        }),
                      );
                      if (response.statusCode != 200) throw StateError('${jsonDecode(response.body)['message']}');
                    }, 'Payment verified.');
                  },
                  child: const Text('Verify Payment'),
                ),
                OutlinedButton(
                  onPressed: () async {
                    final String? reason = await _ask(context, 'Reject remittance', 'Reason');
                    if (reason == null) return;
                    await _act(() async => widget.api.send('POST', '/orders/${o['_id']}/reject-remittance', <String, dynamic>{'reason': reason}), 'Remittance rejected.');
                  },
                  child: const Text('Reject'),
                ),
              ]),
          ..._group('Waiting for a rider', 'open', (Map<String, dynamic> o) => <Widget>[TextButton(onPressed: () => _reassign(o), child: const Text('Assign Rider'))]),
          ..._group('Assigned, not picked up', 'active', (Map<String, dynamic> o) => <Widget>[TextButton(onPressed: () => _reassign(o), child: const Text('Reassign'))]),
          ..._group('Negotiated fees', 'negotiated', (_) => <Widget>[]),
        ]),
      );
}

class _SettingsTab extends StatefulWidget {
  const _SettingsTab({required this.api});
  final RiderManagementApi api;

  @override
  State<_SettingsTab> createState() => _SettingsTabState();
}

class _SettingsTabState extends State<_SettingsTab> {
  static const List<String> _categories = <String>['DOCUMENTS', 'ELECTRONICS', 'FASHION', 'FOOD', 'PHARMACEUTICALS', 'SPARE_PARTS', 'FRAGILE'];

  final TextEditingController _min = TextEditingController();
  final TextEditingController _max = TextEditingController();
  final TextEditingController _heavyKg = TextEditingController();
  final TextEditingController _heavyFee = TextEditingController();
  final Map<String, TextEditingController> _special = <String, TextEditingController>{
    for (final String c in _categories) c: TextEditingController(),
  };
  List<Map<String, dynamic>> _far = <Map<String, dynamic>>[];
  bool _flexible = true;
  bool _independent = true;
  bool _marketplace = true;
  int? _version;
  num? _standard;
  bool _busy = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    for (final TextEditingController c in <TextEditingController>[_min, _max, _heavyKg, _heavyFee, ..._special.values]) {
      c.dispose();
    }
    super.dispose();
  }

  void _apply(Map<String, dynamic> s) {
    _version = (s['version'] as num?)?.toInt() ?? 0;
    _flexible = s['offlineFlexiblePricing'] == true;
    _independent = s['independentRidersEnabled'] == true;
    _marketplace = s['marketplaceEnabled'] == true;
    _min.text = '${s['offlineMinFee'] ?? ''}';
    _max.text = '${s['offlineMaxFee'] ?? ''}';
    _heavyKg.text = '${s['heavyThresholdKg'] ?? 0}';
    _heavyFee.text = '${s['heavyFeePerKg'] ?? 0}';
    final Map<String, dynamic> special = _map(s['categorySurcharges']);
    for (final String c in _categories) {
      _special[c]!.text = '${special[c] ?? 0}';
    }
    _far = _rows(s['longDistanceSurcharges']);
  }

  Future<void> _load() async {
    try {
      final Map<String, dynamic> data = await widget.api.send('GET', '/settings');
      if (!mounted) return;
      setState(() {
        _apply(_map(data['settings']));
        _standard = _map(data['standard'])['price'] as num?;
        _busy = false;
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = _message(e);
      });
    }
  }

  Future<void> _save() async {
    double? number(TextEditingController c) => double.tryParse(c.text.trim());
    final List<double?> values = <double?>[number(_min), number(_max), number(_heavyKg), number(_heavyFee), for (final String c in _categories) number(_special[c]!)];
    if (values.any((double? v) => v == null)) {
      setState(() => _error = 'Every price field needs a number (use 0 for no surcharge).');
      return;
    }
    final bool? ok = await showDialog<bool>(
      context: context,
      builder: (BuildContext context) => AlertDialog(
        title: const Text('Apply these settings?'),
        content: const Text('New orders use them immediately.'),
        actions: <Widget>[
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Apply')),
        ],
      ),
    );
    if (ok != true) return;
    setState(() => _busy = true);
    try {
      final Map<String, dynamic> data = await widget.api.send('PUT', '/settings', <String, dynamic>{
        'confirmed': true,
        'expectedVersion': _version,
        'offlineFlexiblePricing': _flexible,
        'independentRidersEnabled': _independent,
        'marketplaceEnabled': _marketplace,
        'offlineMinFee': number(_min),
        'offlineMaxFee': number(_max),
        'heavyThresholdKg': number(_heavyKg),
        'heavyFeePerKg': number(_heavyFee),
        'categorySurcharges': <String, double>{for (final String c in _categories) c: number(_special[c]!)!},
        'longDistanceSurcharges': _far,
      });
      if (!mounted) return;
      setState(() {
        _apply(_map(data['settings']));
        _error = null;
      });
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Settings saved.')));
    } catch (e) {
      if (mounted) setState(() => _error = _message(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _addFar() async {
    final TextEditingController from = TextEditingController(), to = TextEditingController(), fee = TextEditingController();
    final bool? ok = await showDialog<bool>(
      context: context,
      builder: (BuildContext context) => AlertDialog(
        title: const Text('Long-distance surcharge'),
        content: Column(mainAxisSize: MainAxisSize.min, children: <Widget>[
          TextField(controller: from, decoration: const InputDecoration(labelText: 'Pickup LGA')),
          TextField(controller: to, decoration: const InputDecoration(labelText: 'Destination LGA')),
          TextField(controller: fee, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Extra fee (₦)')),
        ]),
        actions: <Widget>[
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Add')),
        ],
      ),
    );
    final double? amount = double.tryParse(fee.text.trim());
    if (ok != true || amount == null || from.text.trim().isEmpty || to.text.trim().isEmpty) return;
    setState(() => _far = <Map<String, dynamic>>[..._far, <String, dynamic>{'fromLga': from.text.trim(), 'toLga': to.text.trim(), 'fee': amount}]);
  }

  Widget _field(TextEditingController c, String label) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: TextField(controller: c, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: label, border: const OutlineInputBorder())),
      );

  @override
  Widget build(BuildContext context) => ListView(padding: const EdgeInsets.all(12), children: <Widget>[
        if (_busy) const LinearProgressIndicator(),
        if (_error != null) Card(color: Colors.red.shade50, child: ListTile(title: Text(_error!), trailing: TextButton(onPressed: _load, child: const Text('Reload')))),
        Card(
          child: ListTile(
            title: Text('Standard online delivery fee: ${_standard == null ? '…' : '₦$_standard'}'),
            subtitle: const Text('Change it, and interstate route prices, in Delivery Pricing.'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () async {
              await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const AdminDeliveryPricingScreen()));
              _load();
            },
          ),
        ),
        SwitchListTile(title: const Text('Offline flexible pricing'), value: _flexible, onChanged: (bool v) => setState(() => _flexible = v)),
        _field(_min, 'Minimum offline fee (₦)'),
        _field(_max, 'Maximum offline fee (₦)'),
        SwitchListTile(title: const Text('Independent rider operations'), value: _independent, onChanged: (bool v) => setState(() => _independent = v)),
        SwitchListTile(title: const Text('Open order marketplace'), value: _marketplace, onChanged: (bool v) => setState(() => _marketplace = v)),
        const Text('Package weight pricing (online orders)', style: TextStyle(fontWeight: FontWeight.w800)),
        const SizedBox(height: 8),
        _field(_heavyKg, 'Heavy above (kg, 0 = off)'),
        _field(_heavyFee, 'Extra fee per kg above that (₦)'),
        const Text('Special category surcharges (online orders)', style: TextStyle(fontWeight: FontWeight.w800)),
        const SizedBox(height: 8),
        for (final String c in _categories) _field(_special[c]!, '${_words(c)} (₦)'),
        const Text('Long-distance surcharges by LGA pair', style: TextStyle(fontWeight: FontWeight.w800)),
        for (int i = 0; i < _far.length; i++)
          ListTile(
            title: Text('${_far[i]['fromLga']} → ${_far[i]['toLga']}: ₦${_far[i]['fee']}'),
            trailing: IconButton(tooltip: 'Remove', icon: const Icon(Icons.delete_outline), onPressed: () => setState(() => _far.removeAt(i))),
          ),
        TextButton.icon(onPressed: _addFar, icon: const Icon(Icons.add), label: const Text('Add LGA pair')),
        const SizedBox(height: 8),
        FilledButton(onPressed: _busy || _version == null ? null : _save, child: const Text('Save Settings')),
      ]);
}
