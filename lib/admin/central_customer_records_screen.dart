import 'package:flutter/material.dart';
import 'admin_customer_360_api.dart';
import 'admin_customer_360_screen.dart';
import 'admin_control_center_download.dart';
import 'admin_transaction_history_api.dart';
import 'admin_transaction_history_section.dart';
import 'central_customer_records_api.dart';

const _forest = Color(0xFF103C2B);
const _green = Color(0xFF087A45);
const _missing = 'Not available in historical record';

class CentralTransactionIntelligenceScreen extends StatefulWidget {
  const CentralTransactionIntelligenceScreen({super.key});
  @override
  State<CentralTransactionIntelligenceScreen> createState() => _IntelligenceState();
}
class _IntelligenceState extends State<CentralTransactionIntelligenceScreen> {
  final api = AdminTransactionHistoryApi(recordsPath: '/admin/central-records/transactions');
  @override
  void dispose() { api.close(); super.dispose(); }
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Transaction Intelligence'), backgroundColor: _forest, foregroundColor: Colors.white),
    body: SingleChildScrollView(padding: const EdgeInsets.all(16),
      child: AdminTransactionHistorySection(api: api, dedicatedDetails: true)),
  );
}

class CentralCustomerRecordsScreen extends StatefulWidget {
  const CentralCustomerRecordsScreen({super.key, this.customerId, this.recordsApi});
  final String? customerId;
  final CentralCustomerRecordsApi? recordsApi;
  @override
  State<CentralCustomerRecordsScreen> createState() => _CustomerRecordsState();
}
class _CustomerRecordsState extends State<CentralCustomerRecordsScreen> {
  late final api = widget.recordsApi ?? CentralCustomerRecordsApi();
  final directory = AdminCustomer360Api();
  final historyApi = AdminTransactionHistoryApi(recordsPath: '/admin/central-records/transactions');
  final search = TextEditingController();
  String? customer;
  int tab = 0, page = 1, totalPages = 1, serial = 0;
  bool busy = false;
  String? error;
  List<Map<String, dynamic>> matches = [], rows = [];
  static const tabs = [
    'Personal Information', 'Account Information', 'KYC and Verification History',
    'Complete Transaction History', 'Wallet and Balance History', 'Deposits and Withdrawals',
    'Transfers', 'Referrals and Commissions', 'Complaints and Support History',
    'Account Security and Login Activity', 'Admin Actions and Adjustments', 'Statements and Downloads',
  ];
  static const sections = ['personal', 'account', 'kyc', 'history', 'wallet',
    'deposits', 'transfers', 'referrals', 'support', 'security', 'actions', 'statements'];
  @override
  void initState() { super.initState(); customer = widget.customerId; if (customer != null) load(); }
  @override
  void dispose() { serial++; api.dispose(); historyApi.close(); directory.close(); search.dispose(); super.dispose(); }
  Future<void> find() async {
    final request = ++serial;
    setState(() { busy = true; error = null; matches = []; });
    try {
      final found = await directory.search(search.text);
      if (mounted && request == serial) setState(() => matches = found);
    } catch (e) { if (mounted && request == serial) setState(() => error = '$e'); }
    finally { if (mounted && request == serial) setState(() => busy = false); }
  }
  Future<void> load() async {
    final id = customer, request = ++serial;
    if (id == null) return;
    setState(() { busy = true; error = null; rows = []; });
    try {
      if (tab == 11 || tab == 3) return;
      final financial = [3, 5, 6].contains(tab);
      final query = <String, String>{'page': '$page'};
      if (tab == 5) query['group'] = 'DEPOSITS_WITHDRAWALS';
      if (tab == 6) query['group'] = 'TRANSFERS';
      final data = await api.get('customers/${Uri.encodeComponent(id)}/${financial ? 'history' : 'sections/${sections[tab]}'}', query: query);
      if (!mounted || request != serial) return;
      setState(() {
        rows = (data['items'] as List).whereType<Map>().map((r) => Map<String, dynamic>.from(r)).toList();
        final pagination = data['pagination'] is Map ? data['pagination'] as Map : data;
        totalPages = (pagination['totalPages'] as num?)?.toInt() ?? 1;
      });
    } catch (e) { if (mounted && request == serial) setState(() => error = '$e'); }
    finally { if (mounted && request == serial) setState(() => busy = false); }
  }
  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: const Color(0xFFF3F8F4),
    appBar: AppBar(title: const Text('Customer Records'), backgroundColor: _forest, foregroundColor: Colors.white),
    body: ListView(padding: const EdgeInsets.all(16), children: [
      TextField(controller: search, decoration: const InputDecoration(
        labelText: 'Find customer by name, phone, customer ID or account number',
        border: OutlineInputBorder()), onSubmitted: (_) => find()),
      Align(alignment: Alignment.centerLeft, child: FilledButton.icon(
        onPressed: busy ? null : find, icon: const Icon(Icons.search), label: const Text('Search customers'))),
      for (final row in matches) ListTile(title: Text('${row['fullName'] ?? row['name'] ?? row['displayName'] ?? _missing}'),
        subtitle: Text('${row['id'] ?? row['_id'] ?? _missing}'),
        onTap: () { customer = '${row['id'] ?? row['_id']}'; tab = 0; page = 1; matches = []; load(); }),
      if (customer != null) ...[
        SelectableText('Customer ID: $customer', style: const TextStyle(fontWeight: FontWeight.bold, color: _forest)),
        Align(alignment: Alignment.centerLeft, child: TextButton(
          onPressed: () => Navigator.push(context, MaterialPageRoute<void>(builder: (_) => const AdminCustomer360Screen())),
          child: const Text('Open existing Customer 360 directory'))),
        Wrap(spacing: 6, runSpacing: 6, children: [
          for (int i = 0; i < tabs.length; i++) ChoiceChip(label: Text(tabs[i]),
            selected: tab == i, onSelected: busy ? null : (_) { tab = i; page = 1; load(); }),
        ]),
        const SizedBox(height: 16),
        if (tab == 3) AdminTransactionHistorySection(key: ValueKey(customer), customerId: customer,
          api: historyApi, dedicatedDetails: true),
        if (tab == 11) CentralStatementForm(key: ValueKey(customer), customerId: customer!, api: api),
        if (tab != 3 && tab != 11 && !busy && error == null) ...[
          if (rows.isEmpty) const Padding(padding: EdgeInsets.all(20),
            child: Text('No existing records were found in this section. No history was fabricated.')),
          for (final row in rows) _RecordCard(row: row),
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            IconButton(onPressed: page > 1 ? () { page--; load(); } : null, icon: const Icon(Icons.chevron_left)),
            Text('Page $page of $totalPages'),
            IconButton(onPressed: page < totalPages ? () { page++; load(); } : null, icon: const Icon(Icons.chevron_right)),
          ]),
        ],
      ],
      if (busy) const Padding(padding: EdgeInsets.all(20), child: LinearProgressIndicator()),
      if (error != null) SelectableText(error!, style: const TextStyle(color: Colors.red)),
    ]),
  );
}

class _RecordCard extends StatelessWidget {
  const _RecordCard({required this.row});
  final Map<String, dynamic> row;
  @override
  Widget build(BuildContext context) => Card(child: Padding(
    padding: const EdgeInsets.all(16),
    child: Wrap(spacing: 18, runSpacing: 12, children: [
      for (final field in row.entries) SizedBox(width: 250, child: Column(
        crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(historyLabel(field.key), style: const TextStyle(fontWeight: FontWeight.bold, color: _green)),
          SelectableText(field.value == null ? _missing : '${field.value}'),
        ])),
    ])));
}

class CentralStatementForm extends StatefulWidget {
  const CentralStatementForm({super.key, required this.customerId, required this.api});
  final String customerId;
  final CentralCustomerRecordsApi api;
  @override
  State<CentralStatementForm> createState() => _StatementState();
}
class _StatementState extends State<CentralStatementForm> {
  final start = TextEditingController(), end = TextEditingController();
  final categories = TextEditingController(), status = TextEditingController();
  bool busy = false;
  String? notice;
  @override
  void dispose() { start.dispose(); end.dispose(); categories.dispose(); status.dispose(); super.dispose(); }
  Future<void> generate(String format) async {
    final customer = widget.customerId;
    final confirmed = await showDialog<bool>(context: context, builder: (context) => AlertDialog(
      title: const Text('Generate protected customer statement?'),
      content: Text('Customer $customer\\n${start.text} to ${end.text}\\nThis audited export requires a recent normal Admin sign-in. No wallet balances will be changed.'),
      actions: [TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Generate statement'))]));
    if (confirmed != true || !mounted) return;
    setState(() { busy = true; notice = null; });
    try {
      final bytes = await widget.api.statement(customer, {
        'start': start.text.trim(), 'end': end.text.trim(), 'format': format,
        'categories': categories.text.split(',').map((v) => v.trim()).where((v) => v.isNotEmpty).toList(),
        'status': status.text.trim(),
      });
      if (!mounted || customer != widget.customerId) return;
      await downloadControlCenterBytes(bytes, format == 'pdf' ? 'application/pdf' : 'text/csv',
          'ServicePay-statement-${start.text}-${end.text}.$format');
      if (mounted) setState(() => notice = 'Statement generated and download requested. The ledger was not modified.');
    } catch (e) { if (mounted) setState(() => notice = '$e'); }
    finally { if (mounted) setState(() => busy = false); }
  }
  @override
  Widget build(BuildContext context) => Card(child: Padding(padding: const EdgeInsets.all(16), child: Column(
    crossAxisAlignment: CrossAxisAlignment.start, children: [
      const Text('Ledger-reconciled customer statements', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
      const Text('Dates use Africa/Lagos. Filtered displays retain clearly labeled full-period totals. Missing balance evidence blocks certification; no balances are invented.'),
      TextField(controller: start, decoration: const InputDecoration(labelText: 'Start date YYYY-MM-DD')),
      TextField(controller: end, decoration: const InputDecoration(labelText: 'End date YYYY-MM-DD')),
      TextField(controller: categories, decoration: const InputDecoration(labelText: 'Service categories, comma separated; blank means all')),
      TextField(controller: status, decoration: const InputDecoration(labelText: 'Recorded status; blank means all')),
      Wrap(spacing: 12, children: [
        FilledButton(onPressed: busy ? null : () => generate('pdf'), child: const Text('Download PDF')),
        OutlinedButton(onPressed: busy ? null : () => generate('csv'), child: const Text('Download CSV')),
      ]),
      if (busy) const LinearProgressIndicator(),
      if (notice != null) SelectableText(notice!),
    ])));
}
