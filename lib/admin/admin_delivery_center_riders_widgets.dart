import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import 'admin_delivery_center_api.dart';

const Color _adminGreen = Color(0xFF0B6E4F);
const Color _adminDarkGreen = Color(0xFF074734);

const List<String> _adminVehicleTypes = <String>[
  'MOTORCYCLE',
  'TRICYCLE',
  'BICYCLE',
  'CAR',
  'VAN',
  'TRUCK',
  'OTHER',
];

const List<String> _adminDocTypes = <String>[
  'NIN_SLIP',
  'DRIVERS_LICENSE',
  'VEHICLE_REGISTRATION',
  'UTILITY_BILL',
  'PASSPORT_PHOTO',
  'GUARANTOR_FORM',
  'NATIONAL_ID',
  'OTHER',
];

String _adminNaira(dynamic v) {
  final double n = double.tryParse('${v ?? 0}') ?? 0;
  return '₦${n.toStringAsFixed(2)}';
}

class AdminDeliveryCenterRidersTab extends StatefulWidget {
  const AdminDeliveryCenterRidersTab({
    super.key,
    required this.api,
    required this.riders,
    required this.offices,
    required this.isHeadOffice,
    required this.assignedOffice,
    required this.period,
    required this.onPeriodChanged,
    required this.onRefresh,
    required this.onMessage,
  });

  final AdminDeliveryCenterApi api;
  final List<Map<String, dynamic>> riders;
  final List<Map<String, dynamic>> offices;
  final bool isHeadOffice;
  final Map<String, dynamic>? assignedOffice;
  final String period;
  final ValueChanged<String> onPeriodChanged;
  final Future<void> Function() onRefresh;
  final void Function(String msg, {bool error}) onMessage;

  @override
  State<AdminDeliveryCenterRidersTab> createState() => _AdminDeliveryCenterRidersTabState();
}

class _AdminDeliveryCenterRidersTabState extends State<AdminDeliveryCenterRidersTab> {
  final TextEditingController _searchCtrl = TextEditingController();
  String _search = '';
  String _officeFilter = '';

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  bool get _canCreateRider =>
      widget.isHeadOffice || (widget.assignedOffice != null && widget.assignedOffice!.isNotEmpty);

  Future<void> _contact(String scheme, String phone) async {
    final String cleaned = phone.replaceAll(RegExp(r'\s+'), '');
    if (cleaned.isEmpty) return;
    try {
      await launchUrl(Uri(scheme: scheme, path: cleaned));
    } catch (_) {
      widget.onMessage('Unable to launch $scheme for $cleaned.', error: true);
    }
  }

  Future<void> _openCreateRiderDialog() async {
    if (!_canCreateRider) {
      widget.onMessage(
        'Head Office must assign a Delivery Office before you can create riders.',
        error: true,
      );
      return;
    }
    String selectedOfficeId = widget.isHeadOffice
        ? (widget.offices.isNotEmpty ? '${widget.offices.first['_id']}' : '')
        : '${widget.assignedOffice?['_id'] ?? ''}';

    final TextEditingController nameCtrl = TextEditingController();
    final TextEditingController phoneCtrl = TextEditingController();
    final TextEditingController emailCtrl = TextEditingController();
    final TextEditingController addressCtrl = TextEditingController();
    final TextEditingController ninCtrl = TextEditingController();
    final TextEditingController licenseCtrl = TextEditingController();
    final TextEditingController plateCtrl = TextEditingController();
    final TextEditingController emgNameCtrl = TextEditingController();
    final TextEditingController emgPhoneCtrl = TextEditingController();
    final TextEditingController opLocCtrl = TextEditingController();
    final TextEditingController passcodeCtrl = TextEditingController();
    String vehicleType = 'MOTORCYCLE';
    bool verifyNow = widget.isHeadOffice;
    bool activateNow = true;
    String photoDataUrl = '';
    String photoName = '';
    bool busy = false;

    final bool? ok = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (BuildContext ctx) => StatefulBuilder(
        builder: (BuildContext ctx, StateSetter setDlg) => AlertDialog(
          title: const Text('Create New Delivery Rider'),
          content: SizedBox(
            width: 520,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  if (widget.isHeadOffice)
                    DropdownButtonFormField<String>(
                      // ignore: deprecated_member_use
                      value: selectedOfficeId.isEmpty ? null : selectedOfficeId,
                      decoration: const InputDecoration(labelText: 'Assign to Delivery Office *'),
                      items: widget.offices
                          .map(
                            (o) => DropdownMenuItem<String>(
                              value: '${o['_id']}',
                              child: Text('${o['name']} (${o['officeCode']}) — ${o['state']}'),
                            ),
                          )
                          .toList(),
                      onChanged: (v) => setDlg(() => selectedOfficeId = v ?? ''),
                    ),
                  TextField(controller: nameCtrl, decoration: const InputDecoration(labelText: 'Full Name *')),
                  TextField(controller: phoneCtrl, keyboardType: TextInputType.phone, decoration: const InputDecoration(labelText: 'Phone Number *')),
                  TextField(controller: emailCtrl, decoration: const InputDecoration(labelText: 'Email Address (optional)')),
                  TextField(controller: addressCtrl, decoration: const InputDecoration(labelText: 'Residential Address *')),
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    onPressed: () async {
                      final FilePickerResult? picked = await FilePicker.platform.pickFiles(type: FileType.image, withData: true);
                      final PlatformFile? f = picked?.files.firstOrNull;
                      final Uint8List? bytes = f?.bytes;
                      if (f != null && bytes != null) {
                        if (bytes.length > 350000) {
                          widget.onMessage('Profile photo must be under 350KB.', error: true);
                          return;
                        }
                        final String ext = (f.extension ?? 'jpeg').toLowerCase();
                        final String mime = ext == 'png' ? 'image/png' : (ext == 'webp' ? 'image/webp' : 'image/jpeg');
                        setDlg(() {
                          photoDataUrl = 'data:$mime;base64,${base64Encode(bytes)}';
                          photoName = f.name;
                        });
                      }
                    },
                    icon: const Icon(Icons.camera_alt_outlined, size: 18),
                    label: Text(photoName.isEmpty ? 'Upload Profile Photo' : 'Photo: $photoName'),
                  ),
                  TextField(controller: ninCtrl, maxLength: 11, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'NIN (11 digits — stored masked)')),
                  TextField(controller: licenseCtrl, decoration: const InputDecoration(labelText: 'Driver\'s License / ID Number')),
                  DropdownButtonFormField<String>(
                    // ignore: deprecated_member_use
                    value: vehicleType,
                    decoration: const InputDecoration(labelText: 'Vehicle Type *'),
                    items: _adminVehicleTypes.map((v) => DropdownMenuItem<String>(value: v, child: Text(v))).toList(),
                    onChanged: (v) => setDlg(() => vehicleType = v ?? vehicleType),
                  ),
                  TextField(controller: plateCtrl, decoration: const InputDecoration(labelText: 'Vehicle Registration / Plate *')),
                  TextField(controller: emgNameCtrl, decoration: const InputDecoration(labelText: 'Emergency Contact Name *')),
                  TextField(controller: emgPhoneCtrl, keyboardType: TextInputType.phone, decoration: const InputDecoration(labelText: 'Emergency Contact Phone *')),
                  TextField(controller: opLocCtrl, decoration: const InputDecoration(labelText: 'Operational Location *')),
                  TextField(controller: passcodeCtrl, obscureText: true, decoration: const InputDecoration(labelText: 'Secure Login Passcode / Password (min 6) *')),
                  if (widget.isHeadOffice)
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Verify rider immediately'),
                      value: verifyNow,
                      // ignore: deprecated_member_use
                      activeColor: _adminGreen,
                      onChanged: (v) => setDlg(() => verifyNow = v),
                    ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Activate rider account immediately'),
                    value: activateNow,
                    // ignore: deprecated_member_use
                    activeColor: _adminGreen,
                    onChanged: (v) => setDlg(() => activateNow = v),
                  ),
                ],
              ),
            ),
          ),
          actions: <Widget>[
            TextButton(onPressed: busy ? null : () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: _adminGreen, foregroundColor: Colors.white),
              onPressed: busy
                  ? null
                  : () async {
                      setDlg(() => busy = true);
                      final Map<String, dynamic> payload = <String, dynamic>{
                        if (selectedOfficeId.isNotEmpty) 'officeId': selectedOfficeId,
                        'fullName': nameCtrl.text.trim(),
                        'phone': phoneCtrl.text.trim(),
                        'email': emailCtrl.text.trim(),
                        'riderAddress': addressCtrl.text.trim(),
                        'nin': ninCtrl.text.trim(),
                        'licenseNumber': licenseCtrl.text.trim(),
                        'vehicleType': vehicleType,
                        'plateNumber': plateCtrl.text.trim(),
                        'riderEmergencyContactName': emgNameCtrl.text.trim(),
                        'riderEmergencyContactPhone': emgPhoneCtrl.text.trim(),
                        'operationalLocation': opLocCtrl.text.trim(),
                        'passcode': passcodeCtrl.text.trim(),
                        'verifyImmediately': verifyNow,
                        'activateAccount': activateNow,
                        if (photoDataUrl.isNotEmpty) 'profilePhotoUrl': photoDataUrl,
                      };
                      try {
                        final Map<String, dynamic> r = await widget.api.createRider(payload);
                        if (ctx.mounted) Navigator.pop(ctx, true);
                        widget.onMessage('Rider ${r['fullName']} created (${r['riderId']}).');
                      } on DeliveryCenterApiException catch (e) {
                        setDlg(() => busy = false);
                        if (e.code == 'ACCOUNT_EXISTS_LINKABLE' && e.existingAccount != null && ctx.mounted) {
                          Navigator.pop(ctx, false);
                          await _openLinkDialog(
                            prefillPhone: phoneCtrl.text.trim(),
                            prefillEmail: emailCtrl.text.trim(),
                            officeId: selectedOfficeId,
                            existingAccount: e.existingAccount,
                          );
                        } else {
                          widget.onMessage(e.message, error: true);
                        }
                      } catch (e) {
                        setDlg(() => busy = false);
                        widget.onMessage(e.toString(), error: true);
                      }
                    },
              child: Text(busy ? 'Creating...' : 'Create Rider'),
            ),
          ],
        ),
      ),
    );
    if (ok == true) await widget.onRefresh();
  }

  Future<void> _openLinkDialog({
    String prefillPhone = '',
    String prefillEmail = '',
    String officeId = '',
    Map<String, dynamic>? existingAccount,
  }) async {
    String selectedOfficeId = officeId.isNotEmpty
        ? officeId
        : (widget.isHeadOffice
            ? (widget.offices.isNotEmpty ? '${widget.offices.first['_id']}' : '')
            : '${widget.assignedOffice?['_id'] ?? ''}');
    final TextEditingController phoneCtrl = TextEditingController(text: prefillPhone);
    final TextEditingController emailCtrl = TextEditingController(text: prefillEmail);
    final TextEditingController plateCtrl = TextEditingController();
    String vehicleType = 'MOTORCYCLE';
    bool confirmed = false;

    final bool? ok = await showDialog<bool>(
      context: context,
      builder: (BuildContext ctx) => StatefulBuilder(
        builder: (BuildContext ctx, StateSetter setDlg) => AlertDialog(
          title: const Text('Link Existing ServicePay Account'),
          content: SizedBox(
            width: 440,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                if (existingAccount != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text(
                      'Matched: ${existingAccount['maskedName']} (${existingAccount['maskedPhone']}) — ${existingAccount['role']}',
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                  ),
                if (widget.isHeadOffice)
                  DropdownButtonFormField<String>(
                    // ignore: deprecated_member_use
                    value: selectedOfficeId.isEmpty ? null : selectedOfficeId,
                    decoration: const InputDecoration(labelText: 'Delivery Office *'),
                    items: widget.offices
                        .map((o) => DropdownMenuItem<String>(value: '${o['_id']}', child: Text('${o['name']} (${o['officeCode']})')))
                        .toList(),
                    onChanged: (v) => setDlg(() => selectedOfficeId = v ?? ''),
                  ),
                TextField(controller: phoneCtrl, decoration: const InputDecoration(labelText: 'Account Phone *')),
                TextField(controller: emailCtrl, decoration: const InputDecoration(labelText: 'Account Email (optional)')),
                DropdownButtonFormField<String>(
                  // ignore: deprecated_member_use
                  value: vehicleType,
                  decoration: const InputDecoration(labelText: 'Vehicle Type'),
                  items: _adminVehicleTypes.map((v) => DropdownMenuItem<String>(value: v, child: Text(v))).toList(),
                  onChanged: (v) => setDlg(() => vehicleType = v ?? vehicleType),
                ),
                TextField(controller: plateCtrl, decoration: const InputDecoration(labelText: 'Vehicle Plate')),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  value: confirmed,
                  activeColor: _adminGreen,
                  onChanged: (v) => setDlg(() => confirmed = v == true),
                  title: const Text('Confirm secure linking as Delivery Rider'),
                ),
              ],
            ),
          ),
          actions: <Widget>[
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: _adminGreen, foregroundColor: Colors.white),
              onPressed: !confirmed
                  ? null
                  : () async {
                      try {
                        await widget.api.linkExistingAccountAsRider(<String, dynamic>{
                          if (selectedOfficeId.isNotEmpty) 'officeId': selectedOfficeId,
                          'phone': phoneCtrl.text.trim(),
                          'email': emailCtrl.text.trim(),
                          'vehicleType': vehicleType,
                          'plateNumber': plateCtrl.text.trim(),
                          'confirmLink': true,
                        });
                        if (ctx.mounted) Navigator.pop(ctx, true);
                        widget.onMessage('Existing account linked as Delivery Rider.');
                      } catch (e) {
                        widget.onMessage(e.toString(), error: true);
                      }
                    },
              child: const Text('Link Account'),
            ),
          ],
        ),
      ),
    );
    if (ok == true) await widget.onRefresh();
  }

  Future<void> _openTransferOfficeDialog(Map<String, dynamic> rider) async {
    String targetOfficeId = widget.offices.isNotEmpty ? '${widget.offices.first['_id']}' : '';
    final TextEditingController reasonCtrl = TextEditingController();
    final bool? ok = await showDialog<bool>(
      context: context,
      builder: (BuildContext ctx) => StatefulBuilder(
        builder: (BuildContext ctx, StateSetter setDlg) => AlertDialog(
          title: Text('Transfer Rider — ${rider['fullName']}'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              const Text('Historical deliveries and earnings remain permanently preserved.', style: TextStyle(fontSize: 12.5, color: Colors.black54)),
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                // ignore: deprecated_member_use
                value: targetOfficeId.isEmpty ? null : targetOfficeId,
                decoration: const InputDecoration(labelText: 'Target Delivery Office *'),
                items: widget.offices
                    .map((o) => DropdownMenuItem<String>(value: '${o['_id']}', child: Text('${o['name']} (${o['officeCode']}) — ${o['state']}')))
                    .toList(),
                onChanged: (v) => setDlg(() => targetOfficeId = v ?? ''),
              ),
              TextField(controller: reasonCtrl, decoration: const InputDecoration(labelText: 'Transfer Reason')),
            ],
          ),
          actions: <Widget>[
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: _adminGreen, foregroundColor: Colors.white),
              onPressed: targetOfficeId.isEmpty
                  ? null
                  : () async {
                      try {
                        await widget.api.transferRiderBetweenOffices(
                          rider['_id'].toString(),
                          targetOfficeId: targetOfficeId,
                          reason: reasonCtrl.text.trim(),
                        );
                        if (ctx.mounted) Navigator.pop(ctx, true);
                        widget.onMessage('Rider transferred to new office.');
                      } catch (e) {
                        widget.onMessage(e.toString(), error: true);
                      }
                    },
              child: const Text('Transfer Rider'),
            ),
          ],
        ),
      ),
    );
    if (ok == true) await widget.onRefresh();
  }

  Future<void> _openSubmitDocDialog(Map<String, dynamic> rider) async {
    String docType = 'NIN_SLIP';
    final TextEditingController labelCtrl = TextEditingController();
    final TextEditingController refCtrl = TextEditingController();
    final bool? ok = await showDialog<bool>(
      context: context,
      builder: (BuildContext ctx) => StatefulBuilder(
        builder: (BuildContext ctx, StateSetter setDlg) => AlertDialog(
          title: Text('Submit Document — ${rider['fullName']}'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              DropdownButtonFormField<String>(
                // ignore: deprecated_member_use
                value: docType,
                decoration: const InputDecoration(labelText: 'Document Type'),
                items: _adminDocTypes.map((d) => DropdownMenuItem<String>(value: d, child: Text(d))).toList(),
                onChanged: (v) => setDlg(() => docType = v ?? docType),
              ),
              TextField(controller: labelCtrl, decoration: const InputDecoration(labelText: 'Label')),
              TextField(controller: refCtrl, decoration: const InputDecoration(labelText: 'Reference / Number')),
            ],
          ),
          actions: <Widget>[
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: _adminGreen, foregroundColor: Colors.white),
              onPressed: () async {
                try {
                  await widget.api.submitRiderDocuments(rider['_id'].toString(), <String, dynamic>{
                    'docType': docType,
                    'label': labelCtrl.text.trim().isEmpty ? docType : labelCtrl.text.trim(),
                    'reference': refCtrl.text.trim(),
                  });
                  if (ctx.mounted) Navigator.pop(ctx, true);
                  widget.onMessage('Document submitted.');
                } catch (e) {
                  widget.onMessage(e.toString(), error: true);
                }
              },
              child: const Text('Submit'),
            ),
          ],
        ),
      ),
    );
    if (ok == true) await widget.onRefresh();
  }

  @override
  Widget build(BuildContext context) {
    final List<Map<String, dynamic>> filtered = widget.riders.where((r) {
      if (_officeFilter.isNotEmpty) {
        final Map<String, dynamic>? off = r['deliveryOffice'] is Map ? Map<String, dynamic>.from(r['deliveryOffice'] as Map) : null;
        if ('${off?['_id'] ?? ''}' != _officeFilter) return false;
      }
      if (_search.isNotEmpty) {
        final String hay = '${r['fullName']} ${r['phone']} ${r['riderId']} ${r['plateNumber']} ${r['state']}'.toLowerCase();
        if (!hay.contains(_search.toLowerCase())) return false;
      }
      return true;
    }).toList();

    return ListView(
      padding: const EdgeInsets.all(14),
      children: <Widget>[
        Wrap(
          spacing: 10,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: <Widget>[
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(backgroundColor: _adminGreen, foregroundColor: Colors.white),
              onPressed: _canCreateRider ? _openCreateRiderDialog : null,
              icon: const Icon(Icons.add),
              label: const Text('+ Create New Rider'),
            ),
            OutlinedButton.icon(
              onPressed: _canCreateRider ? () => _openLinkDialog() : null,
              icon: const Icon(Icons.link),
              label: const Text('Link Existing Account'),
            ),
            if (widget.isHeadOffice && widget.offices.isNotEmpty)
              SizedBox(
                width: 220,
                child: DropdownButtonFormField<String>(
                  // ignore: deprecated_member_use
                  value: _officeFilter,
                  isDense: true,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Office Filter', border: OutlineInputBorder()),
                  items: <DropdownMenuItem<String>>[
                    const DropdownMenuItem<String>(value: '', child: Text('All Offices (Nationwide)')),
                    ...widget.offices.map(
                      (o) => DropdownMenuItem<String>(value: '${o['_id']}', child: Text('${o['name']}')),
                    ),
                  ],
                  onChanged: (v) => setState(() => _officeFilter = v ?? ''),
                ),
              ),
            SizedBox(
              width: 165,
              child: DropdownButtonFormField<String>(
                // ignore: deprecated_member_use
                value: widget.period,
                isDense: true,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Period', border: OutlineInputBorder()),
                items: const <DropdownMenuItem<String>>[
                  DropdownMenuItem(value: 'daily', child: Text('Daily')),
                  DropdownMenuItem(value: 'weekly', child: Text('Weekly')),
                  DropdownMenuItem(value: 'monthly', child: Text('Monthly')),
                  DropdownMenuItem(value: 'yearly', child: Text('Yearly')),
                ],
                onChanged: (v) {
                  if (v != null) widget.onPeriodChanged(v);
                },
              ),
            ),
            SizedBox(
              width: 210,
              child: TextField(
                controller: _searchCtrl,
                decoration: const InputDecoration(isDense: true, prefixIcon: Icon(Icons.search, size: 18), hintText: 'Search riders...', border: OutlineInputBorder()),
                onChanged: (v) => setState(() => _search = v.trim()),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        if (filtered.isEmpty)
          const Card(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: Center(child: Text('No delivery riders found. Use "+ Create New Rider" to register a rider.')),
            ),
          )
        else
          ...filtered.map((Map<String, dynamic> r) {
            final Map<String, dynamic> perf = Map<String, dynamic>.from(r['performance'] as Map? ?? const <String, dynamic>{});
            final Map<String, dynamic> earn = Map<String, dynamic>.from(r['earnings'] as Map? ?? const <String, dynamic>{});
            final Map<String, dynamic> gps = Map<String, dynamic>.from(r['gps'] as Map? ?? const <String, dynamic>{});
            final Map<String, dynamic>? off = r['deliveryOffice'] is Map ? Map<String, dynamic>.from(r['deliveryOffice'] as Map) : null;
            final bool isActive = '${r['status']}'.toUpperCase() == 'ACTIVE';
            final String ver = '${r['riderVerificationStatus'] ?? 'PENDING'}'.toUpperCase();

            return Card(
              margin: const EdgeInsets.only(bottom: 10),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        CircleAvatar(
                          backgroundColor: isActive ? _adminGreen : Colors.grey,
                          child: const Icon(Icons.two_wheeler, color: Colors.white),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            '${r['fullName']} (${r['riderId'] ?? ''}) — ${r['phone'] ?? ''}',
                            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                          ),
                        ),
                        Chip(label: Text('${r['status']}'), visualDensity: VisualDensity.compact),
                        const SizedBox(width: 6),
                        Chip(label: Text(ver), visualDensity: VisualDensity.compact),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Office: ${off != null ? '${off['name']} (${off['officeCode']})' : 'Unassigned'} • '
                      'Vehicle: ${r['vehicleType'] ?? 'MOTORCYCLE'} (${r['plateNumber'] ?? 'N/A'}) • NIN: ${r['ninMasked'] != null && '${r['ninMasked']}'.isNotEmpty ? r['ninMasked'] : 'N/A'}\n'
                      'Delivered: ${perf['delivered'] ?? 0}/${perf['totalAssigned'] ?? 0} (${perf['completionRate'] ?? 0}%) • '
                      'Earned: ${_adminNaira(earn['totalEarned'])} • Outstanding: ${_adminNaira(earn['outstandingBalance'])}\n'
                      'GPS: ${gps['status'] == 'LIVE_CONSENTED' ? 'Live (${gps['latitude']}, ${gps['longitude']})' : 'Awaiting rider GPS consent'}',
                      style: const TextStyle(fontSize: 12.5, height: 1.4, color: _adminDarkGreen),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: <Widget>[
                        if (widget.isHeadOffice && ver != 'VERIFIED')
                          ElevatedButton.icon(
                            style: ElevatedButton.styleFrom(backgroundColor: _adminGreen, foregroundColor: Colors.white),
                            onPressed: () async {
                              try {
                                await widget.api.updateRider(r['_id'].toString(), <String, dynamic>{'verificationStatus': 'VERIFIED'});
                                widget.onMessage('Rider verified.');
                                await widget.onRefresh();
                              } catch (e) {
                                widget.onMessage(e.toString(), error: true);
                              }
                            },
                            icon: const Icon(Icons.verified_user, size: 16),
                            label: const Text('Verify'),
                          ),
                        OutlinedButton(
                          onPressed: () async {
                            try {
                              final String next = isActive ? 'SUSPENDED' : 'ACTIVE';
                              await widget.api.updateRider(r['_id'].toString(), <String, dynamic>{'status': next});
                              widget.onMessage('Rider changed to $next.');
                              await widget.onRefresh();
                            } catch (e) {
                              widget.onMessage(e.toString(), error: true);
                            }
                          },
                          child: Text(isActive ? 'Suspend' : 'Activate'),
                        ),
                        if (widget.isHeadOffice && widget.offices.isNotEmpty)
                          OutlinedButton.icon(
                            onPressed: () => _openTransferOfficeDialog(r),
                            icon: const Icon(Icons.swap_horiz, size: 16),
                            label: const Text('Transfer Office'),
                          ),
                        OutlinedButton.icon(
                          onPressed: () => _openSubmitDocDialog(r),
                          icon: const Icon(Icons.upload_file, size: 16),
                          label: const Text('Submit Docs'),
                        ),
                        TextButton.icon(
                          onPressed: () => _contact('tel', '${r['phone'] ?? ''}'),
                          icon: const Icon(Icons.call, size: 16),
                          label: const Text('Call'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            );
          }),
      ],
    );
  }
}
