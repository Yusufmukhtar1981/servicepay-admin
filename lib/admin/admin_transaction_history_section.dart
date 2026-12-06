import 'dart:async';

import 'package:flutter/material.dart';

import 'admin_permissions.dart';
import 'admin_transaction_history_api.dart';
import 'admin_transaction_intelligence_csv_stub.dart'
    if (dart.library.html) 'admin_transaction_intelligence_csv_web.dart'
    as csv_download;

/// Full history has the same global financial audience as /admin/transactions:
/// Head Office AND transactions.view. Scoped staff are never elevated. This is
/// a presentation guard only; the server remains the authority.
bool canViewFullTransactionHistory(AdminAccess? access) =>
    access != null &&
    access.isHeadOffice &&
    access.has(AdminPermissions.transactionsView);

typedef TransactionHistoryCsvDownloader = void Function(
    String csv, String filename);

const Color _ink = Color(0xFF0F2A2E);
const Color _teal = Color(0xFF0F766E);
const Color _muted = Color(0xFF5B6B70);
const Color _line = Color(0xFFDDE6E4);
const Color _paper = Color(0xFFF7FAF9);
const Color _credit = Color(0xFF047857);
const Color _debit = Color(0xFFB42318);
const Color _amber = Color(0xFFB45309);
const Color _blue = Color(0xFF1D4ED8);

const String _unknown = 'Unknown';
const String _notRecorded = 'Not available in historical record';

String historyMoney(double? value, {String fallback = _notRecorded}) {
  if (value == null) return fallback;
  final bool negative = value < 0;
  final int places = (value * 100 - (value * 100).round()).abs() > 0.000001 ? 8 : 2;
  final List<String> parts = value.abs().toStringAsFixed(places).split('.');
  if (places > 2) parts[1] = parts[1].replaceFirst(RegExp(r'0+$'), '');
  final String whole = parts.first
      .replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => ',');
  return '${negative ? '-' : ''}NGN $whole.${parts.last}';
}

/// Exact timestamp: local time to the second plus the server value.
String historyTimestamp(String? raw) {
  if (raw == null) return _unknown;
  final DateTime? date = DateTime.tryParse(raw);
  if (date == null) return raw;
  final DateTime l = date.toLocal();
  String two(int v) => v.toString().padLeft(2, '0');
  return '${l.year}-${two(l.month)}-${two(l.day)} '
      '${two(l.hour)}:${two(l.minute)}:${two(l.second)}';
}

String historyLabel(String? raw) {
  if (raw == null) return _unknown;
  return raw
      .replaceAll('_', ' ')
      .toLowerCase()
      .split(' ')
      .map((String w) => w.isEmpty ? w : '${w[0].toUpperCase()}${w.substring(1)}')
      .join(' ');
}

Color historyStatusColor(String? status) {
  switch ((status ?? '').toUpperCase()) {
    case 'SUCCESS':
    case 'SUCCESSFUL':
    case 'COMPLETED':
      return _credit;
    case 'FAILED':
    case 'CANCELLED':
    case 'REJECTED':
      return _debit;
    case 'REVERSED':
    case 'REFUNDED':
      return _blue;
    default:
      return _amber;
  }
}

String _ymd(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// Shared, read-only transaction history. Used for the all-transactions view
/// (customerId null) and inside customer profiles (customerId set).
class AdminTransactionHistorySection extends StatefulWidget {
  const AdminTransactionHistorySection({
    super.key,
    this.customerId,
    this.customerName,
    this.api,
    this.downloader,
    this.dedicatedDetails = false,
  });

  final String? customerId;
  final String? customerName;
  final AdminTransactionHistoryApi? api;
  final bool dedicatedDetails;
  @visibleForTesting
  final TransactionHistoryCsvDownloader? downloader;

  @override
  State<AdminTransactionHistorySection> createState() =>
      _AdminTransactionHistorySectionState();
}

class _AdminTransactionHistorySectionState
    extends State<AdminTransactionHistorySection> {
  late final AdminTransactionHistoryApi _api =
      widget.api ?? AdminTransactionHistoryApi();
  final TextEditingController _search = TextEditingController();
  final TextEditingController _minAmount = TextEditingController();
  final TextEditingController _maxAmount = TextEditingController();
  Timer? _debounce;

  String _status = '';
  String _type = '';
  String _provider = '';
  String _source = '';
  String _direction = '';
  String _from = '';
  String _to = '';
  String _sortBy = 'createdAt';
  String _sortOrder = 'desc';
  int _page = 1;
  static const int _limit = 20;

  bool _loading = true;
  String? _error;
  bool _authBlocked = false;
  AdminTransactionHistoryResult? _data;
  AdminTransactionHistoryOptions _options =
      const AdminTransactionHistoryOptions();
  int _requestSerial = 0;

  bool _exporting = false;
  int _exportSerial = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    _minAmount.dispose();
    _maxAmount.dispose();
    if (widget.api == null) _api.close();
    super.dispose();
  }

  AdminTransactionHistoryQuery _query({int? page}) =>
      AdminTransactionHistoryQuery(
        customerId: widget.customerId ?? '',
        search: _search.text,
        status: _status,
        serviceType: _type,
        provider: _provider,
        source: _source,
        direction: _direction,
        from: _from,
        to: _to,
        minAmount: _minAmount.text,
        maxAmount: _maxAmount.text,
        sortBy: _sortBy,
        sortOrder: _sortOrder,
        page: page ?? _page,
        limit: _limit,
      );

  String? _validateAmounts() {
    final String min = _minAmount.text.trim();
    final String max = _maxAmount.text.trim();
    final double? a = min.isEmpty ? null : double.tryParse(min);
    final double? b = max.isEmpty ? null : double.tryParse(max);
    if (min.isNotEmpty && (a == null || a < 0)) {
      return 'Minimum amount must be a positive number.';
    }
    if (max.isNotEmpty && (b == null || b < 0)) {
      return 'Maximum amount must be a positive number.';
    }
    if (a != null && b != null && a > b) {
      return 'Minimum amount cannot exceed maximum amount.';
    }
    return null;
  }

  Future<void> _load({int? page}) async {
    final String? invalid = _validateAmounts();
    if (invalid != null) {
      setState(() => _error = invalid);
      return;
    }
    final int serial = ++_requestSerial;
    final int requested = page ?? _page;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final AdminTransactionHistoryResult result =
          await _api.list(_query(page: requested));
      if (!mounted || serial != _requestSerial) return;
      setState(() {
        _data = result;
        _page = result.page;
        _options = result.options;
        _authBlocked = false;
        _loading = false;
      });
    } on AdminTransactionHistoryException catch (e) {
      if (!mounted || serial != _requestSerial) return;
      setState(() {
        if (e.isAuthFailure) {
          // Never keep stale financial rows after the session lost access.
          _data = null;
          _options = const AdminTransactionHistoryOptions();
          _authBlocked = true;
        }
        _error = e.message;
        _loading = false;
      });
    } catch (_) {
      if (!mounted || serial != _requestSerial) return;
      setState(() {
        _error = 'Transaction history could not be loaded. Please retry.';
        _loading = false;
      });
    }
  }

  void _applyFilters() {
    _page = 1;
    _load(page: 1);
  }

  void _onSearch(String _) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 600), _applyFilters);
  }

  void _clear() {
    _debounce?.cancel();
    _search.clear();
    _minAmount.clear();
    _maxAmount.clear();
    setState(() {
      _status = '';
      _type = '';
      _provider = '';
      _source = '';
      _direction = '';
      _from = '';
      _to = '';
      _sortBy = 'createdAt';
      _sortOrder = 'desc';
    });
    _applyFilters();
  }

  Future<void> _pickDate(bool isFrom) async {
    final DateTime now = DateTime.now();
    final DateTime? initial = DateTime.tryParse(isFrom ? _from : _to);
    final DateTime? picked = await showDatePicker(
      context: context,
      initialDate: initial ?? now,
      firstDate: DateTime(2018),
      lastDate: DateTime(now.year + 1, 12, 31),
      helpText: isFrom ? 'From (inclusive)' : 'To (inclusive)',
    );
    if (picked == null || !mounted) return;
    setState(() => isFrom ? _from = _ymd(picked) : _to = _ymd(picked));
    if (_from.isNotEmpty && _to.isNotEmpty && _from.compareTo(_to) > 0) {
      setState(() => _error = 'From date cannot be after To date.');
      return;
    }
    _applyFilters();
  }

  Future<void> _export() async {
    if (_exporting) return;
    final String? invalid = _validateAmounts();
    if (invalid != null) {
      _notice(invalid, error: true);
      return;
    }
    final int serial = ++_exportSerial;
    setState(() => _exporting = true);
    try {
      final AdminTransactionHistoryCsv file =
          await _api.exportCsv(_query(page: 1));
      if (!mounted || serial != _exportSerial) return;
      (widget.downloader ?? csv_download.download)(file.text, file.filename);
      _notice(
          'CSV handed to your browser as ${file.filename}. Your browser controls where it is saved.');
    } on UnsupportedError {
      if (mounted && serial == _exportSerial) {
        _notice('CSV download is available in the ServicePay web console.',
            error: true);
      }
    } on AdminTransactionHistoryException catch (e) {
      if (!mounted || serial != _exportSerial) return;
      if (e.isAuthFailure) {
        setState(() {
          _data = null;
          _authBlocked = true;
          _error = e.message;
        });
      }
      _notice('Export failed: ${e.message}', error: true);
    } catch (_) {
      if (mounted && serial == _exportSerial) {
        _notice('Export failed. No file was saved. Please retry.', error: true);
      }
    } finally {
      if (mounted && serial == _exportSerial) {
        setState(() => _exporting = false);
      }
    }
  }

  void _cancelExport() {
    _exportSerial++;
    setState(() => _exporting = false);
    _notice('Export cancelled. No file was saved.');
  }

  void _notice(String message, {bool error = false}) {
    ScaffoldMessenger.maybeOf(context)
      ?..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text(message),
        behavior: SnackBarBehavior.floating,
        backgroundColor: error ? _debit : _ink,
      ));
  }

  Future<void> _open(AdminTransactionHistoryEntry entry) =>
      widget.dedicatedDetails
          ? Navigator.of(context).push<void>(MaterialPageRoute<void>(
              builder: (_) => Scaffold(
                appBar: AppBar(title: const Text('Transaction details')),
                body: AdminTransactionHistoryDetailDialog(api: _api, entry: entry),
              )))
          : showAdminTransactionHistoryDetail(context, api: _api, entry: entry);

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (BuildContext context, BoxConstraints c) {
      final bool wide = c.maxWidth >= 760;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          _header(wide),
          if (_data?.summary.isNotEmpty == true) ...[
            const SizedBox(height: 12),
            Wrap(spacing: 16, runSpacing: 8, children: [
              for (final field in const ['entries', 'successful', 'failed', 'pending', 'reversed', 'cancelled', 'other'])
                Chip(label: Text('${historyLabel(field)}: ${_data!.summary[field] ?? 0}')),
            ]),
            Text('Recorded entry value (non-additive): ${historyMoney((_data!.summary['recordedValue'] as num?)?.toDouble())}'),
            const Text('Customer record entries include both sides of transfers. This value is not company revenue or certified wallet movement.'),
          ],
          const SizedBox(height: 12),
          _filters(c.maxWidth),
          const SizedBox(height: 12),
          _body(wide),
        ],
      );
    });
  }

  Widget _header(bool wide) {
    final String title = widget.customerId == null
        ? 'All transaction records'
        : 'Transactions${widget.customerName == null ? '' : ' for ${widget.customerName}'}';
    final Widget actions = Wrap(spacing: 8, runSpacing: 8, children: <Widget>[
      if (_exporting)
        OutlinedButton.icon(
          key: const Key('history-export-cancel'),
          onPressed: _cancelExport,
          icon: const SizedBox(
              width: 14,
              height: 14,
              child: CircularProgressIndicator(strokeWidth: 2)),
          label: const Text('Cancel export'),
        )
      else
        FilledButton.icon(
          key: const Key('history-export'),
          style: FilledButton.styleFrom(backgroundColor: _teal),
          onPressed: _authBlocked ? null : _export,
          icon: const Icon(Icons.download_rounded, size: 18),
          label: const Text('Export CSV'),
        ),
      IconButton(
        tooltip: 'Refresh history',
        onPressed: _loading ? null : () => _load(),
        icon: const Icon(Icons.refresh_rounded, color: _teal),
      ),
    ]);
    final Widget text = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(title,
            style: const TextStyle(
                color: _ink, fontSize: 17, fontWeight: FontWeight.w800)),
        const SizedBox(height: 4),
        const Text(
          'Read-only audit view. Balances are shown only where recorded; nothing here moves money.',
          style: TextStyle(color: _muted, fontSize: 12, height: 1.35),
        ),
      ],
    );
    if (!wide) {
      return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[text, const SizedBox(height: 8), actions]);
    }
    return Row(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
      Expanded(child: text),
      actions,
    ]);
  }

  InputDecoration _decoration(String label, {Widget? prefix}) =>
      InputDecoration(
        labelText: label,
        isDense: true,
        prefixIcon: prefix,
        filled: true,
        fillColor: Colors.white,
        border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: const BorderSide(color: _line)),
        enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: const BorderSide(color: _line)),
      );

  Widget _dropdown(String label, String value, List<String> options,
      ValueChanged<String> onChanged, double width,
      {String allLabel = 'All'}) {
    final List<String> values = <String>{...options, if (value.isNotEmpty) value}
        .toList(growable: false);
    return SizedBox(
      width: width,
      child: DropdownButtonFormField<String>(
        key: Key('history-filter-$label'),
        value: value,
        isExpanded: true,
        decoration: _decoration(label),
        items: <DropdownMenuItem<String>>[
          DropdownMenuItem<String>(value: '', child: Text(allLabel)),
          ...values.map((String v) => DropdownMenuItem<String>(
              value: v,
              child: Text(historyLabel(v), overflow: TextOverflow.ellipsis))),
        ],
        onChanged: (String? v) {
          onChanged(v ?? '');
          _applyFilters();
        },
      ),
    );
  }

  Widget _filters(double maxWidth) {
    final int columns = maxWidth < 560 ? 1 : (maxWidth < 980 ? 2 : 4);
    final double w = (maxWidth - 28 - (columns - 1) * 10) / columns;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: _paper,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _line),
      ),
      child: Wrap(spacing: 10, runSpacing: 10, children: <Widget>[
        SizedBox(
          width: columns == 1 ? w : w * 2 + 10,
          child: TextField(
            key: const Key('history-search'),
            controller: _search,
            onChanged: _onSearch,
            onSubmitted: (_) => _applyFilters(),
            decoration: _decoration(
                widget.customerId == null
                    ? 'Search name, phone, customer ID or reference'
                    : 'Search reference or description',
                prefix: const Icon(Icons.search_rounded)),
          ),
        ),
        _dropdown('Status', _status, _options.statuses,
            (String v) => _status = v, w, allLabel: 'All statuses'),
        _dropdown('Type', _type, _options.types, (String v) => _type = v, w,
            allLabel: 'All types'),
        _dropdown('Provider', _provider, _options.providers,
            (String v) => _provider = v, w,
            allLabel: 'All providers'),
        _dropdown('Source', _source, _options.sources,
            (String v) => _source = v, w,
            allLabel: 'All sources'),
        _dropdown('Direction', _direction, const ['CREDIT', 'DEBIT', 'UNKNOWN'],
            (String v) => _direction = v, w, allLabel: 'All directions'),
        SizedBox(
          width: w,
          child: OutlinedButton.icon(
            key: const Key('history-from'),
            onPressed: () => _pickDate(true),
            icon: const Icon(Icons.event_rounded, size: 18),
            label: Text(_from.isEmpty ? 'From date' : 'From $_from',
                overflow: TextOverflow.ellipsis),
          ),
        ),
        SizedBox(
          width: w,
          child: OutlinedButton.icon(
            key: const Key('history-to'),
            onPressed: () => _pickDate(false),
            icon: const Icon(Icons.event_available_rounded, size: 18),
            label: Text(_to.isEmpty ? 'To date' : 'To $_to',
                overflow: TextOverflow.ellipsis),
          ),
        ),
        SizedBox(
          width: w,
          child: TextField(
            key: const Key('history-min'),
            controller: _minAmount,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            onSubmitted: (_) => _applyFilters(),
            decoration: _decoration('Min amount (NGN)'),
          ),
        ),
        SizedBox(
          width: w,
          child: TextField(
            key: const Key('history-max'),
            controller: _maxAmount,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            onSubmitted: (_) => _applyFilters(),
            decoration: _decoration('Max amount (NGN)'),
          ),
        ),
        SizedBox(
          width: w,
          child: DropdownButtonFormField<String>(
            key: const Key('history-sort'),
            value: '$_sortBy:$_sortOrder',
            isExpanded: true,
            decoration: _decoration('Sort'),
            items: const <DropdownMenuItem<String>>[
              DropdownMenuItem(
                  value: 'createdAt:desc', child: Text('Newest first')),
              DropdownMenuItem(
                  value: 'createdAt:asc', child: Text('Oldest first')),
              DropdownMenuItem(
                  value: 'amount:desc', child: Text('Largest amount')),
              DropdownMenuItem(
                  value: 'amount:asc', child: Text('Smallest amount')),
            ],
            onChanged: (String? v) {
              final List<String> parts = (v ?? 'createdAt:desc').split(':');
              _sortBy = parts.first;
              _sortOrder = parts.last;
              _applyFilters();
            },
          ),
        ),
        SizedBox(
          width: w,
          child: Row(children: <Widget>[
            Expanded(
              child: FilledButton(
                key: const Key('history-apply'),
                style: FilledButton.styleFrom(backgroundColor: _ink),
                onPressed: _applyFilters,
                child: const Text('Apply'),
              ),
            ),
            const SizedBox(width: 8),
            TextButton(onPressed: _clear, child: const Text('Clear')),
          ]),
        ),
      ]),
    );
  }

  Widget _body(bool wide) {
    if (_loading && _data == null) {
      return Column(
        children: List<Widget>.generate(
          4,
          (int i) => Container(
            height: 74,
            margin: const EdgeInsets.only(bottom: 8),
            decoration: BoxDecoration(
              color: const Color(0xFFEDF3F1),
              borderRadius: BorderRadius.circular(14),
            ),
          ),
        ),
      );
    }
    if (_error != null && (_data == null || _authBlocked)) {
      return _message(
        icon: _authBlocked ? Icons.lock_outline_rounded : Icons.error_outline,
        title: _authBlocked ? 'Access unavailable' : 'Could not load history',
        body: _error!,
        retry: true,
      );
    }
    final AdminTransactionHistoryResult? data = _data;
    if (data == null) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(_error!,
                style: const TextStyle(color: _debit, fontWeight: FontWeight.w700)),
          ),
        if (_loading) const LinearProgressIndicator(color: _teal, minHeight: 2),
        Text(
          '${data.total} record${data.total == 1 ? '' : 's'}',
          style: const TextStyle(color: _muted, fontSize: 12),
        ),
        const SizedBox(height: 8),
        if (data.items.isEmpty)
          _message(
            icon: Icons.receipt_long_outlined,
            title: 'No matching records',
            body: 'No transactions match these filters. Clear filters or widen the date range.',
          )
        else
          ...data.items.map((AdminTransactionHistoryEntry e) =>
              _HistoryRow(entry: e, wide: wide, onTap: () => _open(e))),
        const SizedBox(height: 10),
        Row(mainAxisAlignment: MainAxisAlignment.center, children: <Widget>[
          IconButton(
            key: const Key('history-prev'),
            tooltip: 'Previous page',
            onPressed: !_loading && data.page > 1
                ? () => _load(page: data.page - 1)
                : null,
            icon: const Icon(Icons.chevron_left_rounded),
          ),
          Text('Page ${data.page} of ${data.totalPages}',
              style: const TextStyle(color: _ink, fontWeight: FontWeight.w700)),
          IconButton(
            key: const Key('history-next'),
            tooltip: 'Next page',
            onPressed: !_loading && data.page < data.totalPages
                ? () => _load(page: data.page + 1)
                : null,
            icon: const Icon(Icons.chevron_right_rounded),
          ),
        ]),
      ],
    );
  }

  Widget _message(
      {required IconData icon,
      required String title,
      required String body,
      bool retry = false}) {
    return Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _line),
      ),
      child: Column(children: <Widget>[
        Icon(icon, color: _teal, size: 34),
        const SizedBox(height: 8),
        Text(title,
            style: const TextStyle(
                color: _ink, fontWeight: FontWeight.w800, fontSize: 15)),
        const SizedBox(height: 4),
        Text(body,
            textAlign: TextAlign.center,
            style: const TextStyle(color: _muted, height: 1.4)),
        if (retry) ...<Widget>[
          const SizedBox(height: 10),
          OutlinedButton(onPressed: () => _load(), child: const Text('Retry')),
        ],
      ]),
    );
  }
}

class _HistoryRow extends StatelessWidget {
  const _HistoryRow(
      {required this.entry, required this.wide, required this.onTap});
  final AdminTransactionHistoryEntry entry;
  final bool wide;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final Color dirColor = entry.direction == 'CREDIT'
        ? _credit
        : entry.direction == 'DEBIT'
            ? _debit
            : _muted;
    final String sign = entry.direction == 'CREDIT'
        ? '+ '
        : entry.direction == 'DEBIT'
            ? '- '
            : '';
    final Widget amount = Column(
      crossAxisAlignment:
          wide ? CrossAxisAlignment.end : CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          entry.amount == null ? 'Amount unknown' : '$sign${historyMoney(entry.amount)}',
          style: TextStyle(
              color: dirColor, fontWeight: FontWeight.w800, fontSize: 15),
        ),
        Text(
          entry.balanceAfter == null
              ? 'Balance after: $_notRecorded'
              : 'Balance after: ${historyMoney(entry.balanceAfter)}',
          style: const TextStyle(color: _muted, fontSize: 11),
        ),
      ],
    );
    final Widget main = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Wrap(spacing: 6, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: <Widget>[
          Text(historyLabel(entry.serviceType),
              style: const TextStyle(
                  color: _ink, fontWeight: FontWeight.w800, fontSize: 14)),
          _Pill(entry.status ?? 'UNKNOWN', historyStatusColor(entry.status)),
          _Pill(entry.direction, dirColor),
          if (entry.recordSource != null) _Pill(entry.recordSource!, _muted),
        ]),
        const SizedBox(height: 4),
        Text(
          '${entry.reference ?? 'No reference'}  |  ${historyTimestamp(entry.createdAt)}',
          style: const TextStyle(color: _muted, fontSize: 12),
        ),
        Text(
          [
            entry.customerName ?? 'Customer unknown',
            if (entry.source != null) 'Source: ${historyLabel(entry.source)}',
            if (entry.actor?.name != null) 'By ${entry.actor!.name}',
            if (entry.reason != null) entry.reason!,
          ].join('  |  '),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(color: _muted, fontSize: 12),
        ),
      ],
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          key: Key('history-row-${entry.id}'),
          borderRadius: BorderRadius.circular(14),
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: _line),
            ),
            child: wide
                ? Row(children: <Widget>[
                    Expanded(child: main),
                    const SizedBox(width: 12),
                    amount,
                    const Icon(Icons.chevron_right_rounded, color: _muted),
                  ])
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[main, const SizedBox(height: 6), amount],
                  ),
          ),
        ),
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill(this.text, this.color);
  final String text;
  final Color color;
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Text(text.toUpperCase(),
            style: TextStyle(
                color: color, fontSize: 10, fontWeight: FontWeight.w800)),
      );
}

Future<void> showAdminTransactionHistoryDetail(
  BuildContext context, {
  required AdminTransactionHistoryApi api,
  required AdminTransactionHistoryEntry entry,
}) {
  return showDialog<void>(
    context: context,
    builder: (_) => AdminTransactionHistoryDetailDialog(api: api, entry: entry),
  );
}

class AdminTransactionHistoryDetailDialog extends StatefulWidget {
  const AdminTransactionHistoryDetailDialog(
      {super.key, required this.api, required this.entry});
  final AdminTransactionHistoryApi api;
  final AdminTransactionHistoryEntry entry;

  @override
  State<AdminTransactionHistoryDetailDialog> createState() =>
      _AdminTransactionHistoryDetailDialogState();
}

class _AdminTransactionHistoryDetailDialogState
    extends State<AdminTransactionHistoryDetailDialog> {
  AdminTransactionHistoryDetail? _detail;
  String? _error;
  bool _loading = true;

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
      final AdminTransactionHistoryDetail d =
          await widget.api.detail(widget.entry.id);
      if (mounted) setState(() => _detail = d);
    } on AdminTransactionHistoryException catch (e) {
      if (mounted) {
        setState(() {
          if (e.isAuthFailure) _detail = null;
          _error = e.message;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Details could not be loaded. Please retry.');
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bool narrow = MediaQuery.sizeOf(context).width < 600;
    return Dialog(
      insetPadding: EdgeInsets.all(narrow ? 8 : 24),
      backgroundColor: _paper,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 720),
        child: Column(mainAxisSize: MainAxisSize.min, children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 14, 8, 6),
            child: Row(children: <Widget>[
              const Icon(Icons.receipt_long_rounded, color: _teal),
              const SizedBox(width: 10),
              const Expanded(
                child: Text('Transaction record',
                    style: TextStyle(
                        color: _ink,
                        fontSize: 17,
                        fontWeight: FontWeight.w800)),
              ),
              IconButton(
                tooltip: 'Close',
                onPressed: () => Navigator.of(context).pop(),
                icon: const Icon(Icons.close_rounded),
              ),
            ]),
          ),
          const Divider(height: 1, color: _line),
          Flexible(child: _content()),
        ]),
      ),
    );
  }

  Widget _content() {
    if (_loading) {
      return const Padding(
        padding: EdgeInsets.all(40),
        child: LinearProgressIndicator(color: _teal),
      );
    }
    final AdminTransactionHistoryDetail? d = _detail;
    if (d == null) {
      return Padding(
        padding: const EdgeInsets.all(24),
        child: Column(mainAxisSize: MainAxisSize.min, children: <Widget>[
          Text(_error ?? 'Details unavailable.',
              textAlign: TextAlign.center,
              style: const TextStyle(color: _debit, fontWeight: FontWeight.w700)),
          const SizedBox(height: 10),
          OutlinedButton(onPressed: _load, child: const Text('Retry')),
        ]),
      );
    }
    final AdminTransactionHistoryEntry e = d.entry;
    final String actor = e.actor == null
        ? 'System or customer (no staff actor recorded)'
        : '${e.actor!.name ?? 'Name not recorded'} (ID ${e.actor!.id ?? _unknown})';
    return SingleChildScrollView(
      padding: const EdgeInsets.all(18),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
        Text(
          e.amount == null ? 'Amount unknown' : historyMoney(e.amount),
          style: TextStyle(
            color: e.direction == 'CREDIT'
                ? _credit
                : e.direction == 'DEBIT'
                    ? _debit
                    : _ink,
            fontSize: 26,
            fontWeight: FontWeight.w900,
          ),
        ),
        const SizedBox(height: 6),
        Wrap(spacing: 6, runSpacing: 4, children: <Widget>[
          _Pill(e.status ?? 'UNKNOWN', historyStatusColor(e.status)),
          _Pill(e.direction, _muted),
          _Pill(historyLabel(e.serviceType), _teal),
        ]),
        const SizedBox(height: 14),
        _group('Record', <(String, String)>[
          ('Entry ID', e.id),
          ('Record source', e.recordSource ?? _unknown),
          ('Transaction ID', e.transactionId ?? _notRecorded),
          ('Ledger entry ID', e.ledgerEntryId ?? _notRecorded),
          ('Reference', e.reference ?? _notRecorded),
          ('Type / service', historyLabel(e.serviceType)),
          ('Status', e.status ?? _unknown),
          ('Raw status', e.statusRaw ?? _notRecorded),
          ('Direction', e.direction),
          ('Date and time', historyTimestamp(e.createdAt)),
          ('Server timestamp', e.createdAt ?? _unknown),
        ]),
        _group('Customer', <(String, String)>[
          ('Name', e.customerName ?? _unknown),
          ('Customer ID', e.customerId ?? _unknown),
          ('Phone', e.customerPhoneMasked ?? _notRecorded),
          ('Email', e.customerEmailMasked ?? _notRecorded),
        ]),
        _group('Amounts and recorded balances', <(String, String)>[
          ('Amount', historyMoney(e.amount)),
          ('Fee / charges', historyMoney(e.fee)),
          ('Total amount', historyMoney(e.totalAmount)),
          ('Balance before', historyMoney(e.balanceBefore, fallback: _notRecorded)),
          ('Balance after', historyMoney(e.balanceAfter, fallback: _notRecorded)),
        ]),
        _group('Processing', <(String, String)>[
          ('Source / channel', e.source == null ? _unknown : historyLabel(e.source)),
          ('Provider', e.provider ?? _notRecorded),
          ('Provider reference', e.providerReference ?? _notRecorded),
          ('Performed by', actor),
          ('Reason', e.reason ?? _notRecorded),
          ('Description', e.description ?? _notRecorded),
        ]),
        if (d.details.isNotEmpty)
          _group(
              'Service and transfer details',
              d.details
                  .map((AdminTransactionHistoryLabel l) =>
                      (l.label, l.value ?? _notRecorded))
                  .toList()),
        if (d.ledgerEvents.isNotEmpty) ...<Widget>[
          _title('Ledger events'),
          ...d.ledgerEvents.map((AdminTransactionHistoryLedgerEvent l) =>
              _card(<(String, String)>[
                ('Reference', l.reference ?? _notRecorded),
                ('Direction', l.direction ?? _unknown),
                ('Amount', historyMoney(l.amount)),
                ('Balance before', historyMoney(l.balanceBefore, fallback: _notRecorded)),
                ('Balance after', historyMoney(l.balanceAfter, fallback: _notRecorded)),
                ('Service', historyLabel(l.serviceType)),
                ('Time', historyTimestamp(l.createdAt)),
              ])),
        ],
        if (d.related.isNotEmpty) ...<Widget>[
          _title('Related records'),
          ...d.related.map((AdminTransactionHistoryRelated r) =>
              _card(<(String, String)>[
                ('Record', r.label ?? r.id ?? _unknown),
                ('Status', r.status ?? _unknown),
                ('Amount', historyMoney(r.amount)),
              ])),
        ],
        if (d.notes.isNotEmpty) ...<Widget>[
          _title('Notes'),
          ...d.notes.map((String n) => Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Text(n, style: const TextStyle(color: _ink, height: 1.4)),
              )),
        ],
      ]),
    );
  }

  Widget _title(String text) => Padding(
        padding: const EdgeInsets.only(top: 6, bottom: 6),
        child: Text(text.toUpperCase(),
            style: const TextStyle(
                color: _teal,
                fontSize: 11,
                letterSpacing: 1.1,
                fontWeight: FontWeight.w800)),
      );

  Widget _group(String title, List<(String, String)> rows) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[_title(title), _card(rows)],
      );

  Widget _card(List<(String, String)> rows) => Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: _line),
        ),
        child: Column(
          children: rows
              .map(((String, String) r) => Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: LayoutBuilder(builder: (_, BoxConstraints c) {
                      final Widget label = Text(r.$1,
                          style: const TextStyle(
                              color: _muted,
                              fontSize: 12,
                              fontWeight: FontWeight.w600));
                      final Widget value = SelectableText(r.$2,
                          style: const TextStyle(
                              color: _ink,
                              fontSize: 13,
                              fontWeight: FontWeight.w700));
                      if (c.maxWidth < 360) {
                        return Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[label, value]);
                      }
                      return Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            SizedBox(width: 150, child: label),
                            Expanded(child: value),
                          ]);
                    }),
                  ))
              .toList(),
        ),
      );
}

/// Full-screen page wrapper used from customer profiles.
class AdminTransactionHistoryPage extends StatelessWidget {
  const AdminTransactionHistoryPage(
      {super.key, this.customerId, this.customerName, this.api});
  final String? customerId;
  final String? customerName;
  final AdminTransactionHistoryApi? api;

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: const Color(0xFFF5F7FA),
        appBar: AppBar(
          backgroundColor: _teal,
          foregroundColor: Colors.white,
          title: Text(customerName == null
              ? 'Transaction history'
              : '$customerName transactions'),
        ),
        body: SingleChildScrollView(
          padding: const EdgeInsets.all(14),
          child: AdminTransactionHistorySection(
              customerId: customerId, customerName: customerName, api: api),
        ),
      );
}
