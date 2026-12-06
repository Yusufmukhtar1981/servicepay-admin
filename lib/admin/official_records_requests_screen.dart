import 'dart:convert';
import 'dart:math';
import 'package:flutter/material.dart';
import 'central_customer_records_api.dart';
import 'admin_control_center_download.dart';
import 'admin_permissions.dart';

class OfficialRecordsRequestsScreen extends StatefulWidget {
  const OfficialRecordsRequestsScreen({super.key, this.recordsApi});
  final CentralCustomerRecordsApi? recordsApi;
  @override
  State<OfficialRecordsRequestsScreen> createState() => _OfficialRecordsState();
}
class _OfficialRecordsState extends State<OfficialRecordsRequestsScreen> {
  late final api = widget.recordsApi ?? CentralCustomerRecordsApi();
  final fields = <String, TextEditingController>{
    for (final key in ['customerId', 'authority', 'authorityReference', 'legalBasis',
      'requestedAt', 'start', 'end', 'categories', 'requestedInformation'])
      key: TextEditingController(),
  };
  bool busy = false, preservation = false, showForm = false;
  int page = 1, totalPages = 1, serial = 0;
  String? notice;
  AdminAccess? access;
  bool allowed(String permission) => access?.isHeadOffice == true;
  List<Map<String, dynamic>> requests = [];
  final informationTypes = <String>{'TRANSACTIONS'};
  String registrationKey = _key();
  static String _key() => '${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}_${Random.secure().nextInt(1 << 30).toRadixString(36)}_${Random.secure().nextInt(1 << 30).toRadixString(36)}';
  @override
  void initState() {
    super.initState(); load();
    AdminSessionStore.loadAccess().then((value) {
      if (mounted) setState(() => access = value);
    });
  }
  @override
  void dispose() { serial++; api.dispose(); for (final c in fields.values) { c.dispose(); } super.dispose(); }
  Future<void> load() async {
    final request = ++serial;
    setState(() { busy = true; notice = null; requests = []; });
    try {
      final result = await api.get('official-requests', query: {'page': '$page'});
      if (mounted && request == serial) { setState(() {
        requests = (result['items'] as List).whereType<Map>().map((r) => Map<String, dynamic>.from(r)).toList();
        totalPages = (result['totalPages'] as num?)?.toInt() ?? 1;
      }); }
    } catch (e) { if (mounted && request == serial) setState(() => notice = '$e'); }
    finally { if (mounted && request == serial) setState(() => busy = false); }
  }
  Future<bool> confirm(String title, String message) async => await showDialog<bool>(
    context: context, builder: (context) => AlertDialog(title: Text(title), content: Text(message),
      actions: [TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Confirm'))])) == true;
  Future<void> register() async {
    if (!await confirm('Register a restricted official request?',
      'Confirm the requester, lawful basis and exact records scope have been checked. Head Office can export directly after registration. Preservation blocks erasure until an explicit audited closure.')) { return; }
    setState(() { busy = true; notice = null; });
    try {
      await api.post('official-requests', {
        for (final entry in fields.entries) if (entry.key != 'categories') entry.key: entry.value.text.trim(),
        'categories': fields['categories']!.text.split(',').map((v) => v.trim()).where((v) => v.isNotEmpty).toList(),
        'preservation': preservation,
        'requestKey': registrationKey,
        'informationTypes': informationTypes.toList()..sort(),
      });
      if (!mounted) return;
      setState(() { showForm = false; registrationKey = _key(); });
      await load();
    } catch (e) { if (mounted) setState(() => notice = '$e'); }
    finally { if (mounted) setState(() => busy = false); }
  }
  Future<void> decide(Map<String, dynamic> row, String status) async {
    final reason = TextEditingController();
    final accepted = await showDialog<bool>(context: context, builder: (context) => AlertDialog(
      title: Text('$status ${row['reference']}?'),
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        Text('Customer ${row['customer']}. Recorded scope cannot be expanded. Closure releases preservation; a recent Head Office sign-in and a reason are required.'),
        TextField(controller: reason, maxLength: 500, decoration: const InputDecoration(labelText: 'Required reason')),
      ]),
      actions: [TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
        FilledButton(onPressed: () { if (reason.text.trim().isNotEmpty) Navigator.pop(context, true); },
          child: Text('Confirm $status'))]));
    final explanation = reason.text.trim();
    // Keep the dialog controller alive through its closing animation.
    await Future<void>.delayed(const Duration(milliseconds: 300));
    reason.dispose();
    if (accepted != true || !mounted) return;
    setState(() => busy = true);
    try {
      await api.post('official-requests/${Uri.encodeComponent('${row['_id']}')}/decision',
        {'status': status, 'reason': explanation, 'confirmed': true});
      if (mounted) await load();
    } catch (e) { if (mounted) setState(() => notice = '$e'); }
    finally { if (mounted) setState(() => busy = false); }
  }
  Future<void> export(Map<String, dynamic> row) async {
    if (!await confirm('Export recorded request scope?',
      'Export ${row['reference']} for customer ${row['customer']}, ${row['start']} to ${row['end']} (Africa/Lagos). Only the recorded information and categories will be released. No second-person approval is required. This action is audited.')) { return; }
    setState(() { busy = true; notice = null; });
    try {
      final response = await api.request('official-requests/${Uri.encodeComponent('${row['_id']}')}/export.csv');
      if (!mounted) return;
      if (!(response.headers['content-type'] ?? '').contains('text/csv')) throw Exception('The server did not return a CSV export.');
      await downloadControlCenterBytes(response.bodyBytes, 'text/csv', '${row['reference']}.csv');
      if (mounted) setState(() => notice = 'Head Office export download requested. Release hash: ${response.headers['x-content-sha256'] ?? 'Unavailable'}');
    } catch (e) { if (mounted) setState(() => notice = '$e'); }
    finally { if (mounted) setState(() => busy = false); }
  }
  Future<void> audit(Map<String, dynamic> row) async {
    try {
      final result = await api.get('official-requests/${Uri.encodeComponent('${row['_id']}')}/audit');
      if (!mounted) return;
      await showDialog<void>(context: context, builder: (context) => AlertDialog(
        title: const Text('Immutable handling history'),
        content: SizedBox(width: 650, child: SingleChildScrollView(
          child: SelectableText(const JsonEncoder.withIndent('  ').convert(result['items'])))),
        actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Close'))]));
    } catch (e) { if (mounted) setState(() => notice = '$e'); }
  }
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Official Records Requests'),
      backgroundColor: const Color(0xFF103C2B), foregroundColor: Colors.white),
    body: ListView(padding: const EdgeInsets.all(16), children: [
      const Text('Head Office only. Retrieve and export records directly; no manager or second-person approval. Sensitive actions require recent secure sign-in and are audited.'),
      Wrap(spacing: 12, children: [
        if (allowed('official_records.manage'))
          FilledButton(onPressed: busy ? null : () => setState(() => showForm = !showForm),
            child: const Text('Register official request')),
        OutlinedButton(onPressed: busy ? null : load, child: const Text('Refresh')),
      ]),
      if (showForm) Card(child: Padding(padding: const EdgeInsets.all(16), child: Column(children: [
        for (final field in fields.entries) TextField(controller: field.value, decoration: InputDecoration(
          labelText: switch (field.key) {
            'customerId' => 'Existing customer MongoDB ID',
            'authority' => 'Requesting customer, court or regulatory authority',
            'authorityReference' => 'Customer request / court order / authority reference',
            'legalBasis' => 'Verified customer authorization or lawful basis',
            'requestedAt' => 'Actual request date YYYY-MM-DD',
            'start' => 'Authorized start date YYYY-MM-DD',
            'end' => 'Authorized end date YYYY-MM-DD',
            'categories' => 'Authorized service categories, comma separated; blank means all',
            _ => 'Requested financial records and handling instructions',
          })),
        CheckboxListTile(value: preservation, onChanged: (v) => setState(() => preservation = v == true),
          title: const Text('Lawful preservation request')),
        for (final type in ['TRANSACTIONS', 'PERSONAL', 'ACCOUNT', 'KYC_SUMMARY'])
          CheckboxListTile(value: informationTypes.contains(type),
            title: Text('Authorized information: $type'),
            subtitle: type == 'TRANSACTIONS' ? null : const Text('Current recorded summary, explicitly labeled; never reconstructed as historical data.'),
            onChanged: (value) => setState(() {
              if (value == true) { informationTypes.add(type); } else { informationTypes.remove(type); }
            })),
        FilledButton(onPressed: busy ? null : register, child: const Text('Register request')),
      ]))),
      if (busy) const LinearProgressIndicator(),
      if (notice != null) SelectableText(notice!, style: const TextStyle(color: Color(0xFF9B301B))),
      for (final row in requests) Card(child: Padding(padding: const EdgeInsets.all(16), child: Column(
        crossAxisAlignment: CrossAxisAlignment.start, children: [
          SelectableText('${row['reference']} — ${row['status']}', style: const TextStyle(fontWeight: FontWeight.bold)),
          SelectableText('Authority: ${row['authority']} / ${row['authorityReference']}'),
          SelectableText('Legal basis: ${row['legalBasis']}'),
          SelectableText('Customer: ${row['customer']} | ${row['start']} to ${row['end']}'),
          SelectableText('Categories: ${row['categories']} | Preservation: ${row['preservation']}'),
          SelectableText('Recorded information scope: ${row['informationTypes'] ?? ['TRANSACTIONS']}'),
          SelectableText('Requested records: ${row['requestedInformation']}'),
          Wrap(spacing: 8, children: [
            TextButton(onPressed: busy ? null : () => audit(row), child: const Text('Handling history')),
            if ((row['status'] == 'REGISTERED' || row['status'] == 'APPROVED') && allowed('official_records.export'))
              TextButton(onPressed: busy ? null : () => export(row), child: const Text('Export scoped CSV')),
            if (row['status'] != 'CLOSED' && allowed('official_records.manage'))
              TextButton(onPressed: busy ? null : () => decide(row, 'CLOSED'), child: const Text('Close and release preservation')),
          ]),
        ]))),
      Row(mainAxisAlignment: MainAxisAlignment.center, children: [
        IconButton(onPressed: !busy && page > 1 ? () { page--; load(); } : null, icon: const Icon(Icons.chevron_left)),
        Text('Page $page of $totalPages'),
        IconButton(onPressed: !busy && page < totalPages ? () { page++; load(); } : null, icon: const Icon(Icons.chevron_right)),
      ]),
    ]),
  );
}
