import '../printing/record_print.dart';
import 'dart:convert';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'admin_logistics_partners_api.dart';

const Color _lpnGreen = Color(0xFF0B6E4F);
const Color _lpnDark = Color(0xFF073B2A);

class AdminLogisticsPartnerDetailScreen extends StatefulWidget {
  const AdminLogisticsPartnerDetailScreen({
    super.key,
    required this.partnerId,
    required this.api,
    this.initialCompanyName = '',
  });

  final String partnerId;
  final AdminLogisticsPartnersApi api;
  final String initialCompanyName;

  @override
  State<AdminLogisticsPartnerDetailScreen> createState() => _AdminLogisticsPartnerDetailScreenState();
}

class _AdminLogisticsPartnerDetailScreenState extends State<AdminLogisticsPartnerDetailScreen> {
  bool _loading = true;
  String _error = '';
  String _period = 'all';
  DateTime? _customFrom;
  DateTime? _customTo;
  Map<String, dynamic> _data = <String, dynamic>{};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = '';
    });
    try {
      final res = await widget.api.getPartnerFullDetails(
        widget.partnerId,
        period: _period,
        from: _period == 'custom' && _customFrom != null ? _customFrom!.toIso8601String() : null,
        to: _period == 'custom' && _customTo != null ? _customTo!.toIso8601String() : null,
      );
      if (!mounted) return;
      setState(() {
        _data = res;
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

  String _val(dynamic v) {
    final s = '${v ?? ''}'.trim();
    return s.isEmpty || s == 'null' ? 'Not Provided' : s;
  }

  String _date(dynamic v) {
    if (v == null || '$v'.trim().isEmpty) return 'Not Provided';
    final dt = DateTime.tryParse('$v');
    if (dt == null) return '$v';
    final l = dt.toLocal();
    return '${l.year}-${l.month.toString().padLeft(2, '0')}-${l.day.toString().padLeft(2, '0')} ${l.hour.toString().padLeft(2, '0')}:${l.minute.toString().padLeft(2, '0')}';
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
    String? expiresAt,
  }) async {
    final copyText =
        'ServicePay Logistics Partner Login\nPortal: https://servicepay.ng/partners\nPartner ID: $partnerId\nLogin: $loginId\nTemporary Password: $tempPassword\n${expiresAt != null ? 'Expires: ${_date(expiresAt)}\n' : ''}(Must be changed on first login)';
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: SelectableText(
          '$copyText\n\nDeliver these credentials securely to the verified partner owner. This temporary password is hashed in the database and will NOT be shown again.',
        ),
        actions: <Widget>[
          TextButton.icon(
            onPressed: () {
              Clipboard.setData(ClipboardData(text: copyText));
              _snack('Temporary login details copied.');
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

  Future<void> _openApproveDialog(Map<String, dynamic> partner) async {
    final billing = _data['billing'] as Map? ?? const <String, dynamic>{};
    final tempPassCtrl = TextEditingController();
    final confirmCtrl = TextEditingController();
    final trialCtrl = TextEditingController(text: '${billing['freeTrialDays'] ?? 30}');
    final feeCtrl = TextEditingController(text: '${billing['platformFeeNgn'] ?? 50}');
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
            width: 480,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  _readonlyRow('Company Name', _val(partner['companyName'])),
                  _readonlyRow('Owner Name', _val(partner['ownerFullName'])),
                  _readonlyRow('Login Email', _val(partner['email'])),
                  const Divider(height: 20),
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
                  const SizedBox(height: 8),
                  TextField(
                    controller: confirmCtrl,
                    obscureText: obscure,
                    decoration: const InputDecoration(labelText: 'Confirm Temporary Password *'),
                  ),
                  const SizedBox(height: 8),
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
                  const SizedBox(height: 8),
                  TextField(
                    controller: expiryCtrl,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'Temp Password Expiry (Hours, default 24)'),
                  ),
                  const SizedBox(height: 8),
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
                        _snack('Please enter matching temporary passwords (or click Generate).', error: true);
                        return;
                      }
                      setDlg(() => busy = true);
                      try {
                        result = await widget.api.updatePartnerStatus(
                          widget.partnerId,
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
              child: Text(busy ? 'Approving...' : 'Approve & Activate Partner'),
            ),
          ],
        ),
      ),
    );

    if (ok == true && result != null) {
      await _showOneTimeCredentialsDialog(
        title: 'Partner Approved — One-Time Temporary Credentials',
        partnerId: widget.partnerId,
        loginId: _val(partner['email']),
        tempPassword: '${result!['temporaryPassword'] ?? ''}',
        expiresAt: result!['tempPasswordExpiresAt']?.toString(),
      );
      await _load();
    }
  }

  Future<void> _openResetPasswordDialog(Map<String, dynamic> partner) async {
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
          title: Text('Temporary Password Management — ${_val(partner['companyName'])}'),
          content: SizedBox(
            width: 460,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  const Text(
                    'All active partner sessions will be revoked immediately and the partner will be forced to choose a new permanent password on first login.',
                    style: TextStyle(fontSize: 12, color: Colors.black54),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: TextField(
                          controller: passCtrl,
                          obscureText: obscure,
                          decoration: InputDecoration(
                            labelText: 'New Temporary Password *',
                            helperText: 'Strong: upper, lower, number, symbol',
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
                        icon: const Icon(Icons.auto_awesome, size: 16),
                        label: const Text('Generate'),
                      ),
                    ],
                  ),
                  TextField(
                    controller: confirmCtrl,
                    obscureText: obscure,
                    decoration: const InputDecoration(labelText: 'Confirm Temporary Password *'),
                  ),
                  TextField(
                    controller: expiryCtrl,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'Expiry Period (Hours, default 24)'),
                  ),
                  TextField(
                    controller: reasonCtrl,
                    decoration: const InputDecoration(labelText: 'Audit Reason *'),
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
                      final tp = passCtrl.text.trim();
                      if (tp.isEmpty || tp != confirmCtrl.text.trim()) {
                        _snack('Passwords must match (or click Generate).', error: true);
                        return;
                      }
                      setDlg(() => busy = true);
                      try {
                        resetRes = await widget.api.resetPartnerPassword(
                          widget.partnerId,
                          temporaryPassword: tp,
                          tempPasswordExpiryHours: int.tryParse(expiryCtrl.text.trim()) ?? 24,
                          reason: reasonCtrl.text.trim(),
                        );
                        if (ctx.mounted) Navigator.pop(ctx, true);
                      } catch (e) {
                        setDlg(() => busy = false);
                        _snack(e.toString().replaceFirst('Exception: ', ''), error: true);
                      }
                    },
              child: Text(busy ? 'Resetting...' : 'Set Temporary Password'),
            ),
          ],
        ),
      ),
    );

    if (ok == true && resetRes != null) {
      await _showOneTimeCredentialsDialog(
        title: 'Temporary Password Issued (Shown Once)',
        partnerId: widget.partnerId,
        loginId: '${resetRes!['loginIdentifier'] ?? resetRes!['email'] ?? ''}',
        tempPassword: '${resetRes!['temporaryPassword'] ?? ''}',
        expiresAt: resetRes!['tempPasswordExpiresAt']?.toString(),
      );
      await _load();
    }
  }

  Future<void> _openReasonActionDialog({
    required String title,
    required String label,
    required String buttonText,
    required Future<void> Function(String reason) onSubmit,
    Color buttonColor = _lpnGreen,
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
              style: ElevatedButton.styleFrom(backgroundColor: buttonColor, foregroundColor: Colors.white),
              onPressed: busy
                  ? null
                  : () async {
                      if (ctrl.text.trim().isEmpty) {
                        _snack('Please enter a reason/note.', error: true);
                        return;
                      }
                      setDlg(() => busy = true);
                      try {
                        await onSubmit(ctrl.text.trim());
                        if (ctx.mounted) Navigator.pop(ctx, true);
                      } catch (e) {
                        setDlg(() => busy = false);
                        _snack(e.toString().replaceFirst('Exception: ', ''), error: true);
                      }
                    },
              child: Text(busy ? 'Saving...' : buttonText),
            ),
          ],
        ),
      ),
    );
    if (ok == true) await _load();
  }

  Future<void> _openEditPartnerDialog(Map<String, dynamic> partner) async {
    final nameCtrl = TextEditingController(text: '${partner['companyName'] ?? ''}');
    final descCtrl = TextEditingController(text: '${partner['companyDescription'] ?? ''}');
    final cacCtrl = TextEditingController(text: '${partner['cacRegistrationNumber'] ?? ''}');
    final licCtrl = TextEditingController(text: '${partner['courierLicenceDetails'] ?? ''}');
    final ownerCtrl = TextEditingController(text: '${partner['ownerFullName'] ?? ''}');
    final phoneCtrl = TextEditingController(text: '${partner['ownerPhone'] ?? ''}');
    final supportCtrl = TextEditingController(text: '${partner['supportPhone'] ?? ''}');
    final idCtrl = TextEditingController(text: '${partner['ownerIdentificationInfo'] ?? ''}');
    final addrCtrl = TextEditingController(text: '${partner['officeAddress'] ?? ''}');
    final stateCtrl = TextEditingController(text: '${partner['state'] ?? ''}');
    final lgaCtrl = TextEditingController(text: '${partner['lga'] ?? ''}');
    bool busy = false;

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          title: const Text('Edit Partner Details'),
          content: SizedBox(
            width: 480,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  TextField(controller: nameCtrl, decoration: const InputDecoration(labelText: 'Company Name')),
                  TextField(controller: descCtrl, maxLines: 2, decoration: const InputDecoration(labelText: 'Company Description')),
                  TextField(controller: cacCtrl, decoration: const InputDecoration(labelText: 'CAC Registration Number')),
                  TextField(controller: licCtrl, decoration: const InputDecoration(labelText: 'Courier / Logistics Licence')),
                  TextField(controller: ownerCtrl, decoration: const InputDecoration(labelText: 'Owner Full Name')),
                  TextField(controller: phoneCtrl, decoration: const InputDecoration(labelText: 'Owner Phone')),
                  TextField(controller: supportCtrl, decoration: const InputDecoration(labelText: 'Business Support Phone')),
                  TextField(controller: idCtrl, decoration: const InputDecoration(labelText: 'Owner Identification Information')),
                  TextField(controller: addrCtrl, decoration: const InputDecoration(labelText: 'Office Address')),
                  TextField(controller: stateCtrl, decoration: const InputDecoration(labelText: 'State')),
                  TextField(controller: lgaCtrl, decoration: const InputDecoration(labelText: 'LGA')),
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
                      setDlg(() => busy = true);
                      try {
                        await widget.api.editPartnerDetails(widget.partnerId, <String, dynamic>{
                          'companyName': nameCtrl.text.trim(),
                          'companyDescription': descCtrl.text.trim(),
                          'cacRegistrationNumber': cacCtrl.text.trim(),
                          'courierLicenceDetails': licCtrl.text.trim(),
                          'ownerFullName': ownerCtrl.text.trim(),
                          'ownerPhone': phoneCtrl.text.trim(),
                          'supportPhone': supportCtrl.text.trim(),
                          'ownerIdentificationInfo': idCtrl.text.trim(),
                          'officeAddress': addrCtrl.text.trim(),
                          'state': stateCtrl.text.trim(),
                          'lga': lgaCtrl.text.trim(),
                        });
                        if (ctx.mounted) Navigator.pop(ctx, true);
                        _snack('Partner details updated.');
                      } catch (e) {
                        setDlg(() => busy = false);
                        _snack(e.toString().replaceFirst('Exception: ', ''), error: true);
                      }
                    },
              child: Text(busy ? 'Saving...' : 'Save Changes'),
            ),
          ],
        ),
      ),
    );
    if (ok == true) await _load();
  }

  Future<void> _openBillingOrTrialDialog({required bool trialOnly}) async {
    final billing = _data['billing'] as Map? ?? const <String, dynamic>{};
    final feeCtrl = TextEditingController(text: '${billing['platformFeeNgn'] ?? 50}');
    final trialCtrl = TextEditingController(text: '${billing['freeTrialDays'] ?? 30}');
    String model = '${billing['billingModel'] ?? 'PAY_PER_DELIVERY'}';
    bool busy = false;

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          title: Text(trialOnly ? 'Manage Free Trial' : 'Manage Partner Billing Configuration'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              if (!trialOnly) ...<Widget>[
                DropdownButtonFormField<String>(
                  // ignore: deprecated_member_use
                  value: model,
                  decoration: const InputDecoration(labelText: 'Billing Model'),
                  items: const <String>['PAY_PER_DELIVERY', 'MONTHLY_SUBSCRIPTION', 'PERCENTAGE_FEE', 'FREE_TRIAL', 'CUSTOM_ENTERPRISE']
                      .map((m) => DropdownMenuItem(value: m, child: Text(m)))
                      .toList(),
                  onChanged: (v) => setDlg(() => model = v ?? model),
                ),
                TextField(
                  controller: feeCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Platform Fee per Completed Delivery (₦)'),
                ),
              ],
              TextField(
                controller: trialCtrl,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Free Trial Duration (Days)'),
              ),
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
                        final days = int.tryParse(trialCtrl.text.trim()) ?? 30;
                        if (trialOnly) {
                          await widget.api.editPartnerDetails(widget.partnerId, <String, dynamic>{'freeTrialDays': days, 'reason': 'Free trial updated by Head Office'});
                        } else {
                          await widget.api.updateBilling(widget.partnerId, <String, dynamic>{
                            'billingModel': model,
                            'platformFeeNgn': double.tryParse(feeCtrl.text.trim()) ?? 50,
                            'freeTrialDays': days,
                          });
                          await widget.api.editPartnerDetails(widget.partnerId, <String, dynamic>{'freeTrialDays': days, 'reason': 'Billing & free trial updated'});
                        }
                        if (ctx.mounted) Navigator.pop(ctx, true);
                        _snack(trialOnly ? 'Free trial updated.' : 'Billing configuration updated.');
                      } catch (e) {
                        setDlg(() => busy = false);
                        _snack(e.toString().replaceFirst('Exception: ', ''), error: true);
                      }
                    },
              child: Text(busy ? 'Saving...' : 'Save'),
            ),
          ],
        ),
      ),
    );
    if (ok == true) await _load();
  }

  Future<void> _openSendNotificationDialog() async {
    final titleCtrl = TextEditingController();
    final msgCtrl = TextEditingController();
    bool busy = false;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          title: const Text('Send Notification to Partner'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              TextField(controller: titleCtrl, decoration: const InputDecoration(labelText: 'Title *')),
              TextField(controller: msgCtrl, maxLines: 3, decoration: const InputDecoration(labelText: 'Message *')),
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
                        await widget.api.sendPartnerNotification(
                          widget.partnerId,
                          title: titleCtrl.text.trim(),
                          message: msgCtrl.text.trim(),
                        );
                        if (ctx.mounted) Navigator.pop(ctx, true);
                        _snack('Notification sent to partner.');
                      } catch (e) {
                        setDlg(() => busy = false);
                        _snack(e.toString().replaceFirst('Exception: ', ''), error: true);
                      }
                    },
              child: Text(busy ? 'Sending...' : 'Send Notification'),
            ),
          ],
        ),
      ),
    );
    if (ok == true) await _load();
  }

  Future<void> _previewPrivateDocument(Map<String, dynamic> doc) async {
    final idx = int.tryParse('${doc['index'] ?? 0}') ?? 0;
    try {
      final fetched = await widget.api.fetchPartnerDocument(widget.partnerId, idx);
      if (!mounted) return;
      final isImage = fetched.contentType.toLowerCase().startsWith('image/');
      final isText = fetched.contentType.toLowerCase().startsWith('text/') || fetched.contentType.toLowerCase().contains('json');
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text('${doc['docType'] ?? 'DOCUMENT'} — ${doc['fileName'] ?? 'file'}'),
          content: SizedBox(
            width: 520,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text('Content-Type: ${fetched.contentType} • Size: ${fetched.bytes.length} bytes', style: const TextStyle(fontSize: 12, color: Colors.black54)),
                  const SizedBox(height: 12),
                  if (isImage)
                    Image.memory(fetched.bytes, fit: BoxFit.contain)
                  else if (isText)
                    SelectableText(utf8.decode(fetched.bytes, allowMalformed: true))
                  else
                    const Text('Private binary document retrieved securely via Head Office authenticated endpoint. Use Copy Base64 or verify PDF/file metadata below.'),
                ],
              ),
            ),
          ),
          actions: <Widget>[
            TextButton.icon(
              onPressed: () {
                Clipboard.setData(ClipboardData(text: base64Encode(fetched.bytes)));
                _snack('Authenticated document bytes copied (Base64).');
              },
              icon: const Icon(Icons.download, size: 16),
              label: const Text('Download / Copy'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: _lpnGreen, foregroundColor: Colors.white),
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Close'),
            ),
          ],
        ),
      );
    } catch (e) {
      _snack(e.toString().replaceFirst('Exception: ', ''), error: true);
    }
  }

  void _showSimpleListModal(String title, List<Map<String, dynamic>> items, String Function(Map<String, dynamic>) line1, String Function(Map<String, dynamic>) line2, {String? printScope}) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('$title (${items.length})'),
        content: SizedBox(
          width: 540,
          height: 400,
          child: items.isEmpty
              ? const Center(child: Text('No records found for the selected filter.'))
              : ListView.separated(
                  itemCount: items.length,
                  separatorBuilder: (_, __) => const Divider(height: 1),
                  itemBuilder: (_, i) => ListTile(
                    dense: true,
                    title: Text(line1(items[i]), style: const TextStyle(fontWeight: FontWeight.w600)),
                    subtitle: Text(line2(items[i])),
                    trailing: printScope == null
                        ? null
                        : IconButton(
                            tooltip: 'Print receipt, waybill or label',
                            icon: const Icon(Icons.print_outlined),
                            onPressed: () => showRecordPrint(context, scope: printScope, id: '${items[i]['_id'] ?? ''}', tracking: '${items[i]['trackingNumber'] ?? ''}'),
                          ),
                  ),
                ),
        ),
        actions: <Widget>[
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Close')),
        ],
      ),
    );
  }

  Widget _readonlyRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          SizedBox(width: 190, child: Text(label, style: const TextStyle(fontSize: 12.5, color: Colors.black54, fontWeight: FontWeight.w600))),
          Expanded(child: SelectableText(value, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500))),
        ],
      ),
    );
  }

  Widget _sectionCard(String title, IconData icon, List<Widget> children, {Color? accent}) {
    return Card(
      margin: const EdgeInsets.only(bottom: 14),
      elevation: 1,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                Icon(icon, color: accent ?? _lpnGreen, size: 20),
                const SizedBox(width: 8),
                Text(title, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: accent ?? _lpnDark)),
              ],
            ),
            const Divider(height: 18),
            ...children,
          ],
        ),
      ),
    );
  }

  Widget _metricPill(String label, String value, {Color color = _lpnGreen}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withValues(alpha: 0.25)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Text(value, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: color)),
          Text(label, style: const TextStyle(fontSize: 11, color: Colors.black54)),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final partner = _data['partner'] as Map<String, dynamic>? ?? <String, dynamic>{};
    final ownerAcc = _data['ownerAccount'] as Map<String, dynamic>?;
    final billing = _data['billing'] as Map<String, dynamic>? ?? <String, dynamic>{};
    final trial = _data['freeTrialStatus'] as Map<String, dynamic>? ?? <String, dynamic>{};
    final op = _data['operational'] as Map<String, dynamic>? ?? <String, dynamic>{};
    final fin = _data['financial'] as Map<String, dynamic>? ?? <String, dynamic>{};
    final add = _data['additional'] as Map<String, dynamic>? ?? <String, dynamic>{};

    final status = '${partner['status'] ?? ''}'.toUpperCase();
    final isApprovedOrActive = status == 'ACTIVE' || status == 'APPROVED';
    final docs = (partner['registrationDocuments'] as List? ?? const <dynamic>[])
        .whereType<Map>()
        .map((m) => Map<String, dynamic>.from(m))
        .toList();
    final branches = (op['branches'] as List? ?? const <dynamic>[]).whereType<Map>().map((m) => Map<String, dynamic>.from(m)).toList();
    final riders = (op['riders'] as List? ?? const <dynamic>[]).whereType<Map>().map((m) => Map<String, dynamic>.from(m)).toList();
    final orders = (op['orders'] as List? ?? const <dynamic>[]).whereType<Map>().map((m) => Map<String, dynamic>.from(m)).toList();
    final ledger = (fin['creditLedger'] as List? ?? const <dynamic>[]).whereType<Map>().map((m) => Map<String, dynamic>.from(m)).toList();
    final complaints = (add['complaints'] as List? ?? const <dynamic>[]).whereType<Map>().map((m) => Map<String, dynamic>.from(m)).toList();
    final notifications = (add['notifications'] as List? ?? const <dynamic>[]).whereType<Map>().map((m) => Map<String, dynamic>.from(m)).toList();
    final auditLogs = (add['auditLogs'] as List? ?? const <dynamic>[]).whereType<Map>().map((m) => Map<String, dynamic>.from(m)).toList();
    final agreement = add['partnershipAgreement'] as Map<String, dynamic>? ?? <String, dynamic>{};

    return Scaffold(
      appBar: AppBar(
        backgroundColor: _lpnDark,
        foregroundColor: Colors.white,
        title: Text('${partner['companyName'] ?? (widget.initialCompanyName.isEmpty ? widget.partnerId : widget.initialCompanyName)} (${widget.partnerId})'),
        actions: <Widget>[
          IconButton(icon: const Icon(Icons.refresh), onPressed: _load),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: _lpnGreen))
          : _error.isNotEmpty
              ? Center(child: Text(_error, style: TextStyle(color: Colors.red.shade700)))
              : ListView(
                  padding: const EdgeInsets.all(16),
                  children: <Widget>[
                    // Partner Account Actions Toolbar
                    _sectionCard('Partner Account Actions', Icons.tune_rounded, <Widget>[
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: <Widget>[
                          ElevatedButton.icon(
                            style: ElevatedButton.styleFrom(backgroundColor: _lpnGreen, foregroundColor: Colors.white),
                            onPressed: () => _openEditPartnerDialog(partner),
                            icon: const Icon(Icons.edit, size: 16),
                            label: const Text('Edit Partner Details'),
                          ),
                          if (status == 'PENDING_REVIEW') ...<Widget>[
                            ElevatedButton.icon(
                              style: ElevatedButton.styleFrom(backgroundColor: _lpnGreen, foregroundColor: Colors.white),
                              onPressed: () => _openApproveDialog(partner),
                              icon: const Icon(Icons.check_circle, size: 16),
                              label: const Text('Approve Partner'),
                            ),
                            OutlinedButton.icon(
                              style: OutlinedButton.styleFrom(foregroundColor: Colors.red.shade700),
                              onPressed: () => _openReasonActionDialog(
                                title: 'Reject Partner Application',
                                label: 'Rejection Reason *',
                                buttonText: 'Reject Partner',
                                buttonColor: Colors.red.shade700,
                                onSubmit: (reason) async {
                                  await widget.api.updatePartnerStatus(widget.partnerId, 'REJECTED', reason: reason);
                                  _snack('Application rejected.');
                                },
                              ),
                              icon: const Icon(Icons.cancel, size: 16),
                              label: const Text('Reject Partner'),
                            ),
                            OutlinedButton.icon(
                              onPressed: () => _openReasonActionDialog(
                                title: 'Request Additional Information',
                                label: 'Requested Information / Documents *',
                                buttonText: 'Send Request',
                                onSubmit: (note) async {
                                  await widget.api.requestAdditionalInfo(widget.partnerId, note);
                                  _snack('Additional information requested.');
                                },
                              ),
                              icon: const Icon(Icons.info_outline, size: 16),
                              label: const Text('Request Info'),
                            ),
                          ],
                          if (isApprovedOrActive)
                            OutlinedButton.icon(
                              style: OutlinedButton.styleFrom(foregroundColor: Colors.red.shade700),
                              onPressed: () => _openReasonActionDialog(
                                title: 'Suspend Partner Account',
                                label: 'Suspension Reason *',
                                buttonText: 'Suspend Partner',
                                buttonColor: Colors.red.shade700,
                                onSubmit: (reason) async {
                                  await widget.api.updatePartnerStatus(widget.partnerId, 'SUSPENDED', reason: reason);
                                  _snack('Partner suspended and all active sessions revoked.');
                                },
                              ),
                              icon: const Icon(Icons.block, size: 16),
                              label: const Text('Suspend Partner'),
                            ),
                          if (status == 'SUSPENDED' || status == 'REJECTED')
                            ElevatedButton.icon(
                              style: ElevatedButton.styleFrom(backgroundColor: _lpnGreen, foregroundColor: Colors.white),
                              onPressed: () => _openReasonActionDialog(
                                title: 'Reactivate Partner Account',
                                label: 'Reactivation Reason *',
                                buttonText: 'Reactivate Partner',
                                onSubmit: (reason) async {
                                  await widget.api.updatePartnerStatus(widget.partnerId, 'ACTIVE', reason: reason);
                                  _snack('Partner reactivated.');
                                },
                              ),
                              icon: const Icon(Icons.restart_alt, size: 16),
                              label: const Text('Reactivate Partner'),
                            ),
                          OutlinedButton.icon(
                            onPressed: () => _openResetPasswordDialog(partner),
                            icon: const Icon(Icons.lock_reset, size: 16),
                            label: const Text('Reset Temporary Password'),
                          ),
                          OutlinedButton.icon(
                            onPressed: () => _openBillingOrTrialDialog(trialOnly: false),
                            icon: const Icon(Icons.receipt_long, size: 16),
                            label: const Text('Manage Billing'),
                          ),
                          OutlinedButton.icon(
                            onPressed: () => _openBillingOrTrialDialog(trialOnly: true),
                            icon: const Icon(Icons.card_giftcard, size: 16),
                            label: const Text('Manage Free Trial'),
                          ),
                          OutlinedButton.icon(
                            onPressed: () => _showSimpleListModal('Partner Branches', branches, (b) => '${b['branchName']} (${b['branchCode']})', (b) => '${b['address']} • ${b['state']} / ${b['lga']} • Status: ${b['status']}'),
                            icon: const Icon(Icons.store, size: 16),
                            label: const Text('View Branches'),
                          ),
                          OutlinedButton.icon(
                            onPressed: () => _showSimpleListModal('Partner Riders', riders, (r) => '${r['fullName']} (${r['riderCode']})', (r) => '${r['phone']} • ${r['vehicleType']} • Status: ${r['status']}'),
                            icon: const Icon(Icons.two_wheeler, size: 16),
                            label: const Text('View Riders'),
                          ),
                          OutlinedButton.icon(
                            onPressed: () => _showSimpleListModal('Service Credit Transactions', ledger, (l) => '${l['entryType']} — ${_naira(l['amountNgn'])}', (l) => '${l['notes'] ?? ''} • ${_date(l['createdAt'])}'),
                            icon: const Icon(Icons.account_balance_wallet, size: 16),
                            label: const Text('View Transactions'),
                          ),
                          OutlinedButton.icon(
                            onPressed: () => _showSimpleListModal('Delivery Orders', orders, (o) => '${o['trackingNumber']} — ${o['status']}', (o) => '${o['pickupState']} → ${o['destinationState']} • Total: ${_naira(o['totalAmount'])} • ${_date(o['createdAt'])}', printScope: 'partner-admin'),
                            icon: const Icon(Icons.local_shipping, size: 16),
                            label: const Text('View Delivery Orders'),
                          ),
                          OutlinedButton.icon(
                            onPressed: () {
                              final contact = 'Company: ${_val(partner['companyName'])}\nOwner: ${_val(partner['ownerFullName'])}\nPhone: ${_val(partner['ownerPhone'])}\nSupport: ${_val(partner['supportPhone'])}\nEmail: ${_val(partner['email'])}';
                              Clipboard.setData(ClipboardData(text: contact));
                              _snack('Partner contact details copied to clipboard.');
                            },
                            icon: const Icon(Icons.contact_phone, size: 16),
                            label: const Text('Contact Partner'),
                          ),
                          OutlinedButton.icon(
                            onPressed: _openSendNotificationDialog,
                            icon: const Icon(Icons.notifications_active, size: 16),
                            label: const Text('Send Notification'),
                          ),
                        ],
                      ),
                    ]),

                    // 1. Company Information
                    _sectionCard('Company Information', Icons.business_rounded, <Widget>[
                      _readonlyRow('Company Name', _val(partner['companyName'])),
                      _readonlyRow('Company Logo URL', _val(partner['companyLogoUrl'])),
                      _readonlyRow('Partner ID', _val(partner['partnerId'])),
                      _readonlyRow('Company Registration / CAC Number', _val(partner['cacRegistrationNumber'])),
                      _readonlyRow('Licence Information', _val(partner['courierLicenceDetails'])),
                      _readonlyRow('Company Description', _val(partner['companyDescription'])),
                      _readonlyRow('Office Address', _val(partner['officeAddress'])),
                      _readonlyRow('State / LGA', '${_val(partner['state'])} / ${_val(partner['lga'])}'),
                      _readonlyRow('Business Phone', _val(partner['supportPhone'])),
                      _readonlyRow('Business Email', _val(partner['email'])),
                      _readonlyRow('Registration Date', _date(partner['createdAt'])),
                      _readonlyRow('Approval Date', _date(partner['approvedAt'])),
                      _readonlyRow('Current Account Status', _val(partner['status'])),
                      if ('${partner['statusReason'] ?? ''}'.isNotEmpty) _readonlyRow('Status Reason / Notes', _val(partner['statusReason'])),
                    ]),

                    // 2. Owner Information
                    _sectionCard('Owner Information', Icons.person_outline_rounded, <Widget>[
                      _readonlyRow('Full Name', _val(partner['ownerFullName'])),
                      _readonlyRow('Phone Number', _val(partner['ownerPhone'])),
                      _readonlyRow('Email Address', _val(partner['email'])),
                      _readonlyRow('Submitted Identification Information', _val(partner['ownerIdentificationInfo'])),
                    ]),

                    // 3. Submitted Documents (Private Authenticated Preview & Download)
                    _sectionCard('Submitted Documents (Private Head Office Access Only)', Icons.folder_shared_outlined, <Widget>[
                      if (docs.isEmpty)
                        const Text('Not Provided — No registration documents uploaded yet.', style: TextStyle(color: Colors.black54))
                      else
                        for (final doc in docs)
                          ListTile(
                            dense: true,
                            contentPadding: EdgeInsets.zero,
                            leading: const Icon(Icons.description_outlined, color: _lpnGreen),
                            title: Text('${doc['docType'] ?? 'DOCUMENT'} — ${doc['fileName'] ?? 'file'}'),
                            subtitle: Text('Uploaded: ${_date(doc['uploadedAt'])} • Verified: ${doc['verified'] == true ? 'Yes' : 'Pending Review'}'),
                            trailing: OutlinedButton.icon(
                              onPressed: () => _previewPrivateDocument(doc),
                              icon: const Icon(Icons.visibility, size: 16),
                              label: const Text('Preview / Download'),
                            ),
                          ),
                    ]),

                    // 4. Security & Password Management (for Approved / Active Partners)
                    if (isApprovedOrActive || ownerAcc != null)
                      _sectionCard('Security & Temporary Password Management', Icons.security_rounded, <Widget>[
                        _readonlyRow('Partner Login Identifier', _val(ownerAcc?['loginIdentifier'] ?? ownerAcc?['email'] ?? partner['email'])),
                        _readonlyRow('Owner Account Status', _val(ownerAcc?['status'])),
                        _readonlyRow('Must Change Password', ownerAcc?['mustChangePassword'] == true ? 'Yes (Enforced on Next Login)' : 'No'),
                        _readonlyRow('Temp Password Expires At', _date(ownerAcc?['tempPasswordExpiresAt'])),
                        _readonlyRow('Last Password Change', _date(ownerAcc?['passwordChangedAt'])),
                        _readonlyRow('Last Login At', _date(ownerAcc?['lastLoginAt'])),
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: <Widget>[
                            ElevatedButton.icon(
                              style: ElevatedButton.styleFrom(backgroundColor: _lpnGreen, foregroundColor: Colors.white),
                              onPressed: () => _openResetPasswordDialog(partner),
                              icon: const Icon(Icons.key, size: 16),
                              label: const Text('Set / Reset / Generate Temporary Password'),
                            ),
                            OutlinedButton.icon(
                              onPressed: () => _openReasonActionDialog(
                                title: 'Force Password Change',
                                label: 'Reason *',
                                buttonText: 'Force Password Change',
                                onSubmit: (reason) async {
                                  await widget.api.forcePasswordChange(widget.partnerId, reason: reason);
                                  _snack('Mandatory password change enforced & active sessions revoked.');
                                },
                              ),
                              icon: const Icon(Icons.password, size: 16),
                              label: const Text('Force Password Change'),
                            ),
                            OutlinedButton.icon(
                              style: OutlinedButton.styleFrom(foregroundColor: Colors.red.shade700),
                              onPressed: () => _openReasonActionDialog(
                                title: 'Revoke All Active Sessions',
                                label: 'Reason *',
                                buttonText: 'Revoke Sessions',
                                buttonColor: Colors.red.shade700,
                                onSubmit: (reason) async {
                                  await widget.api.revokePartnerSessions(widget.partnerId, reason: reason);
                                  _snack('All existing partner sessions revoked immediately.');
                                },
                              ),
                              icon: const Icon(Icons.logout, size: 16),
                              label: const Text('Revoke Existing Login Sessions'),
                            ),
                          ],
                        ),
                      ], accent: Colors.indigo.shade800),

                    // Date Filter Row for Operational & Financial Reports
                    Card(
                      margin: const EdgeInsets.only(bottom: 14),
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: <Widget>[
                            const Text('Operational & Financial Period:', style: TextStyle(fontWeight: FontWeight.w700)),
                            for (final p in const <String>['all', 'daily', 'weekly', 'monthly', 'yearly', 'custom'])
                              ChoiceChip(
                                label: Text(p.toUpperCase()),
                                selected: _period == p,
                                onSelected: (_) async {
                                  if (p == 'custom') {
                                    final range = await showDateRangePicker(
                                      context: context,
                                      firstDate: DateTime(2024),
                                      lastDate: DateTime.now().add(const Duration(days: 1)),
                                    );
                                    if (range == null) return;
                                    setState(() {
                                      _period = 'custom';
                                      _customFrom = range.start;
                                      _customTo = range.end;
                                    });
                                  } else {
                                    setState(() => _period = p);
                                  }
                                  await _load();
                                },
                              ),
                          ],
                        ),
                      ),
                    ),

                    // 5. Operational Information
                    _sectionCard('Operational Information', Icons.local_shipping_outlined, <Widget>[
                      Wrap(
                        spacing: 10,
                        runSpacing: 10,
                        children: <Widget>[
                          _metricPill('Branches', '${op['branchCount'] ?? 0}'),
                          _metricPill('Managers', '${op['managerCount'] ?? 0}'),
                          _metricPill('Employees', '${op['employeeCount'] ?? 0}'),
                          _metricPill('Riders', '${op['riderCount'] ?? 0}'),
                          _metricPill('Customers', '${op['customerCount'] ?? 0}'),
                          _metricPill('Delivery Orders', '${op['totalDeliveryOrders'] ?? 0}'),
                          _metricPill('Interstate Collaborations', '${op['interstateCollaborationCount'] ?? 0}'),
                          _metricPill('Completed Deliveries', '${op['completedDeliveries'] ?? 0}', color: Colors.green.shade800),
                          _metricPill('Pending Deliveries', '${op['pendingDeliveries'] ?? 0}', color: Colors.orange.shade800),
                          _metricPill('Failed Deliveries', '${op['failedDeliveries'] ?? 0}', color: Colors.red.shade700),
                          _metricPill('Cancelled / Returned', '${op['cancelledDeliveries'] ?? 0}', color: Colors.red.shade700),
                        ],
                      ),
                    ]),

                    // 6. Financial Information (Partner Revenue vs ServicePay Platform Fees clearly separated)
                    _sectionCard('Financial Information (Partner Revenue vs ServicePay Platform Fees)', Icons.payments_outlined, <Widget>[
                      const Text('Partner Business Metrics (Belongs to Independent Partner)', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Colors.black54)),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 10,
                        runSpacing: 10,
                        children: <Widget>[
                          _metricPill('Partner Delivery Revenue Collected', _naira(fin['partnerDeliveryRevenue']), color: Colors.teal.shade800),
                          _metricPill('Partner Billed Order Value', _naira(fin['partnerBilledOrderValue']), color: Colors.teal.shade700),
                          _metricPill('Partner Expenses', _naira(fin['partnerExpenses']), color: Colors.orange.shade800),
                        ],
                      ),
                      const Divider(height: 22),
                      const Text('ServicePay Platform Billing (ServicePay Platform Revenue)', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Colors.black54)),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 10,
                        runSpacing: 10,
                        children: <Widget>[
                          _metricPill('ServicePay Platform Fees Deducted', _naira(fin['servicePayPlatformFees']), color: _lpnGreen),
                          _metricPill('Service Credit Balance', _naira(fin['serviceCreditBalance']), color: _lpnDark),
                          _metricPill('Outstanding Platform Fees', _naira(fin['outstandingPlatformFees']), color: Colors.red.shade700),
                        ],
                      ),
                      const SizedBox(height: 12),
                      _readonlyRow('Free Trial Status', trial['active'] == true ? 'ACTIVE (${trial['daysRemaining']} days remaining — ends ${_date(trial['endsAt'])})' : 'Not Active'),
                      _readonlyRow('Billing Model', _val(billing['billingModel'])),
                      _readonlyRow('Platform Fee per Completed Delivery', _naira(billing['platformFeeNgn'] ?? 50)),
                      _readonlyRow('Credit Ledger Entries', '${ledger.length}'),
                    ]),

                    // 7. Additional Information
                    _sectionCard('Additional Information & Audit Trail', Icons.history_edu_rounded, <Widget>[
                      _readonlyRow('Partnership Agreement Accepted', agreement['accepted'] == true ? 'Yes (${agreement['version']}) at ${_date(agreement['acceptedAt'])}' : 'No'),
                      _readonlyRow('Privacy Consent Accepted', agreement['privacyConsentAccepted'] == true ? 'Yes' : 'No'),
                      _readonlyRow('Logged Complaints', '${complaints.length}'),
                      _readonlyRow('Partner Notifications', '${notifications.length}'),
                      const Divider(height: 18),
                      const Text('Recent Security & Audit Logs', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
                      const SizedBox(height: 6),
                      if (auditLogs.isEmpty)
                        const Text('No audit entries recorded yet.', style: TextStyle(color: Colors.black54))
                      else
                        for (final a in auditLogs.take(15))
                          ListTile(
                            dense: true,
                            contentPadding: EdgeInsets.zero,
                            leading: const Icon(Icons.history, size: 16),
                            title: Text('${a['action']} — ${a['summary']}'),
                            subtitle: Text('${a['actorName']} (${a['actorRole']}) • ${_date(a['createdAt'])}'),
                          ),
                    ]),
                  ],
                ),
    );
  }
}
