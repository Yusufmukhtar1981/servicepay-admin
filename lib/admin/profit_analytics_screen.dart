import 'package:flutter/material.dart';

import 'profit_analytics_api.dart';

String _formatCommas(String digits) {
  final StringBuffer out = StringBuffer();
  for (int i = 0; i < digits.length; i++) {
    final int rem = digits.length - i;
    if (i > 0 && rem % 3 == 0) out.write(',');
    out.write(digits[i]);
  }
  return out.toString();
}

String _formatNgn(double amount) {
  final bool neg = amount < 0;
  final String fixed = amount.abs().toStringAsFixed(2);
  final List<String> parts = fixed.split('.');
  return '${neg ? '-' : ''}₦${_formatCommas(parts[0])}.${parts[1]}';
}

String _formatInt(int value) {
  final bool neg = value < 0;
  return '${neg ? '-' : ''}${_formatCommas(value.abs().toString())}';
}

String _two(int n) => n.toString().padLeft(2, '0');

String _formatIsoDay(DateTime d) => '${d.year}-${_two(d.month)}-${_two(d.day)}';

class ProfitAnalyticsScreen extends StatefulWidget {
  const ProfitAnalyticsScreen({super.key, this.api});

  final ProfitAnalyticsApi? api;

  @override
  State<ProfitAnalyticsScreen> createState() => _ProfitAnalyticsScreenState();
}

class _ProfitAnalyticsScreenState extends State<ProfitAnalyticsScreen>
    with SingleTickerProviderStateMixin {
  static const Color _forestDark = Color(0xFF0B3D24);
  static const Color _forestMid = Color(0xFF14532D);
  static const Color _emerald = Color(0xFF16A34A);
  static const Color _surfaceBg = Color(0xFFF4F7F5);
  static const Color _ink = Color(0xFF0F172A);
  static const Color _muted = Color(0xFF64748B);

  static const List<MapEntry<String, String>> _periodOptions =
      <MapEntry<String, String>>[
    MapEntry('today', 'Today'),
    MapEntry('yesterday', 'Yesterday'),
    MapEntry('this_week', 'This Week'),
    MapEntry('last_week', 'Last Week'),
    MapEntry('this_month', 'This Month'),
    MapEntry('last_month', 'Last Month'),
    MapEntry('this_year', 'This Year'),
    MapEntry('previous_year', 'Previous Year'),
    MapEntry('custom', 'Custom Range'),
    MapEntry('all_time', 'All Time'),
  ];

  static const List<MapEntry<String, String>> _serviceOptions =
      <MapEntry<String, String>>[
    MapEntry('ALL', 'All Services'),
    MapEntry('DATA', 'Data'),
    MapEntry('AIRTIME', 'Airtime'),
    MapEntry('ELECTRICITY', 'Electricity'),
    MapEntry('CABLE', 'Cable TV'),
    MapEntry('EXAM_PIN', 'Exam PIN'),
    MapEntry('OTHER', 'Other Services'),
  ];

  late final ProfitAnalyticsApi _api;
  late final TabController _tabController;
  final TextEditingController _customerSearchController =
      TextEditingController();
  final TextEditingController _txSearchController = TextEditingController();

  String _period = 'this_month';
  String _customFrom = '';
  String _customTo = '';
  String _serviceFilter = 'ALL';
  String _trendGranularity = 'daily';

  // Customer table state
  String _customerSort = 'highest_profit';
  int _customerPage = 1;
  bool _loadingCustomers = false;
  List<Map<String, dynamic>> _customers = <Map<String, dynamic>>[];
  int _customerTotal = 0;
  int _customerPages = 1;

  // Transactions table state
  String _txStatusFilter = 'ALL';
  String _txVerificationFilter = 'ALL';
  int _txPage = 1;
  bool _loadingTx = false;
  List<Map<String, dynamic>> _transactions = <Map<String, dynamic>>[];
  int _txTotal = 0;
  int _txPages = 1;

  // Overview state
  bool _loadingOverview = true;
  bool _exporting = false;
  String? _error;
  Map<String, dynamic> _overview = <String, dynamic>{};
  List<Map<String, dynamic>> _services = <Map<String, dynamic>>[];
  Map<String, List<Map<String, dynamic>>> _trends =
      <String, List<Map<String, dynamic>>>{};

  @override
  void initState() {
    super.initState();
    _api = widget.api ?? ProfitAnalyticsApi();
    _tabController = TabController(length: 3, vsync: this);
    _loadAll();
  }

  @override
  void dispose() {
    _tabController.dispose();
    _customerSearchController.dispose();
    _txSearchController.dispose();
    super.dispose();
  }

  Map<String, String> _baseQuery() {
    final Map<String, String> q = <String, String>{
      'period': _period,
      if (_serviceFilter != 'ALL') 'service': _serviceFilter,
    };
    if (_period == 'custom') {
      if (_customFrom.isNotEmpty) q['from'] = _customFrom;
      if (_customTo.isNotEmpty) q['to'] = _customTo;
    }
    return q;
  }

  Future<void> _loadAll() async {
    await Future.wait<void>(<Future<void>>[
      _loadOverview(),
      _loadCustomers(resetPage: true),
      _loadTransactions(resetPage: true),
    ]);
  }

  Future<void> _loadOverview() async {
    setState(() {
      _loadingOverview = true;
      _error = null;
    });
    try {
      final Map<String, dynamic> data =
          await _api.overview(filters: _baseQuery());
      if (!mounted) return;
      final Map<String, dynamic> rawTrends =
          (data['trends'] is Map) ? Map<String, dynamic>.from(data['trends']) : {};
      setState(() {
        _overview = (data['overview'] is Map)
            ? Map<String, dynamic>.from(data['overview'])
            : <String, dynamic>{};
        _services = (data['services'] is List)
            ? (data['services'] as List)
                .whereType<Map>()
                .map((m) => Map<String, dynamic>.from(m))
                .toList()
            : <Map<String, dynamic>>[];
        _trends = <String, List<Map<String, dynamic>>>{
          for (final String k in const ['daily', 'weekly', 'monthly', 'yearly'])
            k: (rawTrends[k] is List)
                ? (rawTrends[k] as List)
                    .whereType<Map>()
                    .map((m) => Map<String, dynamic>.from(m))
                    .toList()
                : <Map<String, dynamic>>[],
        };
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loadingOverview = false);
    }
  }

  Future<void> _loadCustomers({bool resetPage = false}) async {
    if (resetPage) _customerPage = 1;
    setState(() => _loadingCustomers = true);
    try {
      final Map<String, String> q = <String, String>{
        ..._baseQuery(),
        'sort': _customerSort,
        'page': '$_customerPage',
        'limit': '25',
        if (_customerSearchController.text.trim().isNotEmpty)
          'q': _customerSearchController.text.trim(),
      };
      final Map<String, dynamic> data = await _api.customers(filters: q);
      if (!mounted) return;
      setState(() {
        _customers = (data['items'] is List)
            ? (data['items'] as List)
                .whereType<Map>()
                .map((m) => Map<String, dynamic>.from(m))
                .toList()
            : <Map<String, dynamic>>[];
        _customerTotal = _intVal(data['total']);
        _customerPages = (_intVal(data['pages'])).clamp(1, 999999);
      });
    } catch (e) {
      if (mounted) _showSnack(e.toString(), isError: true);
    } finally {
      if (mounted) setState(() => _loadingCustomers = false);
    }
  }

  Future<void> _loadTransactions({bool resetPage = false}) async {
    if (resetPage) _txPage = 1;
    setState(() => _loadingTx = true);
    try {
      final Map<String, String> q = <String, String>{
        ..._baseQuery(),
        'page': '$_txPage',
        'limit': '25',
        if (_txStatusFilter != 'ALL') 'status': _txStatusFilter,
        if (_txVerificationFilter != 'ALL')
          'verification': _txVerificationFilter,
        if (_txSearchController.text.trim().isNotEmpty)
          'q': _txSearchController.text.trim(),
      };
      final Map<String, dynamic> data = await _api.transactions(filters: q);
      if (!mounted) return;
      setState(() {
        _transactions = (data['items'] is List)
            ? (data['items'] as List)
                .whereType<Map>()
                .map((m) => Map<String, dynamic>.from(m))
                .toList()
            : <Map<String, dynamic>>[];
        _txTotal = _intVal(data['total']);
        _txPages = (_intVal(data['pages'])).clamp(1, 999999);
      });
    } catch (e) {
      if (mounted) _showSnack(e.toString(), isError: true);
    } finally {
      if (mounted) setState(() => _loadingTx = false);
    }
  }

  Future<void> _pickCustomRange() async {
    final DateTime now = DateTime.now();
    final DateTimeRange? picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2023, 1, 1),
      lastDate: DateTime(now.year + 1, 12, 31),
      initialDateRange: DateTimeRange(
        start: now.subtract(const Duration(days: 7)),
        end: now,
      ),
    );
    if (picked == null) return;
    setState(() {
      _period = 'custom';
      _customFrom = _formatIsoDay(picked.start);
      _customTo = _formatIsoDay(picked.end);
    });
    await _loadAll();
  }

  Future<void> _export(String format, String reportType) async {
    if (_exporting) return;
    setState(() => _exporting = true);
    try {
      final Map<String, String> q = <String, String>{
        ..._baseQuery(),
        if (reportType == 'customers') ...<String, String>{
          'sort': _customerSort,
          if (_customerSearchController.text.trim().isNotEmpty)
            'q': _customerSearchController.text.trim(),
        } else ...<String, String>{
          if (_txStatusFilter != 'ALL') 'status': _txStatusFilter,
          if (_txVerificationFilter != 'ALL')
            'verification': _txVerificationFilter,
          if (_txSearchController.text.trim().isNotEmpty)
            'q': _txSearchController.text.trim(),
        },
      };
      await _api.exportReport(
        format: format,
        reportType: reportType,
        filters: q,
      );
      if (mounted) {
        _showSnack(
          'Downloaded ${reportType == 'customers' ? 'Customer Profit' : 'Transaction Profit'} ${format.toUpperCase()} report.',
        );
      }
    } catch (e) {
      if (mounted) _showSnack(e.toString(), isError: true);
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  void _openCustomerDrillDown(Map<String, dynamic> customer) {
    final String customerId = customer['customerId']?.toString() ?? '';
    final String customerName = customer['customerName']?.toString() ?? 'Customer';
    final String phone = customer['phone']?.toString() ?? '';
    if (customerId.isEmpty) return;

    showDialog<void>(
      context: context,
      builder: (BuildContext ctx) => _CustomerProfitHistoryDialog(
        api: _api,
        customerId: customerId,
        customerName: customerName,
        phone: phone,
        baseFilters: _baseQuery(),
      ),
    );
  }

  void _showSnack(String message, {bool isError = false}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: isError ? Colors.red.shade700 : _forestMid,
      ),
    );
  }

  double _numVal(dynamic v) =>
      (v is num) ? v.toDouble() : double.tryParse('${v ?? 0}') ?? 0.0;
  int _intVal(dynamic v) =>
      (v is int) ? v : int.tryParse('${v ?? 0}') ?? 0;

  String _formatLagosDate(String? iso) {
    if (iso == null || iso.isEmpty) return '-';
    final DateTime? parsed = DateTime.tryParse(iso);
    if (parsed == null) return iso;
    final DateTime wat = parsed.toUtc().add(const Duration(hours: 1));
    const List<String> months = <String>[
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
    ];
    return '${_two(wat.day)} ${months[wat.month - 1]} ${wat.year}, ${_two(wat.hour)}:${_two(wat.minute)} WAT';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _surfaceBg,
      body: SafeArea(
        child: Column(
          children: [
            _buildHeader(),
            _buildPeriodAndActionBar(),
            Material(
              color: Colors.white,
              child: TabBar(
                controller: _tabController,
                labelColor: _forestDark,
                unselectedLabelColor: _muted,
                indicatorColor: _emerald,
                indicatorWeight: 3,
                tabs: [
                  const Tab(text: 'Overview & Services'),
                  Tab(text: 'Customer Profit (${_formatInt(_customerTotal)})'),
                  Tab(text: 'Transaction History (${_formatInt(_txTotal)})'),
                ],
              ),
            ),
            Expanded(
              child: TabBarView(
                controller: _tabController,
                children: [
                  _buildOverviewTab(),
                  _buildCustomersTab(),
                  _buildTransactionsTab(),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 14),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: <Color>[_forestDark, _forestMid],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: Wrap(
        spacing: 12,
        runSpacing: 10,
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          const Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'ServicePay Profit Analytics',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                ),
              ),
              SizedBox(height: 3),
              Text(
                'Net Profit = Customer Amount Paid − Actual Provider Cost (Africa/Lagos WAT)',
                style: TextStyle(
                  color: Color(0xFFBBF7D0),
                  fontSize: 12.5,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _exportMenuButton(),
              OutlinedButton.icon(
                onPressed: _loadingOverview ? null : _loadAll,
                style: OutlinedButton.styleFrom(
                  foregroundColor: Colors.white,
                  side: const BorderSide(color: Color(0xFF4ADE80)),
                ),
                icon: const Icon(Icons.refresh_rounded, size: 17),
                label: const Text('Refresh'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _exportMenuButton() {
    return PopupMenuButton<String>(
      key: const Key('profit_export_menu_button'),
      enabled: !_exporting,
      onSelected: (String value) {
        final List<String> parts = value.split(':');
        if (parts.length == 2) _export(parts[0], parts[1]);
      },
      itemBuilder: (_) => const <PopupMenuEntry<String>>[
        PopupMenuItem(
          value: 'xlsx:customers',
          child: Text('Customer Profit Report (Excel .xlsx)'),
        ),
        PopupMenuItem(
          value: 'pdf:customers',
          child: Text('Customer Profit Report (PDF)'),
        ),
        PopupMenuDivider(),
        PopupMenuItem(
          value: 'xlsx:transactions',
          child: Text('Transaction Profit History (Excel .xlsx)'),
        ),
        PopupMenuItem(
          value: 'pdf:transactions',
          child: Text('Transaction Profit History (PDF)'),
        ),
      ],
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: _emerald,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (_exporting)
              const SizedBox(
                width: 15,
                height: 15,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Colors.white,
                ),
              )
            else
              const Icon(Icons.download_rounded, size: 17, color: Colors.white),
            const SizedBox(width: 6),
            Text(
              _exporting ? 'Exporting...' : 'Export Excel / PDF',
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w700,
                fontSize: 13,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPeriodAndActionBar() {
    return Container(
      width: double.infinity,
      color: Colors.white,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          ..._periodOptions.map((MapEntry<String, String> entry) {
            final bool selected = _period == entry.key;
            return ChoiceChip(
              key: Key('profit_period_${entry.key}'),
              label: Text(
                entry.key == 'custom' && _customFrom.isNotEmpty
                    ? '$_customFrom → $_customTo'
                    : entry.value,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: selected ? Colors.white : _ink,
                ),
              ),
              selected: selected,
              selectedColor: _forestMid,
              backgroundColor: const Color(0xFFF1F5F9),
              onSelected: (_) async {
                if (entry.key == 'custom') {
                  await _pickCustomRange();
                } else {
                  setState(() => _period = entry.key);
                  await _loadAll();
                }
              },
            );
          }),
          const SizedBox(width: 8),
          DropdownButtonHideUnderline(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              decoration: BoxDecoration(
                color: const Color(0xFFF1F5F9),
                borderRadius: BorderRadius.circular(8),
              ),
              child: DropdownButton<String>(
                key: const Key('profit_service_dropdown'),
                value: _serviceFilter,
                items: _serviceOptions
                    .map(
                      (e) => DropdownMenuItem<String>(
                        value: e.key,
                        child: Text(e.value, style: const TextStyle(fontSize: 13)),
                      ),
                    )
                    .toList(),
                onChanged: (String? v) {
                  if (v == null) return;
                  setState(() => _serviceFilter = v);
                  _loadAll();
                },
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildOverviewTab() {
    if (_loadingOverview) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.error_outline, color: Colors.red, size: 36),
              const SizedBox(height: 8),
              Text(_error!, textAlign: TextAlign.center),
              const SizedBox(height: 12),
              FilledButton(onPressed: _loadAll, child: const Text('Retry')),
            ],
          ),
        ),
      );
    }

    final int unverifiedCount = _intVal(_overview['unverifiedProfitTransactions']);

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (unverifiedCount > 0)
            Container(
              width: double.infinity,
              margin: const EdgeInsets.only(bottom: 14),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFFFFFBEB),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFF59E0B)),
              ),
              child: Row(
                children: [
                  const Icon(Icons.info_outline_rounded,
                      color: Color(0xFFB45309), size: 20),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      '${_formatInt(unverifiedCount)} successful transactions in this period lack recorded provider cost and are marked Unverified Profit (excluded from Net Profit totals; never estimated).',
                      style: const TextStyle(
                        color: Color(0xFF92400E),
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          _buildKpiGrid(),
          const SizedBox(height: 18),
          _buildTrendChartCard(),
          const SizedBox(height: 18),
          _buildServiceBreakdownCard(),
        ],
      ),
    );
  }

  Widget _buildKpiGrid() {
    final List<Map<String, dynamic>> cards = <Map<String, dynamic>>[
      {
        'label': 'Total Net Profit',
        'value': _formatNgn(_numVal(_overview['totalNetProfit'])),
        'sub':
            '${_formatInt(_intVal(_overview['verifiedProfitTransactions']))} verified tx',
        'highlight': true,
      },
      {
        'label': 'Total Gross Revenue',
        'value': _formatNgn(_numVal(_overview['totalGrossRevenue'])),
        'sub':
            'Verified rev: ${_formatNgn(_numVal(_overview['verifiedGrossRevenue']))}',
      },
      {
        'label': 'Total Provider Cost',
        'value': _formatNgn(_numVal(_overview['totalProviderCost'])),
        'sub': 'Verified provider costs only',
      },
      {
        'label': 'Avg Profit / Transaction',
        'value': _formatNgn(_numVal(_overview['averageProfitPerTransaction'])),
        'sub': 'Across verified transactions',
      },
      {
        'label': 'Successful Transactions',
        'value': _formatInt(_intVal(_overview['totalSuccessfulTransactions'])),
        'sub':
            '${_formatInt(_intVal(_overview['unverifiedProfitTransactions']))} unverified cost',
      },
      {
        'label': 'Failed Transactions',
        'value': _formatInt(_intVal(_overview['failedTransactions'])),
        'sub': 'Excluded from profit',
      },
      {
        'label': 'Pending Transactions',
        'value': _formatInt(_intVal(_overview['pendingTransactions'])),
        'sub': 'Excluded from profit',
      },
      {
        'label': 'Refunded Transactions',
        'value': _formatInt(_intVal(_overview['refundedTransactions'])),
        'sub':
            'Reversed: ${_formatNgn(_numVal(_overview['totalRefundedAmount']))}',
      },
    ];

    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final int cols = constraints.maxWidth >= 1000
            ? 4
            : constraints.maxWidth >= 640
                ? 2
                : 1;
        final double width =
            (constraints.maxWidth - (cols - 1) * 12) / cols;
        return Wrap(
          spacing: 12,
          runSpacing: 12,
          children: cards.map((Map<String, dynamic> c) {
            final bool hl = c['highlight'] == true;
            return Container(
              width: width,
              padding: const EdgeInsets.all(15),
              decoration: BoxDecoration(
                color: hl ? _forestDark : Colors.white,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: hl
                      ? _emerald
                      : const Color(0xFFE2E8F0),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    c['label'] as String,
                    style: TextStyle(
                      color: hl ? const Color(0xFFBBF7D0) : _muted,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 6),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      c['value'] as String,
                      style: TextStyle(
                        color: hl ? Colors.white : _ink,
                        fontSize: 21,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    c['sub'] as String,
                    style: TextStyle(
                      color: hl
                          ? Colors.white.withValues(alpha: 0.78)
                          : _muted,
                      fontSize: 11.5,
                    ),
                  ),
                ],
              ),
            );
          }).toList(),
        );
      },
    );
  }

  Widget _buildTrendChartCard() {
    final List<Map<String, dynamic>> series =
        _trends[_trendGranularity] ?? <Map<String, dynamic>>[];
    final List<Map<String, dynamic>> visible =
        series.length > 20 ? series.sublist(series.length - 20) : series;
    double maxProfit = 0;
    for (final Map<String, dynamic> pt in visible) {
      final double v = _numVal(pt['netProfit']);
      if (v > maxProfit) maxProfit = v;
    }

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 10,
            runSpacing: 8,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              const Text(
                'Net Profit Trends',
                style: TextStyle(
                  color: _ink,
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                ),
              ),
              Wrap(
                spacing: 6,
                children: const [
                  MapEntry('daily', 'Daily'),
                  MapEntry('weekly', 'Weekly'),
                  MapEntry('monthly', 'Monthly'),
                  MapEntry('yearly', 'Yearly'),
                ].map((e) {
                  final bool active = _trendGranularity == e.key;
                  return ChoiceChip(
                    key: Key('profit_trend_${e.key}'),
                    label: Text(
                      e.value,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: active ? Colors.white : _ink,
                      ),
                    ),
                    selected: active,
                    selectedColor: _forestMid,
                    onSelected: (_) => setState(() => _trendGranularity = e.key),
                  );
                }).toList(),
              ),
            ],
          ),
          const SizedBox(height: 16),
          if (visible.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 28),
              child: Center(
                child: Text(
                  'No realized transactions in this period.',
                  style: TextStyle(color: _muted),
                ),
              ),
            )
          else
            SizedBox(
              height: 190,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: visible.map((Map<String, dynamic> pt) {
                  final double profit = _numVal(pt['netProfit']);
                  final double ratio =
                      maxProfit > 0 ? (profit / maxProfit).clamp(0.04, 1.0) : 0.04;
                  final String label = pt['bucket']?.toString() ?? '';
                  final String shortLabel = label.length > 7
                      ? label.substring(label.length - 5)
                      : label;
                  return Expanded(
                    child: Tooltip(
                      message:
                          '$label\nNet Profit: ${_formatNgn(profit)}\nRevenue: ${_formatNgn(_numVal(pt['grossRevenue']))}\nSuccessful Tx: ${_intVal(pt['successfulTransactions'])}',
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 3),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            Expanded(
                              child: Align(
                                alignment: Alignment.bottomCenter,
                                child: FractionallySizedBox(
                                  heightFactor: ratio,
                                  child: Container(
                                    decoration: BoxDecoration(
                                      color: profit > 0
                                          ? _emerald
                                          : const Color(0xFFCBD5E1),
                                      borderRadius: const BorderRadius.vertical(
                                        top: Radius.circular(6),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              shortLabel,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 10,
                                color: _muted,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildServiceBreakdownCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Service Profit Breakdown',
            style: TextStyle(
              color: _ink,
              fontSize: 16,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 12),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: DataTable(
              headingRowColor:
                  WidgetStateProperty.all(const Color(0xFFF8FAFC)),
              columns: const [
                DataColumn(label: Text('Service')),
                DataColumn(label: Text('Successful Tx'), numeric: true),
                DataColumn(label: Text('Verified / Unverified'), numeric: true),
                DataColumn(label: Text('Gross Revenue'), numeric: true),
                DataColumn(label: Text('Provider Cost'), numeric: true),
                DataColumn(label: Text('Net Profit'), numeric: true),
              ],
              rows: _services.map((Map<String, dynamic> s) {
                return DataRow(
                  cells: [
                    DataCell(Text(
                      s['label']?.toString() ?? '',
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    )),
                    DataCell(Text(_formatInt(_intVal(s['transactionCount'])))),
                    DataCell(Text(
                      '${_intVal(s['verifiedCount'])} / ${_intVal(s['unverifiedCount'])}',
                    )),
                    DataCell(Text(_formatNgn(_numVal(s['grossRevenue'])))),
                    DataCell(Text(_formatNgn(_numVal(s['providerCost'])))),
                    DataCell(Text(
                      _formatNgn(_numVal(s['netProfit'])),
                      style: const TextStyle(
                        color: _forestMid,
                        fontWeight: FontWeight.w800,
                      ),
                    )),
                  ],
                );
              }).toList(),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCustomersTab() {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: const Color(0xFFE2E8F0)),
        ),
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.all(14),
              child: Wrap(
                spacing: 10,
                runSpacing: 10,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  SizedBox(
                    width: 280,
                    child: TextField(
                      key: const Key('profit_customer_search_field'),
                      controller: _customerSearchController,
                      decoration: InputDecoration(
                        hintText: 'Search customer name, phone or ID',
                        prefixIcon: const Icon(Icons.search, size: 19),
                        isDense: true,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      onSubmitted: (_) => _loadCustomers(resetPage: true),
                    ),
                  ),
                  DropdownButton<String>(
                    key: const Key('profit_customer_sort_dropdown'),
                    value: _customerSort,
                    items: const [
                      DropdownMenuItem(
                        value: 'highest_profit',
                        child: Text('Sort: Highest Profit'),
                      ),
                      DropdownMenuItem(
                        value: 'lowest_profit',
                        child: Text('Sort: Lowest Profit'),
                      ),
                      DropdownMenuItem(
                        value: 'volume',
                        child: Text('Sort: Transaction Volume'),
                      ),
                    ],
                    onChanged: (String? v) {
                      if (v == null) return;
                      setState(() => _customerSort = v);
                      _loadCustomers(resetPage: true);
                    },
                  ),
                  FilledButton(
                    onPressed: () => _loadCustomers(resetPage: true),
                    style: FilledButton.styleFrom(backgroundColor: _forestMid),
                    child: const Text('Apply'),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: _loadingCustomers
                  ? const Center(child: CircularProgressIndicator())
                  : _customers.isEmpty
                      ? const Center(
                          child: Text(
                            'No customer profit records match your filters.',
                            style: TextStyle(color: _muted),
                          ),
                        )
                      : SingleChildScrollView(
                          child: SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            child: DataTable(
                              showCheckboxColumn: false,
                              headingRowColor: WidgetStateProperty.all(
                                const Color(0xFFF8FAFC),
                              ),
                              columns: const [
                                DataColumn(label: Text('Customer Name')),
                                DataColumn(label: Text('Customer ID')),
                                DataColumn(label: Text('Phone Number')),
                                DataColumn(label: Text('Total Tx'), numeric: true),
                                DataColumn(label: Text('Amount Paid'), numeric: true),
                                DataColumn(label: Text('Provider Cost'), numeric: true),
                                DataColumn(label: Text('Profit Generated'), numeric: true),
                              ],
                              rows: _customers.map((Map<String, dynamic> c) {
                                final String cid = c['customerId']?.toString() ?? '';
                                return DataRow(
                                  onSelectChanged: (_) =>
                                      _openCustomerDrillDown(c),
                                  cells: [
                                    DataCell(Text(
                                      c['customerName']?.toString() ?? 'Customer',
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w700,
                                        color: _forestDark,
                                      ),
                                    )),
                                    DataCell(Text(
                                      cid.length > 10
                                          ? '${cid.substring(0, 10)}…'
                                          : cid,
                                    )),
                                    DataCell(Text(c['phone']?.toString() ?? '')),
                                    DataCell(Text(
                                      _formatInt(_intVal(c['totalTransactions'])),
                                    )),
                                    DataCell(Text(
                                      _formatNgn(_numVal(c['totalAmountPaid'])),
                                    )),
                                    DataCell(Text(
                                      _formatNgn(_numVal(c['totalProviderCost'])),
                                    )),
                                    DataCell(Text(
                                      _formatNgn(_numVal(c['totalProfitGenerated'])),
                                      style: const TextStyle(
                                        color: _forestMid,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    )),
                                  ],
                                );
                              }).toList(),
                            ),
                          ),
                        ),
            ),
            _paginationBar(
              page: _customerPage,
              pages: _customerPages,
              total: _customerTotal,
              onPrev: _customerPage > 1
                  ? () {
                      setState(() => _customerPage--);
                      _loadCustomers();
                    }
                  : null,
              onNext: _customerPage < _customerPages
                  ? () {
                      setState(() => _customerPage++);
                      _loadCustomers();
                    }
                  : null,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTransactionsTab() {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: const Color(0xFFE2E8F0)),
        ),
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.all(14),
              child: Wrap(
                spacing: 10,
                runSpacing: 10,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  SizedBox(
                    width: 260,
                    child: TextField(
                      key: const Key('profit_tx_search_field'),
                      controller: _txSearchController,
                      decoration: InputDecoration(
                        hintText: 'Search reference, customer or phone',
                        prefixIcon: const Icon(Icons.search, size: 19),
                        isDense: true,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      onSubmitted: (_) => _loadTransactions(resetPage: true),
                    ),
                  ),
                  DropdownButton<String>(
                    value: _txStatusFilter,
                    items: const [
                      DropdownMenuItem(value: 'ALL', child: Text('All Statuses')),
                      DropdownMenuItem(value: 'SUCCESSFUL', child: Text('Successful')),
                      DropdownMenuItem(value: 'FAILED', child: Text('Failed')),
                      DropdownMenuItem(value: 'PENDING', child: Text('Pending')),
                      DropdownMenuItem(value: 'REFUNDED', child: Text('Refunded')),
                    ],
                    onChanged: (String? v) {
                      if (v == null) return;
                      setState(() => _txStatusFilter = v);
                      _loadTransactions(resetPage: true);
                    },
                  ),
                  DropdownButton<String>(
                    key: const Key('profit_tx_verification_dropdown'),
                    value: _txVerificationFilter,
                    items: const [
                      DropdownMenuItem(value: 'ALL', child: Text('All Verification')),
                      DropdownMenuItem(value: 'VERIFIED', child: Text('Verified Profit')),
                      DropdownMenuItem(value: 'UNVERIFIED', child: Text('Unverified Profit')),
                    ],
                    onChanged: (String? v) {
                      if (v == null) return;
                      setState(() => _txVerificationFilter = v);
                      _loadTransactions(resetPage: true);
                    },
                  ),
                  FilledButton(
                    onPressed: () => _loadTransactions(resetPage: true),
                    style: FilledButton.styleFrom(backgroundColor: _forestMid),
                    child: const Text('Apply'),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: _loadingTx
                  ? const Center(child: CircularProgressIndicator())
                  : _transactions.isEmpty
                      ? const Center(
                          child: Text(
                            'No transactions match your filters.',
                            style: TextStyle(color: _muted),
                          ),
                        )
                      : SingleChildScrollView(
                          child: SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            child: DataTable(
                              headingRowColor: WidgetStateProperty.all(
                                const Color(0xFFF8FAFC),
                              ),
                              columns: const [
                                DataColumn(label: Text('Reference')),
                                DataColumn(label: Text('Customer')),
                                DataColumn(label: Text('Service')),
                                DataColumn(label: Text('Amount Paid'), numeric: true),
                                DataColumn(label: Text('Provider Cost'), numeric: true),
                                DataColumn(label: Text('Net Profit'), numeric: true),
                                DataColumn(label: Text('Status')),
                                DataColumn(label: Text('Date & Time')),
                              ],
                              rows: _transactions.map((Map<String, dynamic> t) {
                                final bool verified =
                                    t['profitStatus'] == 'VERIFIED';
                                final bool unverified =
                                    t['profitStatus'] == 'UNVERIFIED';
                                return DataRow(
                                  cells: [
                                    DataCell(Text(t['reference']?.toString() ?? '')),
                                    DataCell(Text(
                                      t['customerName']?.toString() ?? 'Customer',
                                    )),
                                    DataCell(Text(t['serviceType']?.toString() ?? '')),
                                    DataCell(Text(
                                      _formatNgn(_numVal(t['amountPaid'])),
                                    )),
                                    DataCell(
                                      verified
                                          ? Text(_formatNgn(_numVal(t['providerCost'])))
                                          : Text(
                                              unverified ? 'Unverified Profit' : '-',
                                              style: TextStyle(
                                                color: unverified
                                                    ? const Color(0xFFB45309)
                                                    : _muted,
                                                fontWeight: FontWeight.w600,
                                                fontSize: 12,
                                              ),
                                            ),
                                    ),
                                    DataCell(
                                      verified
                                          ? Text(
                                              _formatNgn(_numVal(t['netProfit'])),
                                              style: const TextStyle(
                                                color: _forestMid,
                                                fontWeight: FontWeight.w800,
                                              ),
                                            )
                                          : Text(
                                              unverified ? 'Unverified Profit' : '-',
                                              style: TextStyle(
                                                color: unverified
                                                    ? const Color(0xFFB45309)
                                                    : _muted,
                                                fontWeight: FontWeight.w600,
                                                fontSize: 12,
                                              ),
                                            ),
                                    ),
                                    DataCell(_statusChip(t['status']?.toString() ?? '')),
                                    DataCell(Text(
                                      _formatLagosDate(t['createdAt']?.toString()),
                                      style: const TextStyle(fontSize: 12),
                                    )),
                                  ],
                                );
                              }).toList(),
                            ),
                          ),
                        ),
            ),
            _paginationBar(
              page: _txPage,
              pages: _txPages,
              total: _txTotal,
              onPrev: _txPage > 1
                  ? () {
                      setState(() => _txPage--);
                      _loadTransactions();
                    }
                  : null,
              onNext: _txPage < _txPages
                  ? () {
                      setState(() => _txPage++);
                      _loadTransactions();
                    }
                  : null,
            ),
          ],
        ),
      ),
    );
  }

  Widget _statusChip(String status) {
    final String upper = status.toUpperCase();
    final Color bg = upper == 'SUCCESSFUL'
        ? const Color(0xFFDCFCE7)
        : upper == 'REFUNDED'
            ? const Color(0xFFFEF3C7)
            : upper == 'FAILED'
                ? const Color(0xFFFEE2E2)
                : const Color(0xFFE2E8F0);
    final Color fg = upper == 'SUCCESSFUL'
        ? const Color(0xFF166534)
        : upper == 'REFUNDED'
            ? const Color(0xFF92400E)
            : upper == 'FAILED'
                ? const Color(0xFF991B1B)
                : const Color(0xFF334155);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        upper,
        style: TextStyle(color: fg, fontSize: 11, fontWeight: FontWeight.w700),
      ),
    );
  }

  Widget _paginationBar({
    required int page,
    required int pages,
    required int total,
    VoidCallback? onPrev,
    VoidCallback? onNext,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: const BoxDecoration(
        border: Border(top: BorderSide(color: Color(0xFFE2E8F0))),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            'Page $page of $pages (${_formatInt(total)} records)',
            style: const TextStyle(fontSize: 12.5, color: _muted),
          ),
          Row(
            children: [
              OutlinedButton(onPressed: onPrev, child: const Text('Previous')),
              const SizedBox(width: 8),
              OutlinedButton(onPressed: onNext, child: const Text('Next')),
            ],
          ),
        ],
      ),
    );
  }
}

class _CustomerProfitHistoryDialog extends StatefulWidget {
  const _CustomerProfitHistoryDialog({
    required this.api,
    required this.customerId,
    required this.customerName,
    required this.phone,
    required this.baseFilters,
  });

  final ProfitAnalyticsApi api;
  final String customerId;
  final String customerName;
  final String phone;
  final Map<String, String> baseFilters;

  @override
  State<_CustomerProfitHistoryDialog> createState() =>
      _CustomerProfitHistoryDialogState();
}

class _CustomerProfitHistoryDialogState
    extends State<_CustomerProfitHistoryDialog> {
  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _items = <Map<String, dynamic>>[];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final Map<String, dynamic> data = await widget.api.customerTransactions(
        widget.customerId,
        filters: <String, String>{...widget.baseFilters, 'limit': '50'},
      );
      if (!mounted) return;
      setState(() {
        _items = (data['items'] is List)
            ? (data['items'] as List)
                .whereType<Map>()
                .map((m) => Map<String, dynamic>.from(m))
                .toList()
            : <Map<String, dynamic>>[];
      });
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      insetPadding: const EdgeInsets.all(20),
      child: SizedBox(
        width: 820,
        height: 540,
        child: Column(
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
              color: const Color(0xFF0B3D24),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          widget.customerName,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        Text(
                          'ID: ${widget.customerId}  •  ${widget.phone}',
                          style: const TextStyle(
                            color: Color(0xFFBBF7D0),
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close, color: Colors.white),
                  ),
                ],
              ),
            ),
            Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : _error != null
                      ? Center(child: Text(_error!))
                      : _items.isEmpty
                          ? const Center(
                              child: Text('No transactions in this period.'),
                            )
                          : ListView.separated(
                              padding: const EdgeInsets.all(14),
                              itemCount: _items.length,
                              separatorBuilder: (_, __) => const Divider(height: 1),
                              itemBuilder: (_, int i) {
                                final Map<String, dynamic> t = _items[i];
                                final bool verified =
                                    t['profitStatus'] == 'VERIFIED';
                                return ListTile(
                                  dense: true,
                                  title: Text(
                                    '${t['serviceType']} • ${t['reference']}',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                      fontSize: 13,
                                    ),
                                  ),
                                  subtitle: Text(
                                    'Paid: ${_formatNgn((t['amountPaid'] as num?)?.toDouble() ?? 0)}  |  Cost: ${verified ? _formatNgn((t['providerCost'] as num?)?.toDouble() ?? 0) : 'Unverified Profit'}  |  ${t['status']}',
                                    style: const TextStyle(fontSize: 12),
                                  ),
                                  trailing: Text(
                                    verified
                                        ? _formatNgn(
                                            (t['netProfit'] as num?)?.toDouble() ??
                                                0)
                                        : (t['profitStatus'] == 'UNVERIFIED'
                                            ? 'Unverified'
                                            : 'Excluded'),
                                    style: TextStyle(
                                      fontWeight: FontWeight.w800,
                                      color: verified
                                          ? const Color(0xFF14532D)
                                          : const Color(0xFFB45309),
                                    ),
                                  ),
                                );
                              },
                            ),
            ),
          ],
        ),
      ),
    );
  }
}
