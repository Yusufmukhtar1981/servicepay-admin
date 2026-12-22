import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'admin_logistics_partners_api.dart';

const Color _lpnGreen = Color(0xFF0B6E4F);
const Color _lpnDark = Color(0xFF073B2A);

class AdminLogisticsPartnersScreen extends StatefulWidget {
  const AdminLogisticsPartnersScreen({super.key, this.api});
  final AdminLogisticsPartnersApi? api;

  @override
  State<AdminLogisticsPartnersScreen> createState() => _AdminLogisticsPartnersScreenState();
}

class _AdminLogisticsPartnersScreenState extends State<AdminLogisticsPartnersScreen> with SingleTickerProviderStateMixin {
  late final AdminLogisticsPartnersApi _api;
  late final TabController _tabs;

  bool _loading = true;
  String _error = '';
  String _rankingPeriod = 'monthly';
  String _statusFilter = 'ALL';

  Map<String, dynamic> _overview = <String, dynamic>{};
  List<Map<String, dynamic>> _rankings = <Map<String, dynamic>>[];
  List<Map<String, dynamic>> _complaints = <Map<String, dynamic>>[];
  List<Map<String, dynamic>> _audits = <Map<String, dynamic>>[];

  @override
  void initState() {
    super.initState();
    _api = widget.api ?? AdminLogisticsPartnersApi();
    _tabs = TabController(length: 5, vsync: this);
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
      final res = await Future.wait<dynamic>(<Future<dynamic>>[
        _api.getOverview(),
        _api.getRankings(period: _rankingPeriod),
        _api.getComplaints(),
        _api.getAuditLogs(),
      ]);
      if (!mounted) return;
      final rMap = Map<String, dynamic>.from(res[1] as Map);
      setState(() {
        _overview = Map<String, dynamic>.from(res[0] as Map);
        _rankings = (rMap['rankings'] as List? ?? const <dynamic>[])
            .whereType<Map>()
            .map((m) => Map<String, dynamic>.from(m))
            .toList();
        _complaints = List<Map<String, dynamic>>.from(res[2] as List);
        _audits = List<Map<String, dynamic>>.from(res[3] as List);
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
      SnackBar(content: Text(msg), backgroundColor: error ? Colors.red.shade700 : _lpnGreen),
    );
  }

  String _naira(dynamic v) => '₦${(num.tryParse('${v ?? 0}') ?? 0).toStringAsFixed(2)}';

  String _generateTempPassword() {
    const chars = 'ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnopqrstuvwxyz23456789@#';
    final rnd = Random.secure();
    return 'Sp@${List.generate(9, (_) => chars[rnd.nextInt(chars.length)]).join()}';
  }

  Future<void> _showOneTimeCredentialsDialog({
    required String title,
    required String partnerId,
    required String loginId,
    required String tempPassword,
  }) async {
    final copyText = 'ServicePay Logistics Partner Login\nPortal: https://servicepay.ng/partners\nPartner ID: $partnerId\nLogin: $loginId\nTemporary Password: $tempPassword\n(Must be changed on first login)';
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: SelectableText(
          '$copyText\n\nSave or share this temporary password securely now — it is not stored in plaintext and will not be shown again.',
        ),
        actions: <Widget>[
          TextButton.icon(
            onPressed: () {
              Clipboard.setData(ClipboardData(text: copyText));
              _snack('Temporary login details copied to clipboard.');
            },
            icon: const Icon(Icons.copy, size: 16),
            label: const Text('Copy Credentials'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: _lpnGreen, foregroundColor: Colors.white),
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Done'),
          ),
        ],
      ),
    );
  }

  Future<void> _openCreatePartnerDialog() async {
    final companyCtrl = TextEditingController();
    final ownerCtrl = TextEditingController();
    final phoneCtrl = TextEditingController();
    final emailCtrl = TextEditingController();
    final loginCtrl = TextEditingController();
    final tempPassCtrl = TextEditingController();
    final confirmPassCtrl = TextEditingController();
    final addressCtrl = TextEditingController();
    final stateCtrl = TextEditingController(text: 'Lagos');
    final lgaCtrl = TextEditingController(text: 'Ikeja');
    final cacCtrl = TextEditingController();
    final feeCtrl = TextEditingController(text: '50');
    final trialCtrl = TextEditingController(text: '30');
    bool obscure = true;
    bool busy = false;
    Map<String, dynamic>? createdResult;

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          title: const Text('Create Logistics Partner (Direct Head Office Onboarding)'),
          content: SizedBox(
            width: 480,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  TextField(controller: companyCtrl, decoration: const InputDecoration(labelText: 'Company Name *')),
                  TextField(controller: cacCtrl, decoration: const InputDecoration(labelText: 'CAC Registration Number')),
                  TextField(controller: ownerCtrl, decoration: const InputDecoration(labelText: 'Owner Full Name *')),
                  TextField(controller: phoneCtrl, decoration: const InputDecoration(labelText: 'Owner Phone *')),
                  TextField(controller: emailCtrl, decoration: const InputDecoration(labelText: 'Company Email *')),
                  TextField(controller: loginCtrl, decoration: const InputDecoration(labelText: 'Login Identifier (optional — defaults to email)')),
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: TextField(
                          controller: tempPassCtrl,
                          obscureText: obscure,
                          decoration: InputDecoration(
                            labelText: 'Temporary Password (min 8 chars) *',
                            suffixIcon: IconButton(
                              icon: Icon(obscure ? Icons.visibility : Icons.visibility_off),
                              onPressed: () => setDlg(() => obscure = !obscure),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      OutlinedButton(
                        onPressed: () {
                          final g = _generateTempPassword();
                          setDlg(() {
                            tempPassCtrl.text = g;
                            confirmPassCtrl.text = g;
                            obscure = false;
                          });
                        },
                        child: const Text('Auto-Generate'),
                      ),
                    ],
                  ),
                  TextField(
                    controller: confirmPassCtrl,
                    obscureText: obscure,
                    decoration: const InputDecoration(labelText: 'Confirm Temporary Password *'),
                  ),
                  TextField(controller: addressCtrl, decoration: const InputDecoration(labelText: 'Office Address *')),
                  TextField(controller: stateCtrl, decoration: const InputDecoration(labelText: 'State *')),
                  TextField(controller: lgaCtrl, decoration: const InputDecoration(labelText: 'LGA *')),
                  TextField(controller: feeCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Platform Fee per Completed Delivery (₦)')),
                  TextField(controller: trialCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Free Trial Days')),
                ],
              ),
            ),
          ),
          actions: <Widget>[
            TextButton(onPressed: busy ? null : () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: _lpnGreen, foregroundColor: Colors.white),
              onPressed: busy
                  ? null
                  : () async {
                      final tp = tempPassCtrl.text.trim();
                      if (tp.isNotEmpty && tp != confirmPassCtrl.text.trim()) {
                        _snack('Temporary password and confirmation do not match.', error: true);
                        return;
                      }
                      if (tp.isNotEmpty && tp.length < 8) {
                        _snack('Temporary password must be at least 8 characters.', error: true);
                        return;
                      }
                      setDlg(() => busy = true);
                      try {
                        createdResult = await _api.createPartner(<String, dynamic>{
                          'companyName': companyCtrl.text.trim(),
                          'cacRegistrationNumber': cacCtrl.text.trim(),
                          'ownerFullName': ownerCtrl.text.trim(),
                          'ownerPhone': phoneCtrl.text.trim(),
                          'email': emailCtrl.text.trim(),
                          if (loginCtrl.text.trim().isNotEmpty) 'loginIdentifier': loginCtrl.text.trim(),
                          if (tp.isNotEmpty) 'temporaryPassword': tp,
                          'officeAddress': addressCtrl.text.trim(),
                          'state': stateCtrl.text.trim(),
                          'lga': lgaCtrl.text.trim(),
                          'platformFeeNgn': double.tryParse(feeCtrl.text.trim()) ?? 50,
                          'freeTrialDays': int.tryParse(trialCtrl.text.trim()) ?? 30,
                        });
                        if (ctx.mounted) Navigator.pop(ctx, true);
                      } catch (e) {
                        setDlg(() => busy = false);
                        _snack(e.toString(), error: true);
                      }
                    },
              child: Text(busy ? 'Creating...' : 'Create Partner'),
            ),
          ],
        ),
      ),
    );
    if (ok == true && createdResult != null) {
      final p = createdResult!['partner'] as Map? ?? const <String, dynamic>{};
      await _showOneTimeCredentialsDialog(
        title: 'Partner Created — Temporary Login Credentials',
        partnerId: '${p['partnerId'] ?? ''}',
        loginId: '${createdResult!['loginIdentifier'] ?? createdResult!['ownerEmail'] ?? ''}',
        tempPassword: '${createdResult!['temporaryPassword'] ?? ''}',
      );
      await _loadAll();
    }
  }

  Future<void> _openResetPasswordDialog(String partnerId, String companyName) async {
    final passCtrl = TextEditingController(text: _generateTempPassword());
    final confirmCtrl = TextEditingController(text: passCtrl.text);
    bool obscure = false;
    bool busy = false;
    Map<String, dynamic>? resetRes;

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          title: Text('Reset Temporary Password — $companyName'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              const Text('All active sessions for this partner will be revoked and the partner will be forced to change this password on first login.', style: TextStyle(fontSize: 12, color: Colors.black54)),
              const SizedBox(height: 8),
              TextField(
                controller: passCtrl,
                obscureText: obscure,
                decoration: InputDecoration(
                  labelText: 'New Temporary Password *',
                  suffixIcon: IconButton(icon: Icon(obscure ? Icons.visibility : Icons.visibility_off), onPressed: () => setDlg(() => obscure = !obscure)),
                ),
              ),
              TextField(controller: confirmCtrl, obscureText: obscure, decoration: const InputDecoration(labelText: 'Confirm Temporary Password *')),
            ],
          ),
          actions: <Widget>[
            TextButton(onPressed: busy ? null : () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: _lpnGreen, foregroundColor: Colors.white),
              onPressed: busy
                  ? null
                  : () async {
                      if (passCtrl.text.trim() != confirmCtrl.text.trim() || passCtrl.text.trim().length < 8) {
                        _snack('Passwords must match and be at least 8 characters.', error: true);
                        return;
                      }
                      setDlg(() => busy = true);
                      try {
                        resetRes = await _api.resetPartnerPassword(partnerId, temporaryPassword: passCtrl.text.trim());
                        if (ctx.mounted) Navigator.pop(ctx, true);
                      } catch (e) {
                        setDlg(() => busy = false);
                        _snack(e.toString(), error: true);
                      }
                    },
              child: Text(busy ? 'Resetting...' : 'Reset Password'),
            ),
          ],
        ),
      ),
    );
    if (ok == true && resetRes != null) {
      await _showOneTimeCredentialsDialog(
        title: 'Password Reset Complete',
        partnerId: partnerId,
        loginId: '${resetRes!['loginIdentifier'] ?? resetRes!['email'] ?? ''}',
        tempPassword: '${resetRes!['temporaryPassword'] ?? ''}',
      );
      await _loadAll();
    }
  }

  Future<void> _openAddCreditsDialog(String partnerId, String companyName) async {
    final amtCtrl = TextEditingController(text: '5000');
    final noteCtrl = TextEditingController(text: 'Prepaid platform service credit purchase');
    bool busy = false;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          title: Text('Add Service Credits — $companyName'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              TextField(controller: amtCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Credit Amount (₦) *')),
              TextField(controller: noteCtrl, decoration: const InputDecoration(labelText: 'Reference / Notes')),
            ],
          ),
          actions: <Widget>[
            TextButton(onPressed: busy ? null : () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: _lpnGreen, foregroundColor: Colors.white),
              onPressed: busy
                  ? null
                  : () async {
                      setDlg(() => busy = true);
                      try {
                        await _api.addServiceCredits(partnerId, double.tryParse(amtCtrl.text.trim()) ?? 0, notes: noteCtrl.text.trim());
                        if (ctx.mounted) Navigator.pop(ctx, true);
                        _snack('Service credits added to $companyName.');
                      } catch (e) {
                        setDlg(() => busy = false);
                        _snack(e.toString(), error: true);
                      }
                    },
              child: Text(busy ? 'Saving...' : 'Credit Partner'),
            ),
          ],
        ),
      ),
    );
    if (ok == true) await _loadAll();
  }

  Widget _kpi(String label, String value, IconData icon, {Color color = _lpnGreen}) {
    return SizedBox(
      width: 196,
      child: Card(
        elevation: 1,
        child: Padding(
          padding: const EdgeInsets.all(13),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Icon(icon, color: color, size: 19),
              const SizedBox(height: 6),
              Text(value, style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: color)),
              const SizedBox(height: 3),
              Text(label, style: const TextStyle(fontSize: 11.5, color: Colors.black54)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildOverviewTab() {
    final kpis = _overview['kpis'] as Map? ?? const <String, dynamic>{};
    final partners = (_overview['partners'] as List? ?? const <dynamic>[])
        .whereType<Map>()
        .map((m) => Map<String, dynamic>.from(m))
        .where((p) => _statusFilter == 'ALL' || p['status'] == _statusFilter)
        .toList();

    return ListView(
      padding: const EdgeInsets.all(16),
      children: <Widget>[
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: <Widget>[
            _kpi('Registered Partners', '${kpis['totalRegisteredPartners'] ?? 0}', Icons.business_outlined),
            _kpi('Active Partners', '${kpis['activePartners'] ?? 0}', Icons.verified_outlined),
            _kpi('Pending Applications', '${kpis['pendingApplications'] ?? 0}', Icons.hourglass_top_rounded, color: Colors.orange.shade800),
            _kpi('Suspended Partners', '${kpis['suspendedPartners'] ?? 0}', Icons.block, color: Colors.red.shade700),
            _kpi('Partners on Free Trial', '${kpis['partnersOnFreeTrial'] ?? 0}', Icons.card_giftcard_outlined),
            _kpi('Partner Branches', '${kpis['totalPartnerBranches'] ?? 0}', Icons.store_mall_directory_outlined),
            _kpi('Partner Riders', '${kpis['totalPartnerRiders'] ?? 0}', Icons.two_wheeler_outlined),
            _kpi('Partner Employees', '${kpis['totalPartnerEmployees'] ?? 0}', Icons.groups_outlined),
            _kpi('Partner Customers', '${kpis['totalPartnerCustomers'] ?? 0}', Icons.people_outline),
            _kpi('Total Partner Orders', '${kpis['totalDeliveryOrders'] ?? 0}', Icons.local_shipping_outlined),
            _kpi('Completed Deliveries', '${kpis['completedDeliveries'] ?? 0}', Icons.check_circle_outline),
            _kpi('Failed Deliveries', '${kpis['failedDeliveries'] ?? 0}', Icons.error_outline, color: Colors.red.shade700),
            _kpi('Platform Revenue', _naira(kpis['totalPlatformRevenue']), Icons.payments_outlined),
            _kpi('Credit Purchases', _naira(kpis['serviceCreditPurchases']), Icons.account_balance_wallet_outlined),
            _kpi('Outstanding Fees', _naira(kpis['outstandingPlatformFees']), Icons.receipt_long_outlined, color: Colors.orange.shade800),
          ],
        ),
        const SizedBox(height: 18),
        Row(
          children: <Widget>[
            const Expanded(child: Text('Logistics Partners Directory', style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold))),
            DropdownButton<String>(
              value: _statusFilter,
              items: const <String>['ALL', 'PENDING_REVIEW', 'ACTIVE', 'APPROVED', 'SUSPENDED', 'REJECTED']
                  .map((s) => DropdownMenuItem(value: s, child: Text(s)))
                  .toList(),
              onChanged: (v) => setState(() => _statusFilter = v ?? 'ALL'),
            ),
          ],
        ),
        const SizedBox(height: 8),
        if (partners.isEmpty)
          const Card(child: Padding(padding: EdgeInsets.all(20), child: Text('No logistics partners match the current filter.'))),
        for (final p in partners)
          Card(
            child: ListTile(
              title: Text('${p['companyName']} (${p['partnerId']}) — ${p['status']}'),
              subtitle: Text(
                '${p['state']} / ${p['lga']} • Owner: ${p['ownerFullName']} (${p['ownerPhone']}) • Credits: ${_naira(p['serviceCreditBalance'])} • Outstanding: ${_naira(p['outstandingPlatformFees'])}',
              ),
              trailing: Wrap(
                spacing: 6,
                children: <Widget>[
                  if (p['status'] == 'PENDING_REVIEW' || p['status'] == 'SUSPENDED')
                    ElevatedButton(
                      style: ElevatedButton.styleFrom(backgroundColor: _lpnGreen, foregroundColor: Colors.white),
                      onPressed: () async {
                        final isApprove = p['status'] == 'PENDING_REVIEW';
                        final res = await _api.updatePartnerStatus(
                          p['partnerId'].toString(),
                          'ACTIVE',
                          reason: 'Approved/Reactivated by Head Office',
                          generateTemporaryPassword: isApprove,
                        );
                        if (isApprove && res['temporaryPassword'] != null) {
                          await _showOneTimeCredentialsDialog(
                            title: 'Partner Approved — Temporary Login Credentials',
                            partnerId: p['partnerId'].toString(),
                            loginId: '${p['email'] ?? ''}',
                            tempPassword: '${res['temporaryPassword']}',
                          );
                        } else {
                          _snack('${p['companyName']} is now ACTIVE.');
                        }
                        await _loadAll();
                      },
                      child: Text(p['status'] == 'PENDING_REVIEW' ? 'Approve' : 'Reactivate'),
                    ),
                  OutlinedButton(
                    onPressed: () => _openResetPasswordDialog(p['partnerId'].toString(), p['companyName'].toString()),
                    child: const Text('Reset Password'),
                  ),
                  if (p['status'] == 'ACTIVE' || p['status'] == 'APPROVED')
                    OutlinedButton(
                      onPressed: () async {
                        await _api.updatePartnerStatus(p['partnerId'].toString(), 'SUSPENDED', reason: 'Suspended by Head Office');
                        _snack('${p['companyName']} suspended.');
                        await _loadAll();
                      },
                      child: const Text('Suspend'),
                    ),
                  OutlinedButton(
                    onPressed: () => _openAddCreditsDialog(p['partnerId'].toString(), p['companyName'].toString()),
                    child: const Text('Add Credits'),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildRankingsTab() {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: <Widget>[
        Row(
          children: <Widget>[
            const Expanded(child: Text('Verified Partner Performance Rankings', style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold))),
            DropdownButton<String>(
              value: _rankingPeriod,
              items: const <String>['daily', 'weekly', 'monthly', 'yearly']
                  .map((p) => DropdownMenuItem(value: p, child: Text(p.toUpperCase())))
                  .toList(),
              onChanged: (v) async {
                if (v == null) return;
                setState(() => _rankingPeriod = v);
                await _loadAll();
              },
            ),
          ],
        ),
        const SizedBox(height: 10),
        if (_rankings.isEmpty)
          const Card(child: Padding(padding: EdgeInsets.all(20), child: Text('No verified partner delivery records yet for this period.'))),
        for (int i = 0; i < _rankings.length; i++)
          Card(
            child: ListTile(
              leading: CircleAvatar(backgroundColor: _lpnGreen, foregroundColor: Colors.white, child: Text('#${i + 1}')),
              title: Text('${_rankings[i]['companyName']} (${_rankings[i]['state']} / ${_rankings[i]['lga']})'),
              subtitle: Text(
                'Completed: ${_rankings[i]['completedDeliveries']} • Success Rate: ${_rankings[i]['deliverySuccessRate']}% • Avg Time: ${_rankings[i]['averageCompletionMinutes']} mins • Complaints: ${_rankings[i]['customerComplaints']} • Platform Rev: ${_naira(_rankings[i]['platformRevenueContribution'])}',
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildComplaintsTab() {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: <Widget>[
        if (_complaints.isEmpty)
          const Card(child: Padding(padding: EdgeInsets.all(20), child: Text('No partner customer complaints or disputes logged.'))),
        for (final c in _complaints)
          Card(
            child: ListTile(
              title: Text('${c['complaintReference']} — ${c['category']} (${c['status']})'),
              subtitle: Text('Partner: ${c['partnerId']} • Customer: ${c['customerName']} • ${c['description']}'),
            ),
          ),
      ],
    );
  }

  Widget _buildSettingsTab() {
    final s = _overview['settings'] as Map? ?? const <String, dynamic>{};
    final bool pubOn = s['publicOnboardingEnabled'] == true;
    final bool interOn = s['interstateNetworkEnabled'] == true;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: <Widget>[
        Card(
          child: SwitchListTile(
            title: const Text('Public Partner Onboarding ("Become a Logistics Partner")'),
            subtitle: const Text('Disabled by default until Head Office completes legal review and opens public registration.'),
            value: pubOn,
            onChanged: (v) async {
              await _api.updateSettings(<String, dynamic>{'publicOnboardingEnabled': v});
              _snack('Public onboarding ${v ? 'ENABLED' : 'DISABLED'}.');
              await _loadAll();
            },
          ),
        ),
        Card(
          child: SwitchListTile(
            title: const Text('Interstate Partner Collaboration Network'),
            subtitle: const Text('Optional cross-partner handover module. Disabled by default until operational approval.'),
            value: interOn,
            onChanged: (v) async {
              await _api.updateSettings(<String, dynamic>{'interstateNetworkEnabled': v});
              _snack('Interstate Partner Network ${v ? 'ENABLED' : 'DISABLED'}.');
              await _loadAll();
            },
          ),
        ),
        Card(
          child: ListTile(
            title: const Text('Default Platform Billing Configuration'),
            subtitle: Text(
              'Model: ${s['defaultBillingModel'] ?? 'PAY_PER_DELIVERY'} • Fee: ${_naira(s['defaultPlatformFeeNgn'] ?? 50)} per completed delivery • Free Trial: ${s['defaultFreeTrialDays'] ?? 30} days',
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildAuditTab() {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: <Widget>[
        if (_audits.isEmpty)
          const Card(child: Padding(padding: EdgeInsets.all(20), child: Text('No audit entries yet.'))),
        for (final a in _audits.take(30))
          ListTile(
            dense: true,
            leading: const Icon(Icons.history, size: 16),
            title: Text('${a['action']} — ${a['summary']}'),
            subtitle: Text('${a['partnerId']} • ${a['actorName']} (${a['actorRole']})'),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: _lpnDark,
        foregroundColor: Colors.white,
        title: const Text('ServicePay Logistics Partner Network'),
        actions: <Widget>[
          TextButton.icon(
            style: TextButton.styleFrom(foregroundColor: Colors.white),
            onPressed: _openCreatePartnerDialog,
            icon: const Icon(Icons.add_business_outlined, size: 18),
            label: const Text('Create Partner'),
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
            Tab(text: 'Overview & Partners'),
            Tab(text: 'Performance Rankings'),
            Tab(text: 'Complaints & Disputes'),
            Tab(text: 'Billing & Feature Flags'),
            Tab(text: 'Audit Logs'),
          ],
        ),
      ),
      body: Column(
        children: <Widget>[
          if (_error.isNotEmpty)
            Container(
              width: double.infinity,
              color: Colors.red.shade50,
              padding: const EdgeInsets.all(10),
              child: Text(_error, style: TextStyle(color: Colors.red.shade900)),
            ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator(color: _lpnGreen))
                : TabBarView(
                    controller: _tabs,
                    children: <Widget>[
                      _buildOverviewTab(),
                      _buildRankingsTab(),
                      _buildComplaintsTab(),
                      _buildSettingsTab(),
                      _buildAuditTab(),
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}
