import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'admin_delivery_center_api.dart';
import '../widgets/prohibited_items_compliance.dart';
import 'admin_delivery_center_riders_widgets.dart';
import 'admin_delivery_document_actions.dart';
import 'admin_delivery_office_dialog.dart';

class AdminDeliveryCenterScreen extends StatefulWidget {
  const AdminDeliveryCenterScreen({
    super.key,
    this.api,
    this.isHeadOffice = false,
  });

  final AdminDeliveryCenterApi? api;
  final bool isHeadOffice;

  @override
  State<AdminDeliveryCenterScreen> createState() =>
      _AdminDeliveryCenterScreenState();
}

class _AdminDeliveryCenterScreenState extends State<AdminDeliveryCenterScreen>
    with SingleTickerProviderStateMixin {
  static const Color _brandGreen = Color(0xFF0B6E4F);
  static const Color _brandDark = Color(0xFF074D37);
  static const Color _brandSurface = Color(0xFFF3FAF6);

  late final AdminDeliveryCenterApi _api;
  late final TabController _tabController;

  String _period = 'monthly';
  String _orderStatus = 'ALL';
  String _orderSource = 'ALL';
  String _orderSearch = '';
  String? _selectedOfficeId;
  bool _loading = true;
  String _error = '';

  Map<String, dynamic> _dashboard = <String, dynamic>{};
  List<Map<String, dynamic>> _orders = <Map<String, dynamic>>[];
  List<Map<String, dynamic>> _riders = <Map<String, dynamic>>[];
  List<Map<String, dynamic>> _branches = <Map<String, dynamic>>[];
  List<Map<String, dynamic>> _offices = <Map<String, dynamic>>[];
  Map<String, dynamic> _officeComparison = <String, dynamic>{};
  List<Map<String, dynamic>> _expenses = <Map<String, dynamic>>[];
  List<Map<String, dynamic>> _reconciliations = <Map<String, dynamic>>[];
  List<Map<String, dynamic>> _complaints = <Map<String, dynamic>>[];
  List<Map<String, dynamic>> _supportTickets = <Map<String, dynamic>>[];
  List<Map<String, dynamic>> _managers = <Map<String, dynamic>>[];
  List<Map<String, dynamic>> _auditLogs = <Map<String, dynamic>>[];
  Map<String, dynamic> _analytics = <String, dynamic>{};
  Map<String, dynamic> _pricing = <String, dynamic>{};

  int get _tabCount => widget.isHeadOffice ? 8 : 6;

  @override
  void initState() {
    super.initState();
    _api = widget.api ?? AdminDeliveryCenterApi();
    _tabController = TabController(length: _tabCount, vsync: this);
    _loadAll();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  String _naira(dynamic value) {
    final double n = (value is num) ? value.toDouble() : double.tryParse('$value') ?? 0;
    return '₦${n.toStringAsFixed(2)}';
  }

  void _snack(String msg, {bool error = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(msg),
          backgroundColor: error ? Colors.red.shade700 : _brandGreen,
          behavior: SnackBarBehavior.floating,
        ),
      );
  }

  Future<void> _loadAll() async {
    if (mounted) {
      setState(() {
        _loading = true;
        _error = '';
      });
    }
    try {
      final List<dynamic> results = await Future.wait<dynamic>(<Future<dynamic>>[
        _api.getDashboard(period: _period, officeId: _selectedOfficeId),
        _api.getOrders(
          status: _orderStatus,
          source: _orderSource,
          search: _orderSearch,
          period: _period,
          officeId: _selectedOfficeId,
        ),
        _api.getRiders(),
        _api.getBranches(),
        _api.getExpenses(period: _period),
        _api.getReconciliations(),
        _api.getAnalytics(period: _period),
        _api.getComplaints(),
        _api.getPricingOverview(),
        _api.getAuditLogs(),
        _api.getOffices(),
        _api.getSupportTickets(),
        if (widget.isHeadOffice) _api.getDeliveryManagers(),
        if (widget.isHeadOffice) _api.getOfficeComparison(period: _period),
      ]);
      if (!mounted) return;
      final Map<String, dynamic> ordersPayload =
          Map<String, dynamic>.from(results[1] as Map);
      setState(() {
        _dashboard = Map<String, dynamic>.from(results[0] as Map);
        _orders = (ordersPayload['items'] as List? ?? const <dynamic>[])
            .whereType<Map>()
            .map((m) => Map<String, dynamic>.from(m))
            .toList();
        _riders = List<Map<String, dynamic>>.from(results[2] as List);
        _branches = List<Map<String, dynamic>>.from(results[3] as List);
        _expenses = List<Map<String, dynamic>>.from(results[4] as List);
        _reconciliations = List<Map<String, dynamic>>.from(results[5] as List);
        _analytics = Map<String, dynamic>.from(results[6] as Map);
        _complaints = List<Map<String, dynamic>>.from(results[7] as List);
        _pricing = Map<String, dynamic>.from(results[8] as Map);
        _auditLogs = List<Map<String, dynamic>>.from(results[9] as List);
        _offices = List<Map<String, dynamic>>.from(results[10] as List);
        _supportTickets = List<Map<String, dynamic>>.from(results[11] as List);
        if (widget.isHeadOffice && results.length > 12) {
          _managers = List<Map<String, dynamic>>.from(results[12] as List);
        }
        if (widget.isHeadOffice && results.length > 13) {
          _officeComparison = Map<String, dynamic>.from(results[13] as Map);
        }
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _openCreateOfflineOrderDialog() async {
    final TextEditingController senderName = TextEditingController();
    final TextEditingController senderPhone = TextEditingController();
    final TextEditingController receiverName = TextEditingController();
    final TextEditingController receiverPhone = TextEditingController();
    final TextEditingController pickupAddr = TextEditingController();
    final TextEditingController deliveryAddr = TextEditingController();
    final TextEditingController pickupState = TextEditingController();
    final TextEditingController deliveryState = TextEditingController();
    final TextEditingController pickupLga = TextEditingController();
    final TextEditingController parcelDesc = TextEditingController();
    final TextEditingController qty = TextEditingController(text: '1');
    final TextEditingController weight = TextEditingController(text: '1');
    final TextEditingController fee = TextEditingController(text: '2000');
    final TextEditingController instructions = TextEditingController();
    String source = 'OFFLINE_WALK_IN';
    String scope = 'INTRASTATE';
    String speed = 'STANDARD';
    String paymentMethod = 'CASH';
    String? selectedBranchId =
        _branches.isNotEmpty ? _branches.first['_id']?.toString() : null;
    String? selectedRiderId;
    bool prohibitedAccepted = false;

    final bool? created = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (BuildContext ctx) {
        return StatefulBuilder(
          builder: (BuildContext ctx, StateSetter setDlg) {
            return AlertDialog(
              title: const Text('Create Offline Delivery Order'),
              content: SizedBox(
                width: 560,
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: _brandSurface,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: _brandGreen.withValues(alpha: 0.3)),
                        ),
                        child: const Text(
                          'Offline orders work without requiring a ServicePay customer account. Cash, POS, and Bank Transfer payments start UNPAID until manually verified. Wallet debits always require customer authorization.',
                          style: TextStyle(fontSize: 12, color: _brandDark),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: <Widget>[
                          Expanded(
                            child: DropdownButtonFormField<String>(
                              // ignore: deprecated_member_use
                              value: source,
                              decoration: const InputDecoration(labelText: 'Order Source'),
                              items: const <DropdownMenuItem<String>>[
                                DropdownMenuItem(value: 'OFFLINE_WALK_IN', child: Text('Walk-in')),
                                DropdownMenuItem(value: 'OFFLINE_OFFICE', child: Text('Office Desk')),
                                DropdownMenuItem(value: 'OFFLINE_PHONE', child: Text('Telephone')),
                              ],
                              onChanged: (v) => setDlg(() => source = v ?? source),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: DropdownButtonFormField<String>(
                              // ignore: deprecated_member_use
                              value: scope,
                              decoration: const InputDecoration(labelText: 'Delivery Scope'),
                              items: const <DropdownMenuItem<String>>[
                                DropdownMenuItem(value: 'INTRASTATE', child: Text('Intrastate')),
                                DropdownMenuItem(value: 'INTERSTATE', child: Text('Interstate')),
                              ],
                              onChanged: (v) => setDlg(() => scope = v ?? scope),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: <Widget>[
                          Expanded(child: TextField(controller: senderName, decoration: const InputDecoration(labelText: 'Sender Name *'))),
                          const SizedBox(width: 10),
                          Expanded(child: TextField(controller: senderPhone, decoration: const InputDecoration(labelText: 'Sender Phone *'))),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: <Widget>[
                          Expanded(child: TextField(controller: receiverName, decoration: const InputDecoration(labelText: 'Receiver Name *'))),
                          const SizedBox(width: 10),
                          Expanded(child: TextField(controller: receiverPhone, decoration: const InputDecoration(labelText: 'Receiver Phone *'))),
                        ],
                      ),
                      const SizedBox(height: 8),
                      TextField(controller: pickupAddr, decoration: const InputDecoration(labelText: 'Pickup Address *')),
                      const SizedBox(height: 8),
                      TextField(controller: deliveryAddr, decoration: const InputDecoration(labelText: 'Destination Address *')),
                      const SizedBox(height: 8),
                      Row(
                        children: <Widget>[
                          Expanded(child: TextField(controller: pickupState, decoration: const InputDecoration(labelText: 'Pickup State *'))),
                          const SizedBox(width: 10),
                          Expanded(child: TextField(controller: deliveryState, decoration: const InputDecoration(labelText: 'Destination State'))),
                          const SizedBox(width: 10),
                          Expanded(child: TextField(controller: pickupLga, decoration: const InputDecoration(labelText: 'LGA'))),
                        ],
                      ),
                      const SizedBox(height: 8),
                      if (_branches.isNotEmpty)
                        DropdownButtonFormField<String?>(
                          // ignore: deprecated_member_use
                          value: selectedBranchId,
                          decoration: const InputDecoration(labelText: 'Branch'),
                          items: _branches
                              .map((b) => DropdownMenuItem<String?>(
                                    value: b['_id']?.toString(),
                                    child: Text('${b['name']} (${b['state']})'),
                                  ))
                              .toList(),
                          onChanged: (v) => setDlg(() => selectedBranchId = v),
                        ),
                      const SizedBox(height: 8),
                      TextField(controller: parcelDesc, decoration: const InputDecoration(labelText: 'Parcel Description *')),
                      const SizedBox(height: 8),
                      Row(
                        children: <Widget>[
                          Expanded(child: TextField(controller: qty, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Qty'))),
                          const SizedBox(width: 10),
                          Expanded(child: TextField(controller: weight, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Weight (kg)'))),
                          const SizedBox(width: 10),
                          Expanded(child: TextField(controller: fee, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Delivery Fee (₦) *'))),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: <Widget>[
                          Expanded(
                            child: DropdownButtonFormField<String>(
                              // ignore: deprecated_member_use
                              value: paymentMethod,
                              decoration: const InputDecoration(labelText: 'Payment Method'),
                              items: const <DropdownMenuItem<String>>[
                                DropdownMenuItem(value: 'CASH', child: Text('Cash')),
                                DropdownMenuItem(value: 'POS', child: Text('POS')),
                                DropdownMenuItem(value: 'BANK_TRANSFER', child: Text('Bank Transfer')),
                              ],
                              onChanged: (v) => setDlg(() => paymentMethod = v ?? paymentMethod),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: DropdownButtonFormField<String>(
                              // ignore: deprecated_member_use
                              value: speed,
                              decoration: const InputDecoration(labelText: 'Service Tier'),
                              items: const <DropdownMenuItem<String>>[
                                DropdownMenuItem(value: 'STANDARD', child: Text('Standard')),
                                DropdownMenuItem(value: 'EXPRESS', child: Text('Express')),
                              ],
                              onChanged: (v) => setDlg(() => speed = v ?? speed),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      DropdownButtonFormField<String?>(
                        // ignore: deprecated_member_use
                        value: selectedRiderId,
                        decoration: const InputDecoration(labelText: 'Assign Rider (Optional)'),
                        items: <DropdownMenuItem<String?>>[
                          const DropdownMenuItem<String?>(value: null, child: Text('Leave Unassigned (Pending)')),
                          ..._riders.map((r) => DropdownMenuItem<String?>(
                                value: r['_id']?.toString(),
                                child: Text('${r['fullName']} (${r['phone']})'),
                              )),
                        ],
                        onChanged: (v) => setDlg(() => selectedRiderId = v),
                      ),
                      const SizedBox(height: 8),
                      TextField(controller: instructions, decoration: const InputDecoration(labelText: 'Special Instructions')),
                      const SizedBox(height: 12),
                      ProhibitedItemsDeclarationCheckbox(
                        value: prohibitedAccepted,
                        isStaffOrder: true,
                        onChanged: (bool checked) =>
                            setDlg(() => prohibitedAccepted = checked),
                      ),
                    ],
                  ),
                ),
              ),
              actions: <Widget>[
                TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(backgroundColor: _brandGreen, foregroundColor: Colors.white),
                  onPressed: () async {
                    if (!prohibitedAccepted) {
                      _snack(ProhibitedItemsCompliance.requiredErrorMessage, error: true);
                      return;
                    }
                    try {
                      final Map<String, dynamic> res = await _api.createOfflineOrder(<String, dynamic>{
                        'orderSource': source,
                        'deliveryScope': scope,
                        'serviceSpeed': speed,
                        'senderName': senderName.text.trim(),
                        'senderPhone': senderPhone.text.trim(),
                        'receiverName': receiverName.text.trim(),
                        'receiverPhone': receiverPhone.text.trim(),
                        'pickupAddress': pickupAddr.text.trim(),
                        'deliveryAddress': deliveryAddr.text.trim(),
                        'pickupState': pickupState.text.trim(),
                        'deliveryState': deliveryState.text.trim().isEmpty
                            ? pickupState.text.trim()
                            : deliveryState.text.trim(),
                        'pickupLga': pickupLga.text.trim(),
                        'branchId': selectedBranchId,
                        'packageName': parcelDesc.text.trim(),
                        'packageDescription': parcelDesc.text.trim(),
                        'packageQuantity': int.tryParse(qty.text.trim()) ?? 1,
                        'packageWeight': double.tryParse(weight.text.trim()) ?? 0,
                        'deliveryFee': double.tryParse(fee.text.trim()) ?? 0,
                        'paymentMethod': paymentMethod,
                        'assignedRiderId': selectedRiderId,
                        'specialInstructions': instructions.text.trim(),
                        'prohibitedItemsDeclarationAccepted': prohibitedAccepted,
                        'prohibitedItemsDeclaration': <String, dynamic>{
                          'accepted': prohibitedAccepted,
                          'version': ProhibitedItemsCompliance.declarationVersion,
                          'channel': 'HEAD_OFFICE_ADMIN_DASHBOARD',
                        },
                      });
                      final Map<String, dynamic> order = Map<String, dynamic>.from(res['order'] as Map);
                      if (ctx.mounted) Navigator.pop(ctx, true);
                      _snack('Created order ${order['trackingNumber']} (UNPAID — verify payment once collected).');
                    } catch (e) {
                      _snack(e.toString(), error: true);
                    }
                  },
                  child: const Text('Create Offline Order'),
                ),
              ],
            );
          },
        );
      },
    );
    if (created == true) await _loadAll();
  }

  Future<void> _confirmPaymentDialog(Map<String, dynamic> order) async {
    String method = (order['paymentMethod']?.toString() ?? 'CASH').toUpperCase();
    if (!<String>['CASH', 'POS', 'BANK_TRANSFER'].contains(method)) method = 'CASH';
    final TextEditingController refCtrl = TextEditingController(text: order['paymentReference']?.toString() ?? '');
    final double fee = (order['deliveryFee'] is num)
        ? (order['deliveryFee'] as num).toDouble()
        : double.tryParse('${order['deliveryFee']}') ?? 0;

    final bool? ok = await showDialog<bool>(
      context: context,
      builder: (BuildContext ctx) => StatefulBuilder(
        builder: (BuildContext ctx, StateSetter setDlg) => AlertDialog(
          title: Text('Confirm Payment — ${order['trackingNumber']}'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Text('Exact Delivery Fee: ${_naira(fee)}', style: const TextStyle(fontWeight: FontWeight.bold)),
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                // ignore: deprecated_member_use
                value: method,
                decoration: const InputDecoration(labelText: 'Verified Payment Method'),
                items: const <DropdownMenuItem<String>>[
                  DropdownMenuItem(value: 'CASH', child: Text('Cash')),
                  DropdownMenuItem(value: 'POS', child: Text('POS')),
                  DropdownMenuItem(value: 'BANK_TRANSFER', child: Text('Bank Transfer')),
                ],
                onChanged: (v) => setDlg(() => method = v ?? method),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: refCtrl,
                decoration: const InputDecoration(
                  labelText: 'Payment Reference / Receipt # (required for POS/Transfer)',
                ),
              ),
            ],
          ),
          actions: <Widget>[
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: _brandGreen, foregroundColor: Colors.white),
              onPressed: () async {
                try {
                  await _api.confirmPayment(
                    order['_id'].toString(),
                    paymentMethod: method,
                    paymentReference: refCtrl.text.trim(),
                    amountReceived: fee,
                  );
                  if (ctx.mounted) Navigator.pop(ctx, true);
                  _snack('Payment verified for ${order['trackingNumber']}.');
                } catch (e) {
                  _snack(e.toString(), error: true);
                }
              },
              child: const Text('Verify Payment'),
            ),
          ],
        ),
      ),
    );
    if (ok == true) await _loadAll();
  }

  Future<void> _updateStatusDialog(Map<String, dynamic> order) async {
    const List<String> statuses = <String>[
      'ASSIGNED', 'ACCEPTED', 'PICKED_UP', 'IN_TRANSIT', 'DELIVERED', 'FAILED', 'RETURNED', 'CANCELLED',
    ];
    String nextStatus = 'PICKED_UP';
    String podMethod = 'SIGNATURE';
    final TextEditingController noteCtrl = TextEditingController();
    final TextEditingController podValueCtrl = TextEditingController();

    final bool? ok = await showDialog<bool>(
      context: context,
      builder: (BuildContext ctx) => StatefulBuilder(
        builder: (BuildContext ctx, StateSetter setDlg) => AlertDialog(
          title: Text('Update Status — ${order['trackingNumber']}'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Text('Current Status: ${order['status']}'),
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                // ignore: deprecated_member_use
                value: nextStatus,
                decoration: const InputDecoration(labelText: 'Next Status'),
                items: statuses.map((s) => DropdownMenuItem(value: s, child: Text(s))).toList(),
                onChanged: (v) => setDlg(() => nextStatus = v ?? nextStatus),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: noteCtrl,
                decoration: const InputDecoration(labelText: 'Reason / Operational Note (required for Cancel/Fail/Return)'),
              ),
              if (nextStatus == 'DELIVERED') ...<Widget>[
                const SizedBox(height: 8),
                DropdownButtonFormField<String>(
                  // ignore: deprecated_member_use
                  value: podMethod,
                  decoration: const InputDecoration(labelText: 'Proof of Delivery Method'),
                  items: const <DropdownMenuItem<String>>[
                    DropdownMenuItem(value: 'OTP', child: Text('OTP Code')),
                    DropdownMenuItem(value: 'SIGNATURE', child: Text('Receiver Signature Name')),
                    DropdownMenuItem(value: 'PHOTO', child: Text('Photo URL')),
                  ],
                  onChanged: (v) => setDlg(() => podMethod = v ?? podMethod),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: podValueCtrl,
                  decoration: InputDecoration(
                    labelText: podMethod == 'OTP'
                        ? 'Delivery OTP'
                        : podMethod == 'PHOTO'
                            ? 'POD Photo URL'
                            : 'Receiver Full Name',
                  ),
                ),
              ],
            ],
          ),
          actions: <Widget>[
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: _brandGreen, foregroundColor: Colors.white),
              onPressed: () async {
                try {
                  await _api.updateOrderStatus(
                    order['_id'].toString(),
                    status: nextStatus,
                    note: noteCtrl.text.trim(),
                    proofOfDelivery: nextStatus == 'DELIVERED'
                        ? <String, dynamic>{
                            'method': podMethod,
                            if (podMethod == 'OTP') 'otpCode': podValueCtrl.text.trim(),
                            if (podMethod == 'SIGNATURE') 'signatureName': podValueCtrl.text.trim(),
                            if (podMethod == 'PHOTO') 'photoUrl': podValueCtrl.text.trim(),
                          }
                        : null,
                  );
                  if (ctx.mounted) Navigator.pop(ctx, true);
                  _snack('Order ${order['trackingNumber']} updated to $nextStatus.');
                } catch (e) {
                  _snack(e.toString(), error: true);
                }
              },
              child: const Text('Update Status'),
            ),
          ],
        ),
      ),
    );
    if (ok == true) await _loadAll();
  }

  Future<void> _rejectProhibitedDialog(Map<String, dynamic> order) async {
    final TextEditingController reasonCtrl = TextEditingController();
    final bool? ok = await showDialog<bool>(
      context: context,
      builder: (BuildContext ctx) => AlertDialog(
        title: Text('Reject Prohibited Order — ${order['trackingNumber']}'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            const Text(
              'Reject this order for containing suspected illegal or prohibited items. A clear reason is required and will be logged in the compliance audit trail.',
              style: TextStyle(fontSize: 13),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: reasonCtrl,
              maxLines: 3,
              decoration: const InputDecoration(
                labelText: 'Rejection Reason *',
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: <Widget>[
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel')),
          FilledButton(
            style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFFB91C1C),
                foregroundColor: Colors.white),
            onPressed: () async {
              final String reason = reasonCtrl.text.trim();
              if (reason.length < 5) {
                _snack('Enter a clear rejection reason (at least 5 characters).',
                    error: true);
                return;
              }
              try {
                await _api.rejectProhibitedItemsOrder(
                  order['_id'].toString(),
                  reason: reason,
                );
                if (ctx.mounted) Navigator.pop(ctx, true);
                _snack(
                    'Order ${order['trackingNumber']} rejected for prohibited items.');
              } catch (e) {
                _snack(e.toString(), error: true);
              }
            },
            child: const Text('Reject Order'),
          ),
        ],
      ),
    );
    if (ok == true) await _loadAll();
  }

  Future<void> _openCreateManagerDialog() async {
    final TextEditingController name = TextEditingController();
    final TextEditingController email = TextEditingController();
    final TextEditingController phone = TextEditingController();
    final TextEditingController password = TextEditingController();
    final TextEditingController states = TextEditingController();
    final TextEditingController lgas = TextEditingController();
    bool allowInterstate = true;
    bool canManagePricing = false;

    final bool? ok = await showDialog<bool>(
      context: context,
      builder: (BuildContext ctx) => StatefulBuilder(
        builder: (BuildContext ctx, StateSetter setDlg) => AlertDialog(
          title: const Text('Create Delivery Manager Account'),
          content: SizedBox(
            width: 460,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  TextField(controller: name, decoration: const InputDecoration(labelText: 'Full Name *')),
                  TextField(controller: email, decoration: const InputDecoration(labelText: 'Email Address *')),
                  TextField(controller: phone, decoration: const InputDecoration(labelText: 'Phone Number *')),
                  TextField(controller: password, obscureText: true, decoration: const InputDecoration(labelText: 'Temporary Password (8+ chars) *')),
                  TextField(controller: states, decoration: const InputDecoration(labelText: 'Assigned States (comma-separated, e.g. KANO, KADUNA) *')),
                  TextField(controller: lgas, decoration: const InputDecoration(labelText: 'Assigned LGAs (optional, comma-separated)')),
                  SwitchListTile(
                    title: const Text('Allow Interstate Operations'),
                    value: allowInterstate,
                    onChanged: (v) => setDlg(() => allowInterstate = v),
                  ),
                  SwitchListTile(
                    title: const Text('Grant Delivery Pricing Configuration'),
                    value: canManagePricing,
                    onChanged: (v) => setDlg(() => canManagePricing = v),
                  ),
                ],
              ),
            ),
          ),
          actions: <Widget>[
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: _brandGreen, foregroundColor: Colors.white),
              onPressed: () async {
                try {
                  await _api.createDeliveryManager(<String, dynamic>{
                    'fullName': name.text.trim(),
                    'email': email.text.trim(),
                    'phone': phone.text.trim(),
                    'password': password.text,
                    'states': states.text.split(',').map((s) => s.trim()).where((s) => s.isNotEmpty).toList(),
                    'lgas': lgas.text.split(',').map((s) => s.trim()).where((s) => s.isNotEmpty).toList(),
                    'allowInterstate': allowInterstate,
                    'canManagePricing': canManagePricing,
                  });
                  if (ctx.mounted) Navigator.pop(ctx, true);
                  _snack('Delivery Manager created successfully.');
                } catch (e) {
                  _snack(e.toString(), error: true);
                }
              },
              child: const Text('Create Manager'),
            ),
          ],
        ),
      ),
    );
    if (ok == true) await _loadAll();
  }

  Widget _kpiCard(String label, String value, IconData icon, {Color? accent}) {
    final Color c = accent ?? _brandGreen;
    return Container(
      width: 210,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: c.withValues(alpha: 0.2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Icon(icon, size: 18, color: c),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  label,
                  style: TextStyle(fontSize: 12, color: Colors.grey.shade700, fontWeight: FontWeight.w600),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(value, style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: c)),
        ],
      ),
    );
  }

  Widget _buildManagerAndOfficeIdentityCard() {
    final Map<String, dynamic> mgr = Map<String, dynamic>.from(
        _dashboard['managerProfile'] as Map? ?? const <String, dynamic>{});
    final Map<String, dynamic>? office = _dashboard['assignedOffice'] is Map
        ? Map<String, dynamic>.from(_dashboard['assignedOffice'] as Map)
        : null;
    final Map<String, dynamic> territory = Map<String, dynamic>.from(
        _dashboard['territory'] as Map? ?? const <String, dynamic>{});
    final String fullName = (mgr['fullName']?.toString().trim() ?? '');
    final String managerId = (mgr['managerId']?.toString().trim() ?? '');
    final String accountStatus = (mgr['status']?.toString().trim() ?? 'ACTIVE');
    final String photoUrl = (mgr['profilePhotoUrl']?.toString().trim() ?? '');
    final String initials = fullName.isNotEmpty
        ? fullName
            .split(RegExp(r'\s+'))
            .where((s) => s.isNotEmpty)
            .take(2)
            .map((s) => s[0].toUpperCase())
            .join()
        : 'DM';

    final Map<String, dynamic> geo = office != null && office['geoLocation'] is Map
        ? Map<String, dynamic>.from(office['geoLocation'] as Map)
        : <String, dynamic>{};
    final String geoText = (geo['latitude'] != null && geo['longitude'] != null)
        ? '${geo['latitude']}, ${geo['longitude']}${(geo['landmark']?.toString().isNotEmpty == true) ? ' (${geo['landmark']})' : ''}'
        : ((geo['landmark']?.toString().isNotEmpty == true)
            ? geo['landmark'].toString()
            : 'Location coordinates not set');

    final List<dynamic> tStates = (office?['territory'] is Map &&
            (office!['territory'] as Map)['states'] is List)
        ? (office['territory'] as Map)['states'] as List
        : (territory['states'] as List? ?? const <dynamic>[]);
    final List<dynamic> tLgas = (office?['territory'] is Map &&
            (office!['territory'] as Map)['lgas'] is List)
        ? (office['territory'] as Map)['lgas'] as List
        : (territory['lgas'] as List? ?? const <dynamic>[]);

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: <Color>[_brandDark, _brandGreen],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Wrap(
        spacing: 20,
        runSpacing: 14,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: <Widget>[
          Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              CircleAvatar(
                radius: 30,
                backgroundColor: Colors.white.withValues(alpha: 0.2),
                backgroundImage: photoUrl.isNotEmpty ? NetworkImage(photoUrl) : null,
                child: photoUrl.isEmpty
                    ? Text(initials,
                        style: const TextStyle(
                            color: Colors.white,
                            fontSize: 20,
                            fontWeight: FontWeight.bold))
                    : null,
              ),
              const SizedBox(width: 14),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    fullName.isNotEmpty ? fullName : 'Authenticated Manager',
                    style: const TextStyle(
                        color: Colors.white,
                        fontSize: 17,
                        fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 3),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Text(
                        'Manager ID: $managerId',
                        style: const TextStyle(color: Colors.white70, fontSize: 12.5),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                        decoration: BoxDecoration(
                          color: accountStatus == 'ACTIVE'
                              ? Colors.greenAccent.shade400
                              : Colors.orangeAccent,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          accountStatus,
                          style: const TextStyle(
                              color: Color(0xFF073B2A),
                              fontSize: 11,
                              fontWeight: FontWeight.w800),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),
          if (office != null)
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: Colors.white24),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    'Office: ${office['name']} (${office['officeId'] ?? office['officeCode']})',
                    style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                        fontSize: 14),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Address: ${office['address']} — ${office['lga']}, ${office['state']}',
                    style: const TextStyle(color: Colors.white70, fontSize: 12.5),
                  ),
                  Text(
                    'Geo Location: $geoText  •  Contact: ${office['contactPhone']}',
                    style: const TextStyle(color: Colors.white70, fontSize: 12.5),
                  ),
                  Text(
                    'Operational Territory: ${tStates.isNotEmpty ? tStates.join(', ') : office['state']}${tLgas.isNotEmpty ? ' (LGAs: ${tLgas.join(', ')})' : ''}',
                    style: const TextStyle(color: Colors.white, fontSize: 12),
                  ),
                ],
              ),
            )
          else
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: Colors.white24),
              ),
              child: Text(
                widget.isHeadOffice
                    ? 'Head Office Consolidated View — All Delivery Offices (${_offices.length} configured)'
                    : 'No Delivery Office assigned yet. Contact Head Office to assign your office.',
                style: const TextStyle(color: Colors.white, fontSize: 13),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildOverviewTab() {
    final Map<String, dynamic> kpis =
        Map<String, dynamic>.from(_dashboard['kpis'] as Map? ?? const <String, dynamic>{});
    final Map<String, dynamic> statusCounts =
        Map<String, dynamic>.from(kpis['statusCounts'] as Map? ?? const <String, dynamic>{});
    final Map<String, dynamic> payBreakdown =
        Map<String, dynamic>.from(kpis['byPaymentMethod'] as Map? ?? const <String, dynamic>{});
    final List<dynamic> alerts = _dashboard['alerts'] as List? ?? const <dynamic>[];
    final List<dynamic> series = _dashboard['chartSeries'] as List? ?? const <dynamic>[];

    return ListView(
      padding: const EdgeInsets.all(16),
      children: <Widget>[
        _buildManagerAndOfficeIdentityCard(),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: <Widget>[
            if (widget.isHeadOffice && _offices.isNotEmpty)
              DropdownButton<String?>(
                value: _selectedOfficeId,
                hint: const Text('All Offices (Consolidated)'),
                items: <DropdownMenuItem<String?>>[
                  const DropdownMenuItem<String?>(
                      value: null, child: Text('All Offices (Consolidated)')),
                  ..._offices.map((o) => DropdownMenuItem<String?>(
                        value: o['_id']?.toString(),
                        child: Text('${o['name']} (${o['officeId'] ?? o['officeCode']})'),
                      )),
                ],
                onChanged: (String? v) {
                  setState(() => _selectedOfficeId = v);
                  _loadAll();
                },
              ),
            for (final String p in const <String>['daily', 'weekly', 'monthly', 'yearly', 'all'])
              ChoiceChip(
                label: Text(p.toUpperCase()),
                selected: _period == p,
                selectedColor: _brandGreen.withValues(alpha: 0.15),
                onSelected: (_) {
                  setState(() => _period = p);
                  _loadAll();
                },
              ),
            const SizedBox(width: 8),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(backgroundColor: _brandGreen, foregroundColor: Colors.white),
              onPressed: _openCreateOfflineOrderDialog,
              icon: const Icon(Icons.add_box_outlined, size: 18),
              label: const Text('Create Offline Delivery'),
            ),
          ],
        ),
        const SizedBox(height: 14),
        if (alerts.isNotEmpty) ...<Widget>[
          for (final dynamic a in alerts)
            Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.amber.shade50,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: Colors.amber.shade300),
              ),
              child: Row(
                children: <Widget>[
                  Icon(Icons.warning_amber_rounded, color: Colors.amber.shade900),
                  const SizedBox(width: 8),
                  Expanded(child: Text('${(a as Map)['message']}', style: TextStyle(color: Colors.amber.shade900, fontWeight: FontWeight.w600))),
                ],
              ),
            ),
          const SizedBox(height: 6),
        ],
        Wrap(
          spacing: 12,
          runSpacing: 12,
          children: <Widget>[
            _kpiCard('Total Deliveries', '${kpis['totalDeliveries'] ?? 0}', Icons.local_shipping_outlined),
            _kpiCard('Online App Orders', '${kpis['onlineOrders'] ?? 0}', Icons.phone_android),
            _kpiCard('Offline Desk/Walk-in', '${kpis['offlineOrders'] ?? 0}', Icons.storefront),
            _kpiCard('Active / Inactive Riders', '${kpis['activeRiders'] ?? 0} / ${kpis['inactiveRiders'] ?? 0}', Icons.two_wheeler),
            _kpiCard('Total Revenue', _naira(kpis['totalRevenue']), Icons.payments_outlined),
            _kpiCard('Collected Payments', _naira(kpis['collectedPayments']), Icons.verified_outlined, accent: Colors.teal.shade700),
            _kpiCard('Outstanding Payments', _naira(kpis['outstandingPayments']), Icons.pending_actions, accent: Colors.orange.shade800),
            _kpiCard('Rider Earnings', _naira(kpis['riderEarnings']), Icons.account_balance_wallet_outlined),
            _kpiCard('Company Earnings', _naira(kpis['companyEarnings']), Icons.business_center_outlined),
            _kpiCard('Total Expenses', _naira(kpis['totalExpenses']), Icons.receipt_long, accent: Colors.red.shade700),
            _kpiCard('Net Profit', _naira(kpis['netProfit']), Icons.trending_up, accent: _brandDark),
          ],
        ),
        const SizedBox(height: 18),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                const Text('Delivery Status Breakdown', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: statusCounts.entries
                      .map((e) => Chip(label: Text('${e.key}: ${e.value}')))
                      .toList(),
                ),
                const Divider(height: 24),
                const Text('Collected Revenue by Payment Method', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 16,
                  runSpacing: 8,
                  children: <Widget>[
                    Text('Cash: ${_naira(payBreakdown['CASH'])}'),
                    Text('POS: ${_naira(payBreakdown['POS'])}'),
                    Text('Bank Transfer: ${_naira(payBreakdown['BANK_TRANSFER'])}'),
                    Text('Wallet: ${_naira(payBreakdown['WALLET'])}'),
                  ],
                ),
              ],
            ),
          ),
        ),
        if (series.isNotEmpty) ...<Widget>[
          const SizedBox(height: 14),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  const Text('Daily Order & Revenue Performance', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
                  const SizedBox(height: 10),
                  for (final dynamic pt in series.reversed.take(10))
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Row(
                        children: <Widget>[
                          SizedBox(width: 96, child: Text('${(pt as Map)['date']}', style: const TextStyle(fontSize: 12))),
                          Expanded(
                            child: LinearProgressIndicator(
                              value: ((pt['orders'] as num? ?? 0) / 20).clamp(0.05, 1.0).toDouble(),
                              color: _brandGreen,
                              backgroundColor: _brandSurface,
                              minHeight: 10,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Text('${pt['orders']} orders • ${_naira(pt['revenue'])}', style: const TextStyle(fontSize: 12)),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }

  Future<void> _openDocumentPreviewDialog(
    Map<String, dynamic> order, {
    required bool initialWaybill,
  }) async {
    bool isWaybill = initialWaybill;
    String paperFormat = 'a4';
    bool busy = false;
    final String orderId = order['_id'].toString();
    final String tracking = order['trackingNumber']?.toString() ?? orderId;
    final Map<String, dynamic>? office = order['officeSnapshot'] is Map
        ? Map<String, dynamic>.from(order['officeSnapshot'] as Map)
        : null;
    final Map<String, dynamic>? mgr = order['managerSnapshot'] is Map
        ? Map<String, dynamic>.from(order['managerSnapshot'] as Map)
        : null;
    final String orderSource = (order['orderSource']?.toString() ?? 'ONLINE_APP').toUpperCase();
    final String orderTypeLabel = orderSource.startsWith('OFFLINE') ? 'OFFLINE ORDER' : 'ONLINE ORDER';

    await showDialog<void>(
      context: context,
      builder: (BuildContext ctx) => StatefulBuilder(
        builder: (BuildContext ctx, StateSetter setDlg) {
          final String docLabel = isWaybill ? 'Waybill' : 'Receipt';
          final String fileName =
              'servicepay-${isWaybill ? 'waybill' : 'receipt'}-${tracking.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_')}-$paperFormat.pdf';

          Future<void> runAction(String mode) async {
            if (busy) return;
            setDlg(() => busy = true);
            try {
              if (mode == 'download') {
                final Uint8List pdf = await _api.getDocumentPdfBytes(
                  orderId,
                  waybill: isWaybill,
                  format: paperFormat,
                );
                final String msg = await downloadDeliveryPdfBytes(pdf, fileName);
                _snack(msg);
              } else if (mode == 'share') {
                final Uint8List pdf = await _api.getDocumentPdfBytes(
                  orderId,
                  waybill: isWaybill,
                  format: paperFormat,
                );
                final String msg = await shareDeliveryPdfBytes(
                  pdf,
                  fileName,
                  title: 'ServicePay Delivery $docLabel - $tracking',
                  text: 'ServicePay Delivery $docLabel for tracking $tracking',
                );
                _snack(msg);
              } else if (mode == 'print') {
                final String html = await _api.getDocumentHtml(
                  orderId,
                  waybill: isWaybill,
                  format: paperFormat,
                );
                final String msg = await printDeliveryHtml(html);
                _snack(msg);
              }
            } catch (e) {
              _snack(e.toString(), error: true);
            } finally {
              if (ctx.mounted) setDlg(() => busy = false);
            }
          }

          return AlertDialog(
            title: Row(
              children: <Widget>[
                const Icon(Icons.receipt_long, color: _brandGreen),
                const SizedBox(width: 8),
                Expanded(child: Text('ServicePay Delivery $docLabel — $tracking')),
              ],
            ),
            content: SizedBox(
              width: 520,
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: <Widget>[
                        ChoiceChip(
                          label: const Text('Receipt'),
                          selected: !isWaybill,
                          onSelected: busy ? null : (_) => setDlg(() => isWaybill = false),
                        ),
                        ChoiceChip(
                          label: const Text('Waybill'),
                          selected: isWaybill,
                          onSelected: busy ? null : (_) => setDlg(() => isWaybill = true),
                        ),
                        const SizedBox(width: 8),
                        ChoiceChip(
                          label: const Text('A4 Paper'),
                          selected: paperFormat == 'a4',
                          onSelected: busy ? null : (_) => setDlg(() => paperFormat = 'a4'),
                        ),
                        ChoiceChip(
                          label: const Text('80mm Thermal'),
                          selected: paperFormat == '80mm',
                          onSelected: busy ? null : (_) => setDlg(() => paperFormat = '80mm'),
                        ),
                        ChoiceChip(
                          label: const Text('58mm Thermal'),
                          selected: paperFormat == '58mm',
                          onSelected: busy ? null : (_) => setDlg(() => paperFormat = '58mm'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: _brandSurface,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: _brandGreen.withValues(alpha: 0.3)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            'SERVICEPAY DELIVERY ${docLabel.toUpperCase()} (${paperFormat.toUpperCase()})',
                            style: const TextStyle(fontWeight: FontWeight.w800, color: _brandDark),
                          ),
                          const SizedBox(height: 4),
                          Text('Tracking #: $tracking  •  Type: $orderTypeLabel'),
                          if (office != null && (office['name']?.toString().isNotEmpty == true))
                            Text('Office: ${office['name']} (${office['officeCode'] ?? ''}) — ${office['address'] ?? ''} • Tel: ${office['contactPhone'] ?? ''}'),
                          if (mgr != null && (mgr['fullName']?.toString().isNotEmpty == true))
                            Text('Delivery Manager: ${mgr['fullName']}'),
                          const Divider(height: 16),
                          Text('Sender: ${order['senderName']} (${order['senderPhone']})'),
                          Text('Pickup: ${order['pickupAddress']} (${order['pickupState'] ?? ''})'),
                          const SizedBox(height: 4),
                          Text('Receiver: ${order['receiverName']} (${order['receiverPhone']})'),
                          Text('Delivery: ${order['deliveryAddress']} (${order['deliveryState'] ?? ''})'),
                          const Divider(height: 16),
                          Text(
                            'Charges: ${_naira(order['deliveryFee'])}  •  Payment: ${order['paymentStatus']} (${order['paymentMethod'] ?? 'WALLET'})',
                            style: const TextStyle(fontWeight: FontWeight.w700, color: _brandDark),
                          ),
                          Text('Status: ${order['status']}  •  Tracking QR included in PDF & Print'),
                        ],
                      ),
                    ),
                    if (busy) ...<Widget>[
                      const SizedBox(height: 12),
                      const LinearProgressIndicator(color: _brandGreen),
                    ],
                  ],
                ),
              ),
            ),
            actions: <Widget>[
              TextButton(
                onPressed: busy ? null : () => Navigator.pop(ctx),
                child: const Text('Close'),
              ),
              OutlinedButton.icon(
                onPressed: busy ? null : () => runAction('print'),
                icon: const Icon(Icons.print_outlined, size: 18),
                label: const Text('Print'),
              ),
              OutlinedButton.icon(
                onPressed: busy ? null : () => runAction('share'),
                icon: const Icon(Icons.share_outlined, size: 18),
                label: const Text('Share PDF'),
              ),
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(backgroundColor: _brandGreen, foregroundColor: Colors.white),
                onPressed: busy ? null : () => runAction('download'),
                icon: const Icon(Icons.download_outlined, size: 18),
                label: const Text('Download PDF'),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildOrdersTab() {
    return Column(
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.all(12),
          child: Wrap(
            spacing: 10,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: <Widget>[
              SizedBox(
                width: 240,
                child: TextField(
                  decoration: const InputDecoration(
                    hintText: 'Search tracking #, sender, receiver...',
                    prefixIcon: Icon(Icons.search),
                    isDense: true,
                    border: OutlineInputBorder(),
                  ),
                  onSubmitted: (v) {
                    setState(() => _orderSearch = v);
                    _loadAll();
                  },
                ),
              ),
              DropdownButton<String>(
                value: _orderStatus,
                items: const <String>['ALL', 'PENDING', 'ASSIGNED', 'ACCEPTED', 'PICKED_UP', 'IN_TRANSIT', 'DELIVERED', 'FAILED', 'RETURNED', 'CANCELLED']
                    .map((s) => DropdownMenuItem(value: s, child: Text('Status: $s')))
                    .toList(),
                onChanged: (v) {
                  setState(() => _orderStatus = v ?? 'ALL');
                  _loadAll();
                },
              ),
              DropdownButton<String>(
                value: _orderSource,
                items: const <String>['ALL', 'ONLINE_APP', 'OFFLINE_WALK_IN', 'OFFLINE_OFFICE', 'OFFLINE_PHONE']
                    .map((s) => DropdownMenuItem(value: s, child: Text('Source: $s')))
                    .toList(),
                onChanged: (v) {
                  setState(() => _orderSource = v ?? 'ALL');
                  _loadAll();
                },
              ),
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(backgroundColor: _brandGreen, foregroundColor: Colors.white),
                onPressed: _openCreateOfflineOrderDialog,
                icon: const Icon(Icons.add),
                label: const Text('Create Offline Delivery'),
              ),
            ],
          ),
        ),
        Expanded(
          child: _orders.isEmpty
              ? const Center(child: Text('No delivery orders match the current filter.'))
              : ListView.separated(
                  padding: const EdgeInsets.all(12),
                  itemCount: _orders.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 8),
                  itemBuilder: (_, int i) {
                    final Map<String, dynamic> o = _orders[i];
                    final bool unpaidOffline =
                        o['paymentStatus'] != 'PAID' && o['paymentMethod'] != 'WALLET' && o['status'] != 'CANCELLED';
                    return Card(
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Row(
                              children: <Widget>[
                                Expanded(
                                  child: Text(
                                    '${o['trackingNumber']} • ${o['orderSource'] ?? 'ONLINE_APP'} • ${o['deliveryScope'] ?? 'INTRASTATE'}',
                                    style: const TextStyle(fontWeight: FontWeight.bold, color: _brandDark),
                                  ),
                                ),
                                Chip(label: Text('${o['status']}')),
                                const SizedBox(width: 6),
                                Chip(label: Text('${o['paymentStatus']} (${o['paymentMethod'] ?? 'WALLET'})')),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Text('From: ${o['senderName']} (${o['senderPhone']}) — ${o['pickupAddress']} (${o['pickupState'] ?? ''})'),
                            Text('To: ${o['receiverName']} (${o['receiverPhone']}) — ${o['deliveryAddress']} (${o['deliveryState'] ?? ''})'),
                            Text('Parcel: ${o['packageName']} • Fee: ${_naira(o['deliveryFee'])} • Rider: ${(o['riderName']?.toString().isNotEmpty == true) ? o['riderName'] : 'Unassigned'}'),
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 8,
                              runSpacing: 6,
                              children: <Widget>[
                                if (unpaidOffline)
                                  OutlinedButton.icon(
                                    onPressed: () => _confirmPaymentDialog(o),
                                    icon: const Icon(Icons.verified, size: 16),
                                    label: const Text('Confirm Payment'),
                                  ),
                                OutlinedButton.icon(
                                  onPressed: () => _updateStatusDialog(o),
                                  icon: const Icon(Icons.sync_alt, size: 16),
                                  label: const Text('Update Status / POD'),
                                ),
                                if (!<String>['DELIVERED', 'CANCELLED']
                                    .contains(o['status']?.toString().toUpperCase()))
                                  OutlinedButton.icon(
                                    style: OutlinedButton.styleFrom(
                                      foregroundColor: const Color(0xFFB91C1C),
                                      side: const BorderSide(color: Color(0xFFDC2626)),
                                    ),
                                    onPressed: () => _rejectProhibitedDialog(o),
                                    icon: const Icon(Icons.block_rounded, size: 16),
                                    label: const Text('Reject Prohibited'),
                                  ),
                                OutlinedButton.icon(
                                  onPressed: () async {
                                    await Clipboard.setData(ClipboardData(text: o['trackingUrl']?.toString() ?? ''));
                                    _snack('Tracking link copied: ${o['trackingUrl']}');
                                  },
                                  icon: const Icon(Icons.link, size: 16),
                                  label: const Text('Copy Tracking Link'),
                                ),
                                OutlinedButton.icon(
                                  onPressed: () => _openDocumentPreviewDialog(o, initialWaybill: false),
                                  icon: const Icon(Icons.receipt, size: 16),
                                  label: const Text('Receipt (PDF/Print/Share)'),
                                ),
                                OutlinedButton.icon(
                                  onPressed: () => _openDocumentPreviewDialog(o, initialWaybill: true),
                                  icon: const Icon(Icons.description_outlined, size: 16),
                                  label: const Text('Waybill (PDF/Print/Share)'),
                                ),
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

  Widget _buildRidersTab() {
    final Map<String, dynamic> identity = Map<String, dynamic>.from(
      _dashboard['identity'] as Map? ?? const <String, dynamic>{},
    );
    final dynamic rawOffice = _dashboard['assignedOffice'] ?? identity['office'];
    final Map<String, dynamic>? assignedOffice = rawOffice is Map
        ? Map<String, dynamic>.from(rawOffice)
        : null;
    return AdminDeliveryCenterRidersTab(
      api: _api,
      riders: _riders,
      offices: _offices,
      isHeadOffice: widget.isHeadOffice,
      assignedOffice: assignedOffice,
      period: _period,
      onPeriodChanged: (String nextPeriod) {
        setState(() => _period = nextPeriod);
        _loadAll();
      },
      onRefresh: _loadAll,
      onMessage: _snack,
    );
  }

  Widget _buildFinancialsTab() {
    final TextEditingController expAmt = TextEditingController();
    final TextEditingController expDesc = TextEditingController();
    final TextEditingController expRef = TextEditingController();
    final TextEditingController countedCash = TextEditingController();
    final TextEditingController recNotes = TextEditingController();
    String expCat = 'FUEL';

    return ListView(
      padding: const EdgeInsets.all(14),
      children: <Widget>[
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                const Text('Pricing & Commission Control Status', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
                const SizedBox(height: 6),
                Text('Global Commission System: ${(_pricing['commissionControl'] as Map?)?['enabled'] == true ? 'ACTIVE' : 'PAUSED (Preserved — Head Office controlled)'}'),
                Text('Supported Pricing Models: ${(_pricing['pricingModelsSupported'] as List? ?? const <dynamic>[]).join(', ')}'),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                const Text('Record Delivery Expense', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 10,
                  runSpacing: 8,
                  children: <Widget>[
                    SizedBox(
                      width: 170,
                      child: DropdownButtonFormField<String>(
                        // ignore: deprecated_member_use
                        value: expCat,
                        decoration: const InputDecoration(labelText: 'Category'),
                        items: const <String>['FUEL', 'MAINTENANCE', 'PACKAGING', 'OFFICE', 'OTHER']
                            .map((c) => DropdownMenuItem(value: c, child: Text(c)))
                            .toList(),
                        onChanged: (v) => expCat = v ?? expCat,
                      ),
                    ),
                    SizedBox(width: 140, child: TextField(controller: expAmt, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Amount (₦)'))),
                    SizedBox(width: 240, child: TextField(controller: expDesc, decoration: const InputDecoration(labelText: 'Description'))),
                    SizedBox(width: 160, child: TextField(controller: expRef, decoration: const InputDecoration(labelText: 'Receipt Ref'))),
                    ElevatedButton(
                      style: ElevatedButton.styleFrom(backgroundColor: _brandGreen, foregroundColor: Colors.white),
                      onPressed: () async {
                        try {
                          await _api.recordExpense(<String, dynamic>{
                            'category': expCat,
                            'amount': double.tryParse(expAmt.text.trim()) ?? 0,
                            'description': expDesc.text.trim(),
                            'reference': expRef.text.trim(),
                          });
                          _snack('Expense recorded.');
                          await _loadAll();
                        } catch (e) {
                          _snack(e.toString(), error: true);
                        }
                      },
                      child: const Text('Save Expense'),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                for (final Map<String, dynamic> ex in _expenses.take(8))
                  ListTile(
                    dense: true,
                    title: Text('${ex['category']} — ${_naira(ex['amount'])} (${ex['description']})'),
                    subtitle: Text('Ref: ${ex['reference'] ?? 'N/A'} • ${ex['incurredAt']}'),
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                const Text('Daily Cash Reconciliation', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 10,
                  runSpacing: 8,
                  children: <Widget>[
                    SizedBox(width: 180, child: TextField(controller: countedCash, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Counted Cash Today (₦)'))),
                    SizedBox(width: 280, child: TextField(controller: recNotes, decoration: const InputDecoration(labelText: 'Reconciliation Notes'))),
                    ElevatedButton(
                      style: ElevatedButton.styleFrom(backgroundColor: _brandGreen, foregroundColor: Colors.white),
                      onPressed: () async {
                        try {
                          await _api.submitReconciliation(<String, dynamic>{
                            'countedCash': double.tryParse(countedCash.text.trim()) ?? 0,
                            'notes': recNotes.text.trim(),
                          });
                          _snack('Daily cash reconciliation submitted.');
                          await _loadAll();
                        } catch (e) {
                          _snack(e.toString(), error: true);
                        }
                      },
                      child: const Text('Submit Reconciliation'),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                for (final Map<String, dynamic> rec in _reconciliations.take(8))
                  ListTile(
                    dense: true,
                    title: Text('${rec['dateKey']} — Expected ${_naira(rec['expectedCash'])} | Counted ${_naira(rec['countedCash'])} | Variance ${_naira(rec['variance'])}'),
                    subtitle: Text('POS: ${_naira(rec['posTotal'])} • Transfer: ${_naira(rec['bankTransferTotal'])} • Wallet: ${_naira(rec['walletTotal'])}'),
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                const Text('Recent Delivery Audit Trail', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
                for (final Map<String, dynamic> log in _auditLogs.take(10))
                  ListTile(
                    dense: true,
                    title: Text('${log['action']} — ${log['summary']}'),
                    subtitle: Text('${log['actorRole']} • ${log['createdAt']}'),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildReportsTab() {
    final List<dynamic> rankings = _analytics['riderRankings'] as List? ?? const <dynamic>[];
    final Map<String, dynamic> byState = Map<String, dynamic>.from(_analytics['byState'] as Map? ?? const <String, dynamic>{});
    return ListView(
      padding: const EdgeInsets.all(14),
      children: <Widget>[
        Row(
          children: <Widget>[
            Expanded(
              child: Text(
                'Orders: ${_analytics['totalOrders'] ?? 0} • Completion Rate: ${_analytics['completionRate'] ?? 0}% • Avg Duration: ${_analytics['averageDeliveryMinutes'] ?? 0} mins',
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(backgroundColor: _brandGreen, foregroundColor: Colors.white),
              onPressed: () async {
                try {
                  final String csv = await _api.exportOrdersCsv(period: _period);
                  await Clipboard.setData(ClipboardData(text: csv));
                  _snack('CSV report copied to clipboard (${csv.split('\n').length - 1} rows).');
                } catch (e) {
                  _snack(e.toString(), error: true);
                }
              },
              icon: const Icon(Icons.download),
              label: const Text('Export CSV'),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                const Text('Performance by State', style: TextStyle(fontWeight: FontWeight.bold)),
                for (final MapEntry<String, dynamic> e in byState.entries)
                  ListTile(
                    dense: true,
                    title: Text(e.key),
                    trailing: Text('${(e.value as Map)['count']} orders • ${(e.value as Map)['delivered']} delivered • ${_naira((e.value as Map)['paidRevenue'])}'),
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                const Text('Rider Performance Rankings', style: TextStyle(fontWeight: FontWeight.bold)),
                if (rankings.isEmpty) const Padding(padding: EdgeInsets.all(8), child: Text('No rider delivery rankings yet.')),
                for (final dynamic r in rankings)
                  ListTile(
                    dense: true,
                    title: Text('${(r as Map)['riderName']}'),
                    trailing: Text('${r['delivered']}/${r['assigned']} (${r['completionRate']}%) • ${_naira(r['revenue'])}'),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildSupportTab() {
    final TextEditingController name = TextEditingController();
    final TextEditingController phone = TextEditingController();
    final TextEditingController trk = TextEditingController();
    final TextEditingController desc = TextEditingController();
    String category = 'DELAY';

    return ListView(
      padding: const EdgeInsets.all(14),
      children: <Widget>[
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                const Text('Log Delivery Customer Complaint / Parcel Issue', style: TextStyle(fontWeight: FontWeight.bold)),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 10,
                  runSpacing: 8,
                  children: <Widget>[
                    SizedBox(width: 180, child: TextField(controller: name, decoration: const InputDecoration(labelText: 'Customer Name *'))),
                    SizedBox(width: 160, child: TextField(controller: phone, decoration: const InputDecoration(labelText: 'Phone *'))),
                    SizedBox(width: 180, child: TextField(controller: trk, decoration: const InputDecoration(labelText: 'Tracking # (optional)'))),
                    SizedBox(
                      width: 190,
                      child: DropdownButtonFormField<String>(
                        // ignore: deprecated_member_use
                        value: category,
                        decoration: const InputDecoration(labelText: 'Category'),
                        items: const <String>['DELAY', 'MISSING_PARCEL', 'DAMAGED_PARCEL', 'RIDER_BEHAVIOR', 'PAYMENT_DISPUTE', 'OTHER']
                            .map((c) => DropdownMenuItem(value: c, child: Text(c)))
                            .toList(),
                        onChanged: (v) => category = v ?? category,
                      ),
                    ),
                    SizedBox(width: 300, child: TextField(controller: desc, decoration: const InputDecoration(labelText: 'Issue Description *'))),
                    ElevatedButton(
                      style: ElevatedButton.styleFrom(backgroundColor: _brandGreen, foregroundColor: Colors.white),
                      onPressed: () async {
                        try {
                          await _api.createComplaint(<String, dynamic>{
                            'customerName': name.text.trim(),
                            'customerPhone': phone.text.trim(),
                            'trackingNumber': trk.text.trim(),
                            'category': category,
                            'description': desc.text.trim(),
                          });
                          _snack('Complaint logged.');
                          await _loadAll();
                        } catch (e) {
                          _snack(e.toString(), error: true);
                        }
                      },
                      child: const Text('Log Complaint'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text('Delivery Office Support Tickets (${_supportTickets.length})', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
                const SizedBox(height: 6),
                if (_supportTickets.isEmpty)
                  const Text('No Delivery Manager support tickets submitted yet.')
                else
                  for (final Map<String, dynamic> t in _supportTickets)
                    Card(
                      margin: const EdgeInsets.only(bottom: 8),
                      elevation: 0,
                      color: const Color(0xFFF7FBF9),
                      child: Padding(
                        padding: const EdgeInsets.all(10),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Text(
                              '${t['ticketNumber']} • ${t['officeName'] ?? t['officeCode'] ?? 'Office'} • ${t['category']} (${t['priority']}) — ${t['status']}',
                              style: const TextStyle(fontWeight: FontWeight.bold),
                            ),
                            Text('${t['subject']}: ${t['description']}'),
                            if ((t['replies'] as List?)?.isNotEmpty == true)
                              for (final dynamic r in (t['replies'] as List))
                                Text('[${(r as Map)['actorRole']}] ${r['actorName']}: ${r['message']}', style: const TextStyle(fontSize: 12, color: _brandDark)),
                            const SizedBox(height: 6),
                            Wrap(
                              spacing: 8,
                              children: <Widget>[
                                OutlinedButton(
                                  onPressed: () async {
                                    final TextEditingController msg = TextEditingController();
                                    String st = 'IN_PROGRESS';
                                    final bool? ok = await showDialog<bool>(
                                      context: context,
                                      builder: (BuildContext ctx) => StatefulBuilder(
                                        builder: (BuildContext ctx, StateSetter setDlg) => AlertDialog(
                                          title: Text('Reply to ${t['ticketNumber']}'),
                                          content: Column(
                                            mainAxisSize: MainAxisSize.min,
                                            children: <Widget>[
                                              DropdownButtonFormField<String>(
                                                // ignore: deprecated_member_use
                                                value: st,
                                                decoration: const InputDecoration(labelText: 'Update Status'),
                                                items: const <String>['IN_PROGRESS', 'WAITING_ON_OFFICE', 'RESOLVED', 'CLOSED']
                                                    .map((s) => DropdownMenuItem(value: s, child: Text(s)))
                                                    .toList(),
                                                onChanged: (v) => setDlg(() => st = v ?? st),
                                              ),
                                              TextField(controller: msg, maxLines: 3, decoration: const InputDecoration(labelText: 'Head Office Response *')),
                                            ],
                                          ),
                                          actions: <Widget>[
                                            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
                                            ElevatedButton(
                                              style: ElevatedButton.styleFrom(backgroundColor: _brandGreen, foregroundColor: Colors.white),
                                              onPressed: () async {
                                                try {
                                                  await _api.replySupportTicket(t['_id'].toString(), msg.text.trim(), status: st);
                                                  if (ctx.mounted) Navigator.pop(ctx, true);
                                                  _snack('Reply sent to ${t['officeName'] ?? 'office'}.');
                                                } catch (e) {
                                                  _snack(e.toString(), error: true);
                                                }
                                              },
                                              child: const Text('Send Reply'),
                                            ),
                                          ],
                                        ),
                                      ),
                                    );
                                    if (ok == true) await _loadAll();
                                  },
                                  child: const Text('Reply / Resolve'),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        for (final Map<String, dynamic> c in _complaints)
          Card(
            child: ListTile(
              title: Text('${c['complaintNumber']} • ${c['category']} (${c['status']})'),
              subtitle: Text('${c['customerName']} (${c['customerPhone']}) • Tracking: ${c['trackingNumber'] ?? 'N/A'}\n${c['description']}'),
              isThreeLine: true,
              trailing: Wrap(
                spacing: 6,
                children: <Widget>[
                  if (c['status'] != 'ESCALATED' && c['status'] != 'RESOLVED')
                    OutlinedButton(
                      onPressed: () async {
                        await _api.updateComplaint(c['_id'].toString(), <String, dynamic>{'status': 'ESCALATED', 'note': 'Escalated to Head Office'});
                        await _loadAll();
                      },
                      child: const Text('Escalate'),
                    ),
                  if (c['status'] != 'RESOLVED')
                    ElevatedButton(
                      style: ElevatedButton.styleFrom(backgroundColor: _brandGreen, foregroundColor: Colors.white),
                      onPressed: () async {
                        await _api.updateComplaint(c['_id'].toString(), <String, dynamic>{'status': 'RESOLVED', 'resolutionNote': 'Resolved by Delivery Manager'});
                        await _loadAll();
                      },
                      child: const Text('Resolve'),
                    ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  Future<void> _openOfficeDialog({Map<String, dynamic>? existing}) async {
    final bool? ok = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => AdminDeliveryOfficeDialog(
        api: _api,
        existing: existing,
        onSuccessMessage: (String msg) => _snack(msg),
      ),
    );
    if (ok == true) await _loadAll();
  }

  Future<void> _openAssignManagerToOfficeDialog(Map<String, dynamic> office) async {
    if (_managers.isEmpty) {
      _snack('No Delivery Manager accounts found yet. Create a Delivery Manager in the Managers tab first.', error: true);
      return;
    }
    String selectedManagerId = office['managerId'] is Map
        ? '${(office['managerId'] as Map)['_id'] ?? ''}'
        : _managers.first['_id'].toString();
    if (!_managers.any((m) => '${m['_id']}' == selectedManagerId)) {
      selectedManagerId = _managers.first['_id'].toString();
    }
    final TextEditingController reasonCtrl = TextEditingController();
    bool busy = false;

    final bool? ok = await showDialog<bool>(
      context: context,
      builder: (BuildContext ctx) => StatefulBuilder(
        builder: (BuildContext ctx, StateSetter setDlg) => AlertDialog(
          title: Text('Assign Delivery Manager — ${office['name']}'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              DropdownButtonFormField<String>(
                // ignore: deprecated_member_use
                value: selectedManagerId,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Select Delivery Manager *'),
                items: _managers
                    .map((m) => DropdownMenuItem<String>(
                          value: '${m['_id']}',
                          child: Text('${m['fullName'] ?? m['email']} (${m['managerCode'] ?? m['phone'] ?? ''})'),
                        ))
                    .toList(),
                onChanged: busy ? null : (v) => setDlg(() => selectedManagerId = v ?? selectedManagerId),
              ),
              const SizedBox(height: 8),
              TextField(controller: reasonCtrl, enabled: !busy, decoration: const InputDecoration(labelText: 'Assignment Note (optional)')),
            ],
          ),
          actions: <Widget>[
            TextButton(onPressed: busy ? null : () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: _brandGreen, foregroundColor: Colors.white),
              onPressed: busy
                  ? null
                  : () async {
                      setDlg(() => busy = true);
                      try {
                        await _api.assignOfficeManager(
                          office['_id'].toString(),
                          selectedManagerId,
                          reason: reasonCtrl.text.trim(),
                        );
                        if (ctx.mounted) Navigator.pop(ctx, true);
                        _snack('Delivery Manager assigned to ${office['name']}.');
                      } catch (e) {
                        setDlg(() => busy = false);
                        _snack(e.toString(), error: true);
                      }
                    },
              child: Text(busy ? 'Assigning...' : 'Assign Manager'),
            ),
          ],
        ),
      ),
    );
    if (ok == true) await _loadAll();
  }

  Future<void> _openAssignRiderToOfficeDialog(Map<String, dynamic> office) async {
    if (_riders.isEmpty) {
      _snack('No riders found yet. Use the Riders tab to create a rider for ${office['name']}.', error: true);
      return;
    }
    String selectedRiderId = _riders.first['_id'].toString();
    final TextEditingController reasonCtrl = TextEditingController(text: 'Assigned to ${office['name']}');
    bool busy = false;

    final bool? ok = await showDialog<bool>(
      context: context,
      builder: (BuildContext ctx) => StatefulBuilder(
        builder: (BuildContext ctx, StateSetter setDlg) => AlertDialog(
          title: Text('Assign Rider to ${office['name']}'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              DropdownButtonFormField<String>(
                // ignore: deprecated_member_use
                value: selectedRiderId,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Select Rider *'),
                items: _riders
                    .map((r) => DropdownMenuItem<String>(
                          value: '${r['_id']}',
                          child: Text('${r['fullName']} (${r['riderId'] ?? r['phone'] ?? ''})'),
                        ))
                    .toList(),
                onChanged: busy ? null : (v) => setDlg(() => selectedRiderId = v ?? selectedRiderId),
              ),
              const SizedBox(height: 8),
              TextField(controller: reasonCtrl, enabled: !busy, decoration: const InputDecoration(labelText: 'Assignment Reason')),
            ],
          ),
          actions: <Widget>[
            TextButton(onPressed: busy ? null : () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: _brandGreen, foregroundColor: Colors.white),
              onPressed: busy
                  ? null
                  : () async {
                      setDlg(() => busy = true);
                      try {
                        await _api.transferRiderBetweenOffices(
                          selectedRiderId,
                          targetOfficeId: office['_id'].toString(),
                          reason: reasonCtrl.text.trim(),
                        );
                        if (ctx.mounted) Navigator.pop(ctx, true);
                        _snack('Rider assigned to ${office['name']}.');
                      } catch (e) {
                        setDlg(() => busy = false);
                        _snack(e.toString(), error: true);
                      }
                    },
              child: Text(busy ? 'Assigning...' : 'Assign Rider'),
            ),
          ],
        ),
      ),
    );
    if (ok == true) await _loadAll();
  }

  Future<void> _openOfficePerformanceDialog(Map<String, dynamic> office) async {
    final List<dynamic> compRows = _officeComparison['offices'] as List? ?? const <dynamic>[];
    final String code = '${office['officeId'] ?? office['officeCode'] ?? ''}';
    Map<String, dynamic>? row;
    for (final dynamic item in compRows) {
      if (item is Map && ('${item['officeId']}' == code || '${item['_id']}' == '${office['_id']}')) {
        row = Map<String, dynamic>.from(item);
        break;
      }
    }
    await showDialog<void>(
      context: context,
      builder: (BuildContext ctx) => AlertDialog(
        title: Text('Office Performance — ${office['name']}'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text('Office ID: $code • ${office['lga']}, ${office['state']}', style: const TextStyle(fontWeight: FontWeight.w600)),
            const SizedBox(height: 10),
            Text('Total Orders: ${row?['totalOrders'] ?? 0} (Online: ${row?['onlineOrders'] ?? 0}, Offline: ${row?['offlineOrders'] ?? 0})'),
            Text('Riders: ${row?['activeRiders'] ?? 0} active / ${row?['ridersCount'] ?? 0} total'),
            Text('Completion Rate: ${row?['completionRate'] ?? 0}%'),
            Text('Revenue: ${_naira(row?['totalRevenue'] ?? 0)}'),
            Text('Expenses: ${_naira(row?['totalExpenses'] ?? 0)}'),
          ],
        ),
        actions: <Widget>[
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Close')),
        ],
      ),
    );
  }

  Future<void> _openTransferManagerDialog(Map<String, dynamic> manager) async {
    if (_offices.isEmpty) {
      _snack('Create at least one Delivery Office first.', error: true);
      return;
    }
    String targetOfficeId = _offices.first['_id'].toString();
    final TextEditingController reasonCtrl = TextEditingController();
    final bool? ok = await showDialog<bool>(
      context: context,
      builder: (BuildContext ctx) => StatefulBuilder(
        builder: (BuildContext ctx, StateSetter setDlg) => AlertDialog(
          title: Text('Assign / Transfer Office — ${manager['fullName'] ?? manager['email']}'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              DropdownButtonFormField<String>(
                // ignore: deprecated_member_use
                value: targetOfficeId,
                decoration: const InputDecoration(labelText: 'Target Delivery Office'),
                items: _offices
                    .map((o) => DropdownMenuItem<String>(
                          value: o['_id'].toString(),
                          child: Text('${o['name']} (${o['officeId'] ?? o['officeCode']})'),
                        ))
                    .toList(),
                onChanged: (v) => setDlg(() => targetOfficeId = v ?? targetOfficeId),
              ),
              const SizedBox(height: 8),
              TextField(controller: reasonCtrl, decoration: const InputDecoration(labelText: 'Transfer / Assignment Reason')),
            ],
          ),
          actions: <Widget>[
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: _brandGreen, foregroundColor: Colors.white),
              onPressed: () async {
                try {
                  await _api.transferManagerToOffice(
                    manager['_id'].toString(),
                    targetOfficeId,
                    reason: reasonCtrl.text.trim(),
                  );
                  if (ctx.mounted) Navigator.pop(ctx, true);
                  _snack('Manager office assignment updated (historical orders preserved).');
                } catch (e) {
                  _snack(e.toString(), error: true);
                }
              },
              child: const Text('Confirm Transfer'),
            ),
          ],
        ),
      ),
    );
    if (ok == true) await _loadAll();
  }

  Widget _buildOfficesTab() {
    final List<dynamic> compRows =
        _officeComparison['offices'] as List? ?? const <dynamic>[];
    return ListView(
      padding: const EdgeInsets.all(14),
      children: <Widget>[
        Row(
          children: <Widget>[
            const Expanded(
              child: Text('Head Office: Delivery Offices & Performance Comparison',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
            ),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                  backgroundColor: _brandGreen, foregroundColor: Colors.white),
              onPressed: () => _openOfficeDialog(),
              icon: const Icon(Icons.add_business),
              label: const Text('Create Delivery Office'),
            ),
          ],
        ),
        const SizedBox(height: 12),
        if (_offices.isEmpty)
          const Card(
            child: Padding(
              padding: EdgeInsets.all(16),
              child: Text('No delivery offices created yet. Click "Create Delivery Office" to add your first office.'),
            ),
          ),
        for (final Map<String, dynamic> o in _offices)
          Card(
            margin: const EdgeInsets.only(bottom: 10),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      CircleAvatar(
                        backgroundColor: o['status'] == 'ACTIVE' ? _brandGreen : Colors.grey,
                        child: const Icon(Icons.business, color: Colors.white),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Text(
                              '${o['name']} (${o['officeId'] ?? o['officeCode']})',
                              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                            ),
                            Text(
                              '${o['address']} • ${o['lga']}, ${o['state']} • Tel: ${o['contactPhone']}',
                              style: const TextStyle(fontSize: 12.5, color: Colors.black54),
                            ),
                          ],
                        ),
                      ),
                      Chip(
                        label: Text('${o['status']}', style: const TextStyle(color: Colors.white, fontSize: 11)),
                        backgroundColor: o['status'] == 'ACTIVE' ? _brandGreen : Colors.grey,
                        visualDensity: VisualDensity.compact,
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Manager: ${o['managerId'] is Map ? '${(o['managerId'] as Map)['fullName'] ?? (o['managerId'] as Map)['email']} (${(o['managerId'] as Map)['managerCode'] ?? ''})' : 'Unassigned'}',
                    style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w500),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: <Widget>[
                      ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(backgroundColor: _brandGreen, foregroundColor: Colors.white),
                        onPressed: () => _openAssignManagerToOfficeDialog(o),
                        icon: const Icon(Icons.person_add_alt, size: 16),
                        label: const Text('Assign Delivery Manager'),
                      ),
                      OutlinedButton.icon(
                        onPressed: () => _openAssignRiderToOfficeDialog(o),
                        icon: const Icon(Icons.two_wheeler, size: 16),
                        label: const Text('Assign Riders'),
                      ),
                      OutlinedButton.icon(
                        onPressed: () => _openOfficeDialog(existing: o),
                        icon: const Icon(Icons.edit, size: 16),
                        label: const Text('Edit Office'),
                      ),
                      OutlinedButton(
                        onPressed: () async {
                          try {
                            final String next = o['status'] == 'ACTIVE' ? 'INACTIVE' : 'ACTIVE';
                            await _api.updateOffice(o['_id'].toString(), <String, dynamic>{'status': next});
                            _snack('Office "${o['name']}" status updated to $next.');
                            await _loadAll();
                          } catch (e) {
                            _snack(e.toString(), error: true);
                          }
                        },
                        child: Text(o['status'] == 'ACTIVE' ? 'Deactivate' : 'Activate'),
                      ),
                      TextButton.icon(
                        onPressed: () => _openOfficePerformanceDialog(o),
                        icon: const Icon(Icons.insights, size: 16),
                        label: const Text('View Office Performance'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        if (compRows.isNotEmpty) ...<Widget>[
          const SizedBox(height: 14),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  const Text('Office Performance Comparison',
                      style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
                  const SizedBox(height: 8),
                  for (final dynamic row in compRows)
                    ListTile(
                      dense: true,
                      title: Text('${(row as Map)['name']} (${row['officeId']}) — Mgr: ${row['managerName']}'),
                      subtitle: Text(
                        'Orders: ${row['totalOrders']} (Online: ${row['onlineOrders']}, Offline: ${row['offlineOrders']}) • Riders: ${row['activeRiders']}/${row['ridersCount']} • Completion: ${row['completionRate']}%',
                      ),
                      trailing: Text(
                        'Rev ${_naira(row['revenue'])}\nNet ${_naira(row['netProfit'])}',
                        textAlign: TextAlign.right,
                        style: const TextStyle(fontWeight: FontWeight.bold, color: _brandDark),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildManagersTab() {
    return ListView(
      padding: const EdgeInsets.all(14),
      children: <Widget>[
        Row(
          children: <Widget>[
            const Expanded(
              child: Text('Head Office: Delivery Managers & Assigned Territories', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
            ),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(backgroundColor: _brandGreen, foregroundColor: Colors.white),
              onPressed: _openCreateManagerDialog,
              icon: const Icon(Icons.person_add),
              label: const Text('Create Delivery Manager'),
            ),
          ],
        ),
        const SizedBox(height: 12),
        if (_managers.isEmpty)
          const Card(
            child: Padding(
              padding: EdgeInsets.all(16),
              child: Text('No DELIVERY_MANAGER accounts created yet. Click "Create Delivery Manager" above to create one and assign their territory.'),
            ),
          ),
        for (final Map<String, dynamic> m in _managers)
          Card(
            child: ListTile(
              leading: CircleAvatar(
                backgroundColor: m['status'] == 'ACTIVE' ? _brandGreen : Colors.grey,
                child: const Icon(Icons.manage_accounts, color: Colors.white),
              ),
              title: Text('${m['fullName'] ?? m['name']} (${m['email']})'),
              subtitle: Text(
                'Status: ${m['status']} • States: ${((m['deliveryTerritory'] as Map?)?['states'] as List? ?? const <dynamic>[]).join(', ')} • '
                'Interstate: ${(m['deliveryTerritory'] as Map?)?['allowInterstate'] != false ? 'Yes' : 'No'} • '
                'Pricing Auth: ${(m['deliveryTerritory'] as Map?)?['canManagePricing'] == true ? 'Yes' : 'No'}',
              ),
              trailing: Wrap(
                spacing: 6,
                children: <Widget>[
                  OutlinedButton(
                    onPressed: () => _openTransferManagerDialog(m),
                    child: const Text('Transfer Office'),
                  ),
                  OutlinedButton(
                    onPressed: () async {
                      final String nextStatus = m['status'] == 'ACTIVE' ? 'SUSPENDED' : 'ACTIVE';
                      await _api.updateDeliveryManagerTerritory(m['_id'].toString(), <String, dynamic>{'status': nextStatus});
                      _snack('Manager status changed to $nextStatus.');
                      await _loadAll();
                    },
                    child: Text(m['status'] == 'ACTIVE' ? 'Deactivate' : 'Activate'),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _brandSurface,
      appBar: AppBar(
        backgroundColor: _brandGreen,
        foregroundColor: Colors.white,
        title: const Text('ServicePay Delivery Management Center'),
        actions: <Widget>[
          IconButton(icon: const Icon(Icons.refresh), onPressed: _loadAll),
        ],
        bottom: TabBar(
          controller: _tabController,
          isScrollable: true,
          indicatorColor: Colors.white,
          labelColor: Colors.white,
          unselectedLabelColor: Colors.white70,
          tabs: <Tab>[
            const Tab(icon: Icon(Icons.dashboard_outlined), text: 'Overview'),
            const Tab(icon: Icon(Icons.local_shipping_outlined), text: 'Orders & Offline'),
            const Tab(icon: Icon(Icons.two_wheeler), text: 'Riders'),
            const Tab(icon: Icon(Icons.account_balance_outlined), text: 'Financials'),
            const Tab(icon: Icon(Icons.analytics_outlined), text: 'Reports'),
            const Tab(icon: Icon(Icons.support_agent), text: 'Support'),
            if (widget.isHeadOffice)
              const Tab(icon: Icon(Icons.business_outlined), text: 'Offices'),
            if (widget.isHeadOffice)
              const Tab(icon: Icon(Icons.admin_panel_settings_outlined), text: 'Managers'),
          ],
        ),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: _brandGreen))
          : _error.isNotEmpty
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Text(_error, style: const TextStyle(color: Colors.red)),
                      const SizedBox(height: 10),
                      ElevatedButton(onPressed: _loadAll, child: const Text('Retry')),
                    ],
                  ),
                )
              : TabBarView(
                  controller: _tabController,
                  children: <Widget>[
                    _buildOverviewTab(),
                    _buildOrdersTab(),
                    _buildRidersTab(),
                    _buildFinancialsTab(),
                    _buildReportsTab(),
                    _buildSupportTab(),
                    if (widget.isHeadOffice) _buildOfficesTab(),
                    if (widget.isHeadOffice) _buildManagersTab(),
                  ],
                ),
    );
  }
}
