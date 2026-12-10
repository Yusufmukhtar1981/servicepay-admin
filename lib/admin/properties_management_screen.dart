import 'package:flutter/material.dart';

import 'properties_management_api.dart';

String _fmtNgn(num amount) {
  final String digits = amount.abs().round().toString();
  final StringBuffer out = StringBuffer();
  for (int i = 0; i < digits.length; i++) {
    final int rem = digits.length - i;
    if (i > 0 && rem % 3 == 0) out.write(',');
    out.write(digits[i]);
  }
  return '${amount < 0 ? '-' : ''}₦$out';
}

class PropertiesManagementScreen extends StatefulWidget {
  const PropertiesManagementScreen({super.key, this.api});

  final PropertiesManagementApi? api;

  @override
  State<PropertiesManagementScreen> createState() =>
      _PropertiesManagementScreenState();
}

class _PropertiesManagementScreenState extends State<PropertiesManagementScreen>
    with SingleTickerProviderStateMixin {
  static const Color _forestDark = Color(0xFF0B3D24);
  static const Color _forestMid = Color(0xFF14532D);
  static const Color _emerald = Color(0xFF16A34A);
  static const Color _surface = Color(0xFFF4F7F5);
  static const Color _ink = Color(0xFF0F172A);
  static const Color _muted = Color(0xFF64748B);

  late final PropertiesManagementApi _api;
  late final TabController _tabController;

  bool _loading = true;
  String? _error;

  Map<String, dynamic> _overview = <String, dynamic>{};
  Map<String, dynamic> _analytics = <String, dynamic>{};
  List<Map<String, dynamic>> _listings = <Map<String, dynamic>>[];
  List<Map<String, dynamic>> _agents = <Map<String, dynamic>>[];
  List<Map<String, dynamic>> _reports = <Map<String, dynamic>>[];

  String _listingStatusFilter = 'ALL';
  String _agentKycFilter = 'ALL';

  // Pricing controls
  bool _paidEnabled = false;
  final TextEditingController _basicFeeCtrl = TextEditingController(text: '0');
  final TextEditingController _basicDaysCtrl = TextEditingController(text: '30');
  final TextEditingController _featuredFeeCtrl = TextEditingController(text: '0');
  final TextEditingController _featuredDaysCtrl = TextEditingController(text: '14');
  final TextEditingController _subFeeCtrl = TextEditingController(text: '0');
  final TextEditingController _subDaysCtrl = TextEditingController(text: '30');
  final TextEditingController _promoFeeCtrl = TextEditingController(text: '0');
  final TextEditingController _promoDaysCtrl = TextEditingController(text: '14');
  bool _savingPricing = false;

  @override
  void initState() {
    super.initState();
    _api = widget.api ?? PropertiesManagementApi();
    _tabController = TabController(length: 5, vsync: this);
    _loadAll();
  }

  @override
  void dispose() {
    _tabController.dispose();
    _basicFeeCtrl.dispose();
    _basicDaysCtrl.dispose();
    _featuredFeeCtrl.dispose();
    _featuredDaysCtrl.dispose();
    _subFeeCtrl.dispose();
    _subDaysCtrl.dispose();
    _promoFeeCtrl.dispose();
    _promoDaysCtrl.dispose();
    super.dispose();
  }

  List<Map<String, dynamic>> _asList(dynamic raw) {
    if (raw is! List) return <Map<String, dynamic>>[];
    return raw.whereType<Map>().map((m) => Map<String, dynamic>.from(m)).toList();
  }

  Future<void> _loadAll() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final List<Map<String, dynamic>> results = await Future.wait<Map<String, dynamic>>([
        _api.getOverview(),
        _api.listProperties(<String, String>{
          if (_listingStatusFilter != 'ALL') 'status': _listingStatusFilter,
        }),
        _api.listAgents(<String, String>{
          if (_agentKycFilter != 'ALL') 'kycStatus': _agentKycFilter,
        }),
        _api.listReports(),
      ]);
      if (!mounted) return;
      final Map<String, dynamic> ov = results[0];
      final Map<String, dynamic> pricing = ov['pricing'] is Map
          ? Map<String, dynamic>.from(ov['pricing'] as Map)
          : <String, dynamic>{};

      setState(() {
        _overview = ov['overview'] is Map
            ? Map<String, dynamic>.from(ov['overview'] as Map)
            : <String, dynamic>{};
        _analytics = ov['analytics'] is Map
            ? Map<String, dynamic>.from(ov['analytics'] as Map)
            : <String, dynamic>{};
        _listings = _asList(results[1]['items']);
        _agents = _asList(results[2]['items']);
        _reports = _asList(results[3]['items']);

        _paidEnabled = pricing['paidListingsEnabled'] == true;
        _basicFeeCtrl.text = '${pricing['basicListingFee'] ?? 0}';
        _basicDaysCtrl.text = '${pricing['basicListingDurationDays'] ?? 30}';
        _featuredFeeCtrl.text = '${pricing['featuredListingFee'] ?? 0}';
        _featuredDaysCtrl.text = '${pricing['featuredListingDurationDays'] ?? 14}';
        _subFeeCtrl.text = '${pricing['premiumSubscriptionFee'] ?? 0}';
        _subDaysCtrl.text = '${pricing['premiumSubscriptionDurationDays'] ?? 30}';
        _promoFeeCtrl.text = '${pricing['promotionalListingFee'] ?? 0}';
        _promoDaysCtrl.text = '${pricing['promotionalListingDurationDays'] ?? 14}';
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  Future<String?> _askReason(String title) async {
    final TextEditingController ctrl = TextEditingController();
    final String? res = await showDialog<String>(
      context: context,
      builder: (BuildContext ctx) => AlertDialog(
        title: Text(title),
        content: TextField(
          controller: ctrl,
          maxLines: 3,
          decoration: const InputDecoration(
            labelText: 'Reason',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(ctrl.text.trim()),
            child: const Text('Confirm'),
          ),
        ],
      ),
    );
    ctrl.dispose();
    return res;
  }

  Future<void> _savePricing() async {
    setState(() => _savingPricing = true);
    try {
      await _api.updatePricing(<String, dynamic>{
        'paidListingsEnabled': _paidEnabled,
        'basicListingFee': double.tryParse(_basicFeeCtrl.text.trim()) ?? 0,
        'basicListingDurationDays': int.tryParse(_basicDaysCtrl.text.trim()) ?? 30,
        'featuredListingFee': double.tryParse(_featuredFeeCtrl.text.trim()) ?? 0,
        'featuredListingDurationDays': int.tryParse(_featuredDaysCtrl.text.trim()) ?? 14,
        'premiumSubscriptionFee': double.tryParse(_subFeeCtrl.text.trim()) ?? 0,
        'premiumSubscriptionDurationDays': int.tryParse(_subDaysCtrl.text.trim()) ?? 30,
        'promotionalListingFee': double.tryParse(_promoFeeCtrl.text.trim()) ?? 0,
        'promotionalListingDurationDays': int.tryParse(_promoDaysCtrl.text.trim()) ?? 14,
      });
      if (mounted) _snack('Properties pricing settings saved.');
      await _loadAll();
    } catch (e) {
      if (mounted) _snack(e.toString(), error: true);
    } finally {
      if (mounted) setState(() => _savingPricing = false);
    }
  }

  Future<void> _openAnnouncementDialog() async {
    final TextEditingController titleCtrl = TextEditingController();
    final TextEditingController msgCtrl = TextEditingController();
    bool sending = false;
    await showDialog<void>(
      context: context,
      builder: (BuildContext ctx) => StatefulBuilder(
        builder: (BuildContext ctx, StateSetter setLocal) => AlertDialog(
          title: const Text('Notify Properties Agents'),
          content: SizedBox(
            width: 440,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: titleCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Announcement Title',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: msgCtrl,
                  maxLines: 4,
                  decoration: const InputDecoration(
                    labelText: 'Message',
                    border: OutlineInputBorder(),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: sending ? null : () => Navigator.of(ctx).pop(),
              child: const Text('Cancel'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: _forestMid),
              onPressed: sending
                  ? null
                  : () async {
                      setLocal(() => sending = true);
                      try {
                        final Map<String, dynamic> r = await _api.sendAnnouncement(
                          title: titleCtrl.text.trim(),
                          message: msgCtrl.text.trim(),
                        );
                        if (ctx.mounted) Navigator.of(ctx).pop();
                        if (mounted) {
                          _snack('Announcement sent to ${r['delivered'] ?? 0} active agents.');
                        }
                      } catch (e) {
                        setLocal(() => sending = false);
                        if (mounted) _snack(e.toString(), error: true);
                      }
                    },
              child: const Text('Send Notification'),
            ),
          ],
        ),
      ),
    );
    titleCtrl.dispose();
    msgCtrl.dispose();
  }

  void _snack(String msg, {bool error = false}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        backgroundColor: error ? Colors.red.shade700 : _forestMid,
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
        title: const Text('Properties Management'),
        actions: [
          TextButton.icon(
            onPressed: _openAnnouncementDialog,
            icon: const Icon(Icons.campaign_outlined, color: Colors.white, size: 18),
            label: const Text('Announce', style: TextStyle(color: Colors.white)),
          ),
          IconButton(
            tooltip: 'Refresh',
            icon: const Icon(Icons.refresh_rounded),
            onPressed: _loadAll,
          ),
        ],
        bottom: TabBar(
          controller: _tabController,
          isScrollable: true,
          indicatorColor: Colors.white,
          labelColor: Colors.white,
          unselectedLabelColor: Colors.white70,
          tabs: [
            const Tab(text: 'Overview & Analytics'),
            Tab(text: 'Listings (${_listings.length})'),
            Tab(text: 'Agents (${_agents.length})'),
            const Tab(text: 'Pricing'),
            Tab(text: 'Fraud Reports (${_reports.length})'),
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
                  controller: _tabController,
                  children: [
                    _buildOverviewTab(),
                    _buildListingsTab(),
                    _buildAgentsTab(),
                    _buildPricingTab(),
                    _buildReportsTab(),
                  ],
                ),
    );
  }

  Widget _buildOverviewTab() {
    final List<Map<String, dynamic>> topViewed =
        _asList(_analytics['mostViewedProperties']);
    final List<Map<String, dynamic>> topAgents =
        _asList(_analytics['mostActiveAgents']);

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            _kpi('Total Properties', '${_overview['totalProperties'] ?? 0}', _forestMid),
            _kpi('Available', '${_overview['availableProperties'] ?? 0}', _emerald),
            _kpi('Pending Approval', '${_overview['pendingApproval'] ?? 0}', Colors.amber.shade800),
            _kpi('Rejected', '${_overview['rejectedProperties'] ?? 0}', Colors.red.shade700),
            _kpi('Rented', '${_overview['rentedProperties'] ?? 0}', Colors.blue.shade700),
            _kpi('Sold', '${_overview['soldProperties'] ?? 0}', Colors.indigo.shade700),
            _kpi('Total Views', '${_analytics['totalPropertyViews'] ?? 0}', _ink),
            _kpi('Customer Inquiries', '${_analytics['totalCustomerInquiries'] ?? 0}', _forestDark),
            _kpi('Listing Revenue', _fmtNgn((_analytics['listingRevenue'] as num?) ?? 0), _emerald),
            _kpi('Monthly Revenue', _fmtNgn((_analytics['monthlyRevenue'] as num?) ?? 0), _forestMid),
          ],
        ),
        const SizedBox(height: 18),
        _sectionCard(
          title: 'Most Viewed Properties',
          child: topViewed.isEmpty
              ? const Text('No properties recorded yet.', style: TextStyle(color: _muted))
              : Column(
                  children: topViewed
                      .map(
                        (p) => ListTile(
                          dense: true,
                          title: Text('${p['title']} (${p['propertyCode']})'),
                          subtitle: Text('${p['city']}, ${p['state']} • ${_fmtNgn((p['price'] as num?) ?? 0)}'),
                          trailing: Text(
                            '${p['viewsCount'] ?? 0} views',
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                        ),
                      )
                      .toList(),
                ),
        ),
        const SizedBox(height: 14),
        _sectionCard(
          title: 'Most Active Agents',
          child: topAgents.isEmpty
              ? const Text('No agents recorded yet.', style: TextStyle(color: _muted))
              : Column(
                  children: topAgents
                      .map(
                        (a) => ListTile(
                          dense: true,
                          title: Text(a['fullName']?.toString() ?? 'Agent'),
                          subtitle: Text(a['businessName']?.toString() ?? ''),
                          trailing: Text(
                            '${a['listingsCount'] ?? 0} listings • ${a['totalViews'] ?? 0} views',
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                        ),
                      )
                      .toList(),
                ),
        ),
      ],
    );
  }

  Widget _buildListingsTab() {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: Wrap(
            spacing: 8,
            children: const ['ALL', 'PENDING_APPROVAL', 'AVAILABLE', 'REJECTED', 'RENTED', 'SOLD', 'SUSPENDED']
                .map(
                  (st) => ChoiceChip(
                    label: Text(st),
                    selected: _listingStatusFilter == st,
                    onSelected: (_) {
                      setState(() => _listingStatusFilter = st);
                      _loadAll();
                    },
                  ),
                )
                .toList(),
          ),
        ),
        Expanded(
          child: _listings.isEmpty
              ? const Center(child: Text('No property listings found.', style: TextStyle(color: _muted)))
              : ListView.builder(
                  padding: const EdgeInsets.all(16),
                  itemCount: _listings.length,
                  itemBuilder: (_, int i) {
                    final Map<String, dynamic> p = _listings[i];
                    final String id = p['id'].toString();
                    return Card(
                      margin: const EdgeInsets.only(bottom: 10),
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    '${p['title']} (${p['propertyCode']})',
                                    style: const TextStyle(fontWeight: FontWeight.w800),
                                  ),
                                ),
                                Chip(label: Text('${p['status']}')),
                              ],
                            ),
                            Text(
                              '${_fmtNgn((p['price'] as num?) ?? 0)} • ${p['city']}, ${p['state']} • Views: ${p['viewsCount'] ?? 0} • Reports: ${p['reportsCount'] ?? 0}',
                              style: const TextStyle(fontSize: 12, color: _muted),
                            ),
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 8,
                              runSpacing: 6,
                              children: [
                                FilledButton(
                                  key: Key('admin_prop_approve_$id'),
                                  style: FilledButton.styleFrom(backgroundColor: _emerald),
                                  onPressed: () async {
                                    await _api.moderateProperty(id, 'APPROVE');
                                    _snack('Property approved.');
                                    _loadAll();
                                  },
                                  child: const Text('Approve'),
                                ),
                                OutlinedButton(
                                  onPressed: () async {
                                    final String? r = await _askReason('Reject Property');
                                    if (r != null && r.isNotEmpty) {
                                      await _api.moderateProperty(id, 'REJECT', reason: r);
                                      _snack('Property rejected.');
                                      _loadAll();
                                    }
                                  },
                                  child: const Text('Reject'),
                                ),
                                OutlinedButton(
                                  onPressed: () async {
                                    await _api.moderateProperty(id, 'MARK_RENTED');
                                    _snack('Marked as Rented.');
                                    _loadAll();
                                  },
                                  child: const Text('Mark Rented'),
                                ),
                                OutlinedButton(
                                  onPressed: () async {
                                    await _api.moderateProperty(id, 'MARK_SOLD');
                                    _snack('Marked as Sold.');
                                    _loadAll();
                                  },
                                  child: const Text('Mark Sold'),
                                ),
                                OutlinedButton(
                                  onPressed: () async {
                                    final String? r = await _askReason('Suspend Property');
                                    if (r != null) {
                                      await _api.moderateProperty(id, 'SUSPEND', reason: r);
                                      _snack('Property suspended.');
                                      _loadAll();
                                    }
                                  },
                                  child: const Text('Suspend'),
                                ),
                                TextButton(
                                  onPressed: () async {
                                    await _api.deleteProperty(id, reason: 'Removed by Head Office');
                                    _snack('Property deleted.');
                                    _loadAll();
                                  },
                                  child: Text('Delete', style: TextStyle(color: Colors.red.shade700)),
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

  Widget _buildAgentsTab() {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: Wrap(
            spacing: 8,
            children: const ['ALL', 'PENDING', 'VERIFIED', 'REJECTED']
                .map(
                  (st) => ChoiceChip(
                    label: Text(st),
                    selected: _agentKycFilter == st,
                    onSelected: (_) {
                      setState(() => _agentKycFilter = st);
                      _loadAll();
                    },
                  ),
                )
                .toList(),
          ),
        ),
        Expanded(
          child: _agents.isEmpty
              ? const Center(child: Text('No registered agents yet.', style: TextStyle(color: _muted)))
              : ListView.builder(
                  padding: const EdgeInsets.all(16),
                  itemCount: _agents.length,
                  itemBuilder: (_, int i) {
                    final Map<String, dynamic> a = _agents[i];
                    final String id = a['id'].toString();
                    return Card(
                      margin: const EdgeInsets.only(bottom: 10),
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    '${a['fullName']} (${a['accountType']})${(a['agentCode']?.toString().isNotEmpty ?? false) ? ' • ${a['agentCode']}' : ''}',
                                    style: const TextStyle(fontWeight: FontWeight.w800),
                                  ),
                                ),
                                Chip(label: Text('${a['kycStatus']} • ${a['status']}')),
                              ],
                            ),
                            Text(
                              '${(a['businessName']?.toString().isNotEmpty ?? false) ? '${a['businessName']} • ' : ''}${a['phone'] ?? ''}${(a['email']?.toString().isNotEmpty ?? false) ? ' • ${a['email']}' : ''}',
                              style: const TextStyle(fontSize: 12, color: _muted),
                            ),
                            if ((a['kycIdType']?.toString().isNotEmpty ?? false) ||
                                (a['kycIdNumber']?.toString().isNotEmpty ?? false))
                              Padding(
                                padding: const EdgeInsets.only(top: 2),
                                child: Text(
                                  'ID: ${a['kycIdType'] ?? ''} ${a['kycIdNumber'] ?? ''} • Listings: ${a['listingsCount'] ?? 0} • Views: ${a['viewsCount'] ?? 0}',
                                  style: const TextStyle(fontSize: 12, color: _muted),
                                ),
                              ),
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 8,
                              runSpacing: 6,
                              children: [
                                if ((a['profilePhotoUrl']?.toString().isNotEmpty ?? false) ||
                                    (a['kycDocumentUrl']?.toString().isNotEmpty ?? false))
                                  OutlinedButton.icon(
                                    icon: const Icon(Icons.verified_user_outlined, size: 16),
                                    onPressed: () {
                                      showDialog<void>(
                                        context: context,
                                        builder: (BuildContext ctx) => AlertDialog(
                                          title: Text('KYC Review — ${a['fullName']}'),
                                          content: SingleChildScrollView(
                                            child: Column(
                                              mainAxisSize: MainAxisSize.min,
                                              crossAxisAlignment: CrossAxisAlignment.start,
                                              children: [
                                                Text('ID Type: ${a['kycIdType'] ?? '-'}'),
                                                Text('ID Number: ${a['kycIdNumber'] ?? '-'}'),
                                                Text('Office: ${a['officeAddress'] ?? '-'}'),
                                                const SizedBox(height: 10),
                                                if (a['profilePhotoUrl']?.toString().isNotEmpty ?? false) ...[
                                                  const Text('Profile Photo:', style: TextStyle(fontWeight: FontWeight.w700)),
                                                  const SizedBox(height: 4),
                                                  Image.network(a['profilePhotoUrl'].toString(), height: 140, fit: BoxFit.contain),
                                                  const SizedBox(height: 10),
                                                ],
                                                if (a['kycDocumentUrl']?.toString().isNotEmpty ?? false) ...[
                                                  const Text('KYC Document:', style: TextStyle(fontWeight: FontWeight.w700)),
                                                  const SizedBox(height: 4),
                                                  Image.network(a['kycDocumentUrl'].toString(), height: 220, fit: BoxFit.contain),
                                                ],
                                              ],
                                            ),
                                          ),
                                          actions: [
                                            TextButton(
                                              onPressed: () => Navigator.of(ctx).pop(),
                                              child: const Text('Close'),
                                            ),
                                          ],
                                        ),
                                      );
                                    },
                                    label: const Text('Review KYC'),
                                  ),
                                FilledButton(
                                  style: FilledButton.styleFrom(backgroundColor: _emerald),
                                  onPressed: () async {
                                    await _api.moderateAgent(id, 'VERIFY');
                                    _snack('${a['accountType'] == 'OWNER' ? 'Owner' : 'Agent'} approved.');
                                    _loadAll();
                                  },
                                  child: Text(a['accountType'] == 'OWNER' ? 'Approve Owner' : 'Verify Agent'),
                                ),
                                OutlinedButton(
                                  onPressed: () async {
                                    final String? r = await _askReason('Reject Agent Verification');
                                    if (r != null && r.isNotEmpty) {
                                      await _api.moderateAgent(id, 'REJECT', reason: r);
                                      _snack('Agent verification rejected.');
                                      _loadAll();
                                    }
                                  },
                                  child: const Text('Reject'),
                                ),
                                OutlinedButton(
                                  onPressed: () async {
                                    final String? r = await _askReason('Suspend Agent');
                                    if (r != null) {
                                      await _api.moderateAgent(id, 'SUSPEND', reason: r);
                                      _snack('Agent suspended.');
                                      _loadAll();
                                    }
                                  },
                                  child: const Text('Suspend'),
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

  Widget _buildPricingTab() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 680),
          child: _sectionCard(
            title: 'Admin-Controlled Properties Pricing',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Enable Paid Listings & Boosts'),
                  subtitle: const Text(
                    'All fees are controlled by Head Office. Keep OFF for free listings.',
                  ),
                  value: _paidEnabled,
                  onChanged: (v) => setState(() => _paidEnabled = v),
                ),
                const SizedBox(height: 10),
                _feeRow('Basic Listing Fee (₦)', _basicFeeCtrl, 'Duration (days)', _basicDaysCtrl),
                const SizedBox(height: 10),
                _feeRow('Featured Listing Fee (₦)', _featuredFeeCtrl, 'Duration (days)', _featuredDaysCtrl),
                const SizedBox(height: 10),
                _feeRow('Premium Agent Subscription (₦)', _subFeeCtrl, 'Duration (days)', _subDaysCtrl),
                const SizedBox(height: 10),
                _feeRow('Promotional Listing Fee (₦)', _promoFeeCtrl, 'Duration (days)', _promoDaysCtrl),
                const SizedBox(height: 16),
                FilledButton(
                  key: const Key('admin_prop_save_pricing_btn'),
                  style: FilledButton.styleFrom(
                    backgroundColor: _forestMid,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                  onPressed: _savingPricing ? null : _savePricing,
                  child: Text(_savingPricing ? 'Saving...' : 'Save Pricing Configuration'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildReportsTab() {
    if (_reports.isEmpty) {
      return const Center(
        child: Text('No reported property listings.', style: TextStyle(color: _muted)),
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: _reports.length,
      itemBuilder: (_, int i) {
        final Map<String, dynamic> r = _reports[i];
        final Map<String, dynamic>? prop =
            r['property'] is Map ? Map<String, dynamic>.from(r['property'] as Map) : null;
        final String id = r['_id'].toString();
        return Card(
          margin: const EdgeInsets.only(bottom: 10),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${r['reason']} • ${prop?['title'] ?? 'Property'}',
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                    ),
                    Chip(label: Text('${r['status']}')),
                  ],
                ),
                if ((r['details']?.toString() ?? '').isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(r['details'].toString()),
                  ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  children: [
                    FilledButton(
                      style: FilledButton.styleFrom(backgroundColor: Colors.red.shade700),
                      onPressed: () async {
                        await _api.reviewReport(
                          id,
                          status: 'RESOLVED',
                          adminNotes: 'Listing suspended after fraud review',
                          suspendListing: true,
                        );
                        _snack('Report resolved and listing suspended.');
                        _loadAll();
                      },
                      child: const Text('Suspend Listing & Resolve'),
                    ),
                    OutlinedButton(
                      onPressed: () async {
                        await _api.reviewReport(
                          id,
                          status: 'DISMISSED',
                          adminNotes: 'Reviewed and dismissed',
                        );
                        _snack('Report dismissed.');
                        _loadAll();
                      },
                      child: const Text('Dismiss'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _feeRow(
    String labelA,
    TextEditingController ctrlA,
    String labelB,
    TextEditingController ctrlB,
  ) =>
      Row(
        children: [
          Expanded(
            flex: 2,
            child: TextField(
              controller: ctrlA,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                labelText: labelA,
                border: const OutlineInputBorder(),
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: TextField(
              controller: ctrlB,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                labelText: labelB,
                border: const OutlineInputBorder(),
              ),
            ),
          ),
        ],
      );

  Widget _kpi(String label, String val, Color color) => Container(
        width: 180,
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: const Color(0xFFE2E8F0)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: const TextStyle(fontSize: 12, color: _muted)),
            const SizedBox(height: 6),
            Text(
              val,
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: color),
            ),
          ],
        ),
      );

  Widget _sectionCard({required String title, required Widget child}) => Material(
        color: Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: const BorderSide(color: Color(0xFFE2E8F0)),
        ),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: _ink)),
              const SizedBox(height: 10),
              child,
            ],
          ),
        ),
      );
}
