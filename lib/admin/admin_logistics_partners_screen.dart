import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'admin_logistics_partner_detail_screen.dart';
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
  final TextEditingController _searchCtrl = TextEditingController();

  bool _loading = true;
  String _error = '';
  String _rankingPeriod = 'monthly';
  String _stateFilter = 'ALL';
  String _lgaFilter = 'ALL';
  String _statusDropdownFilter = 'ALL';
  DateTimeRange? _regDateRange;

  Map<String, dynamic> _overview = <String, dynamic>{};
  List<Map<String, dynamic>> _rankings = <Map<String, dynamic>>[];
  List<Map<String, dynamic>> _complaints = <Map<String, dynamic>>[];
  List<Map<String, dynamic>> _audits = <Map<String, dynamic>>[];

  @override
  void initState() {
    super.initState();
    _api = widget.api ?? AdminLogisticsPartnersApi();
    _tabs = TabController(length: 9, vsync: this);
    _loadAll();
  }

  @override
  void dispose() {
    _tabs.dispose();
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadAll() async {
    setState(() {
      _loading = true;
      _error = '';
    });
    try {
      final res = await Future.wait<dynamic>(<Future<dynamic>>[
        _api.getOverview(
          q: _searchCtrl.text.trim(),
          status: _statusDropdownFilter == 'ALL' ? null : _statusDropdownFilter,
          state: _stateFilter == 'ALL' ? null : _stateFilter,
          lga: _lgaFilter == 'ALL' ? null : _lgaFilter,
          from: _regDateRange?.start.toIso8601String(),
          to: _regDateRange?.end.toIso8601String(),
        ),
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
    const upper = 'ABCDEFGHJKLMNPQRSTUVWXYZ';
    const lower = 'abcdefghijkmnopqrstuvwxyz';
    const digits = '23456789';
    const sym = '@#\$%&*!';
    final rnd = Random.secure();
    final chars = <String>[
      upper[rnd.nextInt(upper.length)],
      upper[rnd.nextInt(upper.length)],
      lower[rnd.nextInt(lower.length)],
      lower[rnd.nextInt(lower.length)],
      digits[rnd.nextInt(digits.length)],
      digits[rnd.nextInt(digits.length)],
      sym[rnd.nextInt(sym.length)],
      ...List<String>.generate(4, (_) => (upper + lower + digits)[rnd.nextInt(upper.length + lower.length + digits.length)]),
    ]..shuffle(rnd);
    return 'Sp@${chars.join()}';
  }

  Future<void> _showOneTimeCredentialsDialog({
    required String title,
    required String partnerId,
    required String loginId,
    required String tempPassword,
  }) async {
    final copyText =
        'ServicePay Logistics Partner Login\nPortal: https://servicepay.ng/partners\nPartner ID: $partnerId\nLogin: $loginId\nTemporary Password: $tempPassword\n(Must be changed on first login)';
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: SelectableText(
          '$copyText\n\nSave or share this temporary password securely with the verified partner owner now — it is hashed in the database and will not be shown again.',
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

  Future<void> _openFullDetails(Map<String, dynamic> partner) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => AdminLogisticsPartnerDetailScreen(
          partnerId: partner['partnerId'].toString(),
          api: _api,
          initialCompanyName: '${partner['companyName'] ?? ''}',
        ),
      ),
    );
    await _loadAll();
  }

  Future<void> _openApproveDialog(Map<String, dynamic> partner) async {
    final settings = _overview['settings'] as Map? ?? const <String, dynamic>{};
    final tempPassCtrl = TextEditingController();
    final confirmCtrl = TextEditingController();
    final trialCtrl = TextEditingController(text: '${settings['defaultFreeTrialDays'] ?? 30}');
    final feeCtrl = TextEditingController(text: '${settings['defaultPlatformFeeNgn'] ?? 50}');
    final expiryCtrl = TextEditingController(text: '24');
    final notesCtrl = TextEditingController();
    bool obscure = true;
    bool busy = false;
    Map<String, dynamic>? result;

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          title: const Text('Approve Logistics Partner Application'),
          content: SizedBox(
            width: 490,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  _dlgInfo('Company Name', '${partner['companyName'] ?? ''}'),
                  _dlgInfo('Owner Name', '${partner['ownerFullName'] ?? ''}'),
                  _dlgInfo('Login Email', '${partner['email'] ?? ''}'),
                  const Divider(height: 18),
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: TextField(
                          controller: tempPassCtrl,
                          obscureText: obscure,
                          decoration: InputDecoration(
                            labelText: 'Temporary Password *',
                            helperText: 'Min 8 chars: upper, lower, number, symbol',
                            suffixIcon: IconButton(
                              icon: Icon(obscure ? Icons.visibility : Icons.visibility_off),
                              onPressed: () => setDlg(() => obscure = !obscure),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      OutlinedButton.icon(
                        onPressed: () {
                          final g = _generateTempPassword();
                          setDlg(() {
                            tempPassCtrl.text = g;
                            confirmCtrl.text = g;
                          });
                        },
                        icon: const Icon(Icons.key, size: 16),
                        label: const Text('Generate'),
                      ),
                    ],
                  ),
                  TextField(
                    controller: confirmCtrl,
                    obscureText: obscure,
                    decoration: const InputDecoration(labelText: 'Confirm Temporary Password *'),
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: TextField(
                          controller: trialCtrl,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(labelText: 'Free Trial Duration (Days)'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextField(
                          controller: feeCtrl,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(labelText: 'Platform Fee (₦/delivery)'),
                        ),
                      ),
                    ],
                  ),
                  TextField(
                    controller: expiryCtrl,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'Temp Password Expiry (Hours, default 24)'),
                  ),
                  TextField(
                    controller: notesCtrl,
                    maxLines: 2,
                    decoration: const InputDecoration(labelText: 'Approval Notes'),
                  ),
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
                      if (tp.isEmpty || tp != confirmCtrl.text.trim()) {
                        _snack('Enter matching temporary passwords (or click Generate).', error: true);
                        return;
                      }
                      setDlg(() => busy = true);
                      try {
                        result = await _api.updatePartnerStatus(
                          partner['partnerId'].toString(),
                          'ACTIVE',
                          reason: notesCtrl.text.trim().isEmpty ? 'Approved by Head Office' : notesCtrl.text.trim(),
                          approvalNotes: notesCtrl.text.trim(),
                          temporaryPassword: tp,
                          tempPasswordExpiryHours: int.tryParse(expiryCtrl.text.trim()) ?? 24,
                          freeTrialDays: int.tryParse(trialCtrl.text.trim()) ?? 30,
                          platformFeeNgn: double.tryParse(feeCtrl.text.trim()) ?? 50,
                        );
                        if (ctx.mounted) Navigator.pop(ctx, true);
                      } catch (e) {
                        setDlg(() => busy = false);
                        _snack(e.toString().replaceFirst('Exception: ', ''), error: true);
                      }
                    },
              child: Text(busy ? 'Approving...' : 'Approve & Activate'),
            ),
          ],
        ),
      ),
    );

    if (ok == true && result != null) {
      await _showOneTimeCredentialsDialog(
        title: 'Partner Approved — Temporary Login Credentials',
        partnerId: partner['partnerId'].toString(),
        loginId: '${partner['email'] ?? ''}',
        tempPassword: '${result!['temporaryPassword'] ?? ''}',
      );
      await _loadAll();
    }
  }

  Widget _dlgInfo(String label, String val) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Row(
          children: <Widget>[
            SizedBox(width: 120, child: Text(label, style: const TextStyle(fontSize: 12, color: Colors.black54, fontWeight: FontWeight.w600))),
            Expanded(child: Text(val.isEmpty ? 'Not Provided' : val, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600))),
          ],
        ),
      );

  Future<void> _openReasonDialog({
    required String title,
    required String label,
    required String actionLabel,
    required Future<void> Function(String reason) onConfirm,
    Color color = _lpnGreen,
  }) async {
    final ctrl = TextEditingController();
    bool busy = false;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          title: Text(title),
          content: TextField(controller: ctrl, maxLines: 3, decoration: InputDecoration(labelText: label)),
          actions: <Widget>[
            TextButton(onPressed: busy ? null : () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: color, foregroundColor: Colors.white),
              onPressed: busy
                  ? null
                  : () async {
                      if (ctrl.text.trim().isEmpty) {
                        _snack('Please enter a reason.', error: true);
                        return;
                      }
                      setDlg(() => busy = true);
                      try {
                        await onConfirm(ctrl.text.trim());
                        if (ctx.mounted) Navigator.pop(ctx, true);
                      } catch (e) {
                        setDlg(() => busy = false);
                        _snack(e.toString().replaceFirst('Exception: ', ''), error: true);
                      }
                    },
              child: Text(busy ? 'Processing...' : actionLabel),
            ),
          ],
        ),
      ),
    );
    if (ok == true) await _loadAll();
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
                            labelText: 'Temporary Password *',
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
                          });
                        },
                        child: const Text('Auto-Generate'),
                      ),
                    ],
                  ),
                  TextField(controller: confirmPassCtrl, obscureText: obscure, decoration: const InputDecoration(labelText: 'Confirm Temporary Password *')),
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
                        _snack(e.toString().replaceFirst('Exception: ', ''), error: true);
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
    final passCtrl = TextEditingController();
    final confirmCtrl = TextEditingController();
    final expiryCtrl = TextEditingController(text: '24');
    final reasonCtrl = TextEditingController(text: 'Temporary password reset by Head Office');
    bool obscure = true;
    bool busy = false;
    Map<String, dynamic>? resetRes;

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          title: Text('Reset Temporary Password — $companyName'),
          content: SizedBox(
            width: 460,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  const Text(
                    'All active sessions will be revoked immediately and the partner will be required to change this temporary password on first login.',
                    style: TextStyle(fontSize: 12, color: Colors.black54),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: TextField(
                          controller: passCtrl,
                          obscureText: obscure,
                          decoration: InputDecoration(
                            labelText: 'New Temporary Password *',
                            suffixIcon: IconButton(
                              icon: Icon(obscure ? Icons.visibility : Icons.visibility_off),
                              onPressed: () => setDlg(() => obscure = !obscure),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      OutlinedButton.icon(
                        onPressed: () {
                          final g = _generateTempPassword();
                          setDlg(() {
                            passCtrl.text = g;
                            confirmCtrl.text = g;
                          });
                        },
                        icon: const Icon(Icons.key, size: 16),
                        label: const Text('Generate'),
                      ),
                    ],
                  ),
                  TextField(controller: confirmCtrl, obscureText: obscure, decoration: const InputDecoration(labelText: 'Confirm Temporary Password *')),
                  TextField(controller: expiryCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Expiry (Hours, default 24)')),
                  TextField(controller: reasonCtrl, decoration: const InputDecoration(labelText: 'Audit Reason *')),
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
                      if (passCtrl.text.trim().isEmpty || passCtrl.text.trim() != confirmCtrl.text.trim()) {
                        _snack('Passwords must match (or click Generate).', error: true);
                        return;
                      }
                      setDlg(() => busy = true);
                      try {
                        resetRes = await _api.resetPartnerPassword(
                          partnerId,
                          temporaryPassword: passCtrl.text.trim(),
                          tempPasswordExpiryHours: int.tryParse(expiryCtrl.text.trim()) ?? 24,
                          reason: reasonCtrl.text.trim(),
                        );
                        if (ctx.mounted) Navigator.pop(ctx, true);
                      } catch (e) {
                        setDlg(() => busy = false);
                        _snack(e.toString().replaceFirst('Exception: ', ''), error: true);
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
        title: 'Password Reset Complete (Shown Once)',
        partnerId: partnerId,
        loginId: '${resetRes!['loginIdentifier'] ?? resetRes!['email'] ?? ''}',
        tempPassword: '${resetRes!['temporaryPassword'] ?? ''}',
      );
      await _loadAll();
    }
  }

  Widget _kpi(String label, String value, IconData icon, {Color color = _lpnGreen}) {
    return SizedBox(
      width: 178,
      child: Card(
        elevation: 1,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Icon(icon, color: color, size: 18),
              const SizedBox(height: 5),
              Text(value, style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.w800, color: color)),
              const SizedBox(height: 2),
              Text(label, style: const TextStyle(fontSize: 11, color: Colors.black54)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildKpiHeader() {
    final kpis = _overview['kpis'] as Map? ?? const <String, dynamic>{};
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: <Widget>[
        _kpi('Total Partners', '${kpis['totalRegisteredPartners'] ?? 0}', Icons.business_outlined),
        _kpi('Pending Applications', '${kpis['pendingApplications'] ?? 0}', Icons.hourglass_top_rounded, color: Colors.orange.shade800),
        _kpi('Approved Partners', '${kpis['approvedPartners'] ?? 0}', Icons.verified_outlined),
        _kpi('Active Partners', '${kpis['activePartners'] ?? 0}', Icons.check_circle_outline, color: Colors.green.shade800),
        _kpi('Suspended Partners', '${kpis['suspendedPartners'] ?? 0}', Icons.block, color: Colors.red.shade700),
        _kpi('Rejected Applications', '${kpis['rejectedApplications'] ?? 0}', Icons.cancel_outlined, color: Colors.red.shade900),
        _kpi('Total Partner Branches', '${kpis['totalPartnerBranches'] ?? 0}', Icons.store_mall_directory_outlined),
        _kpi('Total Partner Riders', '${kpis['totalPartnerRiders'] ?? 0}', Icons.two_wheeler_outlined),
        _kpi('Total Deliveries', '${kpis['totalDeliveryOrders'] ?? 0}', Icons.local_shipping_outlined),
        _kpi('Platform Revenue', _naira(kpis['totalPlatformRevenue']), Icons.payments_outlined),
        _kpi('Outstanding Platform Fees', _naira(kpis['outstandingPlatformFees']), Icons.receipt_long_outlined, color: Colors.orange.shade800),
      ],
    );
  }

  Widget _buildSearchAndFilters({bool showStatusDropdown = true}) {
    final states = <String>['ALL', ...(_overview['availableStates'] as List? ?? const <dynamic>[]).map((e) => '$e')];
    final lgas = <String>['ALL', ...(_overview['availableLgas'] as List? ?? const <dynamic>[]).map((e) => '$e')];
    if (!states.contains(_stateFilter)) _stateFilter = 'ALL';
    if (!lgas.contains(_lgaFilter)) _lgaFilter = 'ALL';

    return Card(
      margin: const EdgeInsets.only(top: 14, bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Wrap(
          spacing: 10,
          runSpacing: 10,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: <Widget>[
            SizedBox(
              width: 310,
              child: TextField(
                controller: _searchCtrl,
                decoration: InputDecoration(
                  isDense: true,
                  prefixIcon: const Icon(Icons.search, size: 18),
                  hintText: 'Search company, owner, email, phone, Partner ID, CAC...',
                  border: const OutlineInputBorder(),
                  suffixIcon: _searchCtrl.text.isNotEmpty
                      ? IconButton(
                          icon: const Icon(Icons.clear, size: 16),
                          onPressed: () {
                            _searchCtrl.clear();
                            _loadAll();
                          },
                        )
                      : null,
                ),
                onSubmitted: (_) => _loadAll(),
              ),
            ),
            DropdownButton<String>(
              value: _stateFilter,
              items: states.map((s) => DropdownMenuItem(value: s, child: Text(s == 'ALL' ? 'All States' : s))).toList(),
              onChanged: (v) {
                setState(() => _stateFilter = v ?? 'ALL');
                _loadAll();
              },
            ),
            DropdownButton<String>(
              value: _lgaFilter,
              items: lgas.map((l) => DropdownMenuItem(value: l, child: Text(l == 'ALL' ? 'All LGAs' : l))).toList(),
              onChanged: (v) {
                setState(() => _lgaFilter = v ?? 'ALL');
                _loadAll();
              },
            ),
            if (showStatusDropdown)
              DropdownButton<String>(
                value: _statusDropdownFilter,
                items: const <String>['ALL', 'PENDING_REVIEW', 'ACTIVE', 'APPROVED', 'SUSPENDED', 'REJECTED']
                    .map((s) => DropdownMenuItem(value: s, child: Text(s == 'ALL' ? 'All Statuses' : s)))
                    .toList(),
                onChanged: (v) {
                  setState(() => _statusDropdownFilter = v ?? 'ALL');
                  _loadAll();
                },
              ),
            OutlinedButton.icon(
              onPressed: () async {
                final picked = await showDateRangePicker(
                  context: context,
                  firstDate: DateTime(2024),
                  lastDate: DateTime.now().add(const Duration(days: 1)),
                  initialDateRange: _regDateRange,
                );
                if (picked != null) {
                  setState(() => _regDateRange = picked);
                  await _loadAll();
                }
              },
              icon: const Icon(Icons.date_range, size: 16),
              label: Text(_regDateRange == null
                  ? 'Registration Date'
                  : '${_regDateRange!.start.toString().substring(0, 10)} → ${_regDateRange!.end.toString().substring(0, 10)}'),
            ),
            if (_regDateRange != null)
              TextButton(
                onPressed: () {
                  setState(() => _regDateRange = null);
                  _loadAll();
                },
                child: const Text('Clear Date'),
              ),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(backgroundColor: _lpnGreen, foregroundColor: Colors.white),
              onPressed: _loadAll,
              icon: const Icon(Icons.filter_alt, size: 16),
              label: const Text('Apply'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPartnerDirectoryTab({required String tabMode, bool showKpis = false}) {
    final all = (_overview['partners'] as List? ?? const <dynamic>[])
        .whereType<Map>()
        .map((m) => Map<String, dynamic>.from(m))
        .toList();

    final partners = all.where((p) {
      final st = '${p['status'] ?? ''}'.toUpperCase();
      if (tabMode == 'PENDING') return st == 'PENDING_REVIEW';
      if (tabMode == 'APPROVED') return st == 'ACTIVE' || st == 'APPROVED';
      if (tabMode == 'SUSPENDED') return st == 'SUSPENDED';
      if (tabMode == 'REJECTED') return st == 'REJECTED';
      return true;
    }).toList();

    return ListView(
      padding: const EdgeInsets.all(16),
      children: <Widget>[
        if (showKpis) _buildKpiHeader(),
        _buildSearchAndFilters(showStatusDropdown: tabMode == 'ALL'),
        if (partners.isEmpty)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Text('No logistics partners found in this view (${tabMode.toLowerCase()}).'),
            ),
          ),
        for (final p in partners) _buildPartnerCard(p),
      ],
    );
  }

  Widget _buildPartnerCard(Map<String, dynamic> p) {
    final st = '${p['status'] ?? ''}'.toUpperCase();
    final isPending = st == 'PENDING_REVIEW';
    final isApproved = st == 'ACTIVE' || st == 'APPROVED';
    final docs = p['registrationDocuments'] as List? ?? const <dynamic>[];
    final cac = '${p['cacRegistrationNumber'] ?? ''}'.trim();

    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      elevation: 1,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    '${p['companyName']} (${p['partnerId']})',
                    style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
                  ),
                ),
                Chip(
                  label: Text(st, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Colors.white)),
                  backgroundColor: isApproved
                      ? _lpnGreen
                      : isPending
                          ? Colors.orange.shade800
                          : Colors.red.shade700,
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              'Owner: ${p['ownerFullName']} • Email: ${p['email']} • Phone: ${p['ownerPhone']} • CAC: ${cac.isEmpty ? 'Not Provided' : cac}',
              style: const TextStyle(fontSize: 12.5, color: Colors.black87),
            ),
            const SizedBox(height: 2),
            Text(
              'Location: ${p['state']} / ${p['lga']} • Docs: ${docs.length} • Credits: ${_naira(p['serviceCreditBalance'])} • Outstanding Fees: ${_naira(p['outstandingPlatformFees'])}',
              style: const TextStyle(fontSize: 12, color: Colors.black54),
            ),
            if (p['additionalInfoRequested'] == true)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  'Additional Info Requested: ${p['additionalInfoRequestNote'] ?? ''}',
                  style: TextStyle(fontSize: 12, color: Colors.orange.shade900, fontWeight: FontWeight.w600),
                ),
              ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: <Widget>[
                OutlinedButton.icon(
                  onPressed: () => _openFullDetails(p),
                  icon: const Icon(Icons.visibility_outlined, size: 16),
                  label: const Text('View Full Details'),
                ),
                if (isPending) ...<Widget>[
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(backgroundColor: _lpnGreen, foregroundColor: Colors.white),
                    onPressed: () => _openApproveDialog(p),
                    icon: const Icon(Icons.check_circle_outline, size: 16),
                    label: const Text('Approve'),
                  ),
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(foregroundColor: Colors.red.shade700),
                    onPressed: () => _openReasonDialog(
                      title: 'Reject Application — ${p['companyName']}',
                      label: 'Rejection Reason *',
                      actionLabel: 'Reject Application',
                      color: Colors.red.shade700,
                      onConfirm: (reason) async {
                        await _api.updatePartnerStatus(p['partnerId'].toString(), 'REJECTED', reason: reason);
                        _snack('${p['companyName']} rejected.');
                      },
                    ),
                    icon: const Icon(Icons.cancel_outlined, size: 16),
                    label: const Text('Reject'),
                  ),
                  OutlinedButton.icon(
                    onPressed: () => _openReasonDialog(
                      title: 'Request Additional Information — ${p['companyName']}',
                      label: 'Details / Documents Needed *',
                      actionLabel: 'Send Request',
                      onConfirm: (note) async {
                        await _api.requestAdditionalInfo(p['partnerId'].toString(), note);
                        _snack('Additional info requested from ${p['companyName']}.');
                      },
                    ),
                    icon: const Icon(Icons.help_outline, size: 16),
                    label: const Text('Request Additional Info'),
                  ),
                ],
                if (isApproved) ...<Widget>[
                  OutlinedButton.icon(
                    onPressed: () => _openResetPasswordDialog(p['partnerId'].toString(), p['companyName'].toString()),
                    icon: const Icon(Icons.lock_reset, size: 16),
                    label: const Text('Reset Password'),
                  ),
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(foregroundColor: Colors.red.shade700),
                    onPressed: () => _openReasonDialog(
                      title: 'Suspend Partner — ${p['companyName']}',
                      label: 'Suspension Reason *',
                      actionLabel: 'Suspend',
                      color: Colors.red.shade700,
                      onConfirm: (reason) async {
                        await _api.updatePartnerStatus(p['partnerId'].toString(), 'SUSPENDED', reason: reason);
                        _snack('${p['companyName']} suspended.');
                      },
                    ),
                    icon: const Icon(Icons.block, size: 16),
                    label: const Text('Suspend'),
                  ),
                ],
                if (st == 'SUSPENDED' || st == 'REJECTED')
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(backgroundColor: _lpnGreen, foregroundColor: Colors.white),
                    onPressed: () => _openReasonDialog(
                      title: 'Reactivate Partner — ${p['companyName']}',
                      label: 'Reactivation Reason *',
                      actionLabel: 'Reactivate',
                      onConfirm: (reason) async {
                        await _api.updatePartnerStatus(p['partnerId'].toString(), 'ACTIVE', reason: reason);
                        _snack('${p['companyName']} reactivated.');
                      },
                    ),
                    icon: const Icon(Icons.restart_alt, size: 16),
                    label: const Text('Reactivate'),
                  ),
              ],
            ),
          ],
        ),
      ),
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
            subtitle: const Text('Public applications always enter Pending Approval and require Head Office review.'),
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
            subtitle: const Text('Optional cross-partner handover network.'),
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
        for (final a in _audits.take(50))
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
    final kpis = _overview['kpis'] as Map? ?? const <String, dynamic>{};
    final pendingCount = int.tryParse('${kpis['pendingApplications'] ?? 0}') ?? 0;

    return Scaffold(
      appBar: AppBar(
        backgroundColor: _lpnDark,
        foregroundColor: Colors.white,
        title: const Text('ServicePay Logistics Partners Control Center'),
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
          tabs: <Tab>[
            const Tab(text: 'All Partners'),
            Tab(text: pendingCount > 0 ? 'Pending Approval ($pendingCount)' : 'Pending Approval'),
            const Tab(text: 'Approved Partners'),
            const Tab(text: 'Suspended Partners'),
            const Tab(text: 'Rejected Applications'),
            const Tab(text: 'Performance Rankings'),
            const Tab(text: 'Complaints'),
            const Tab(text: 'Settings & Billing'),
            const Tab(text: 'Audit Logs'),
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
                      _buildPartnerDirectoryTab(tabMode: 'ALL', showKpis: true),
                      _buildPartnerDirectoryTab(tabMode: 'PENDING'),
                      _buildPartnerDirectoryTab(tabMode: 'APPROVED'),
                      _buildPartnerDirectoryTab(tabMode: 'SUSPENDED'),
                      _buildPartnerDirectoryTab(tabMode: 'REJECTED'),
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
