import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import 'marketing_api.dart';
import 'marketing_manager_shared.dart';
import 'marketing_poster_export.dart';
import 'marketing_poster_model.dart';
import 'marketing_poster_record_preview.dart';

/// Native preview of a poster draft. Text only: no generated imagery.
class MmPosterPreview extends StatelessWidget {
  const MmPosterPreview(
      {super.key,
      required this.headline,
      required this.body,
      required this.cta});
  final String headline;
  final String body;
  final String cta;
  @override
  Widget build(BuildContext context) => AspectRatio(
        aspectRatio: 4 / 5,
        child: Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: MmColors.forest,
            borderRadius: BorderRadius.circular(16),
          ),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('SERVICEPAY',
                style: TextStyle(
                    color: MmColors.green,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 2.4,
                    fontSize: 11)),
            const Spacer(),
            Text(headline.isEmpty ? 'Your headline' : headline,
                maxLines: 4,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                    color: Colors.white,
                    fontSize: 24,
                    height: 1.1,
                    fontWeight: FontWeight.w800)),
            const SizedBox(height: 10),
            Text(body.isEmpty ? 'Supporting message' : body,
                maxLines: 5,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                    color: Color(0xffbfe3d5), fontSize: 13, height: 1.4)),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              decoration: BoxDecoration(
                  color: MmColors.green,
                  borderRadius: BorderRadius.circular(30)),
              child: Text(cta.isEmpty ? 'Call to action' : cta,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      color: MmColors.forest, fontWeight: FontWeight.w800)),
            ),
            const SizedBox(height: 10),
            const Text('Draft layout preview. Not a rendered design file.',
                style: TextStyle(color: Color(0xff8fb8a9), fontSize: 10)),
          ]),
        ),
      );
}

List<String> mmNextStatuses(
    String kind, Map<String, dynamic> record, String actorId) {
  if (kind == 'lead') return const [];
  final status = mmText(record['status']).toUpperCase();
  final data = mmMap(record['data']);
  final contributors = data['contributors'] is List
      ? (data['contributors'] as List).map((e) => '$e').toSet()
      : <String>{};
  final independent = actorId.isNotEmpty &&
      mmCreator(record) != actorId &&
      !contributors.contains(actorId);
  return switch (status) {
    'DRAFT' || 'REJECTED' => ['SUBMITTED'],
    'SUBMITTED' => independent ? ['APPROVED', 'REJECTED'] : const [],
    'APPROVED'
        when kind == 'content' &&
            mmText(data['publishedUrl']).isNotEmpty &&
            mmText(data['publishedAt']).isNotEmpty =>
      ['PUBLISHED'],
    _ => const [],
  };
}

class MarketingRecordsModule extends StatefulWidget {
  const MarketingRecordsModule({
    super.key,
    required this.api,
    required this.kind,
    required this.title,
    required this.subtitle,
    required this.actorId,
    required this.onAuthFailure,
    this.onChanged,
    this.category = '',
    this.status = '',
    this.allowCreate = true,
    this.calendar = false,
    this.createLabel = 'New draft',
    this.canOwnerOverride = false,
  });
  final MarketingApi api;
  final String kind;
  final String category;
  final String status;
  final String title;
  final String subtitle;
  final String actorId;
  final VoidCallback onAuthFailure;
  final VoidCallback? onChanged;
  final bool allowCreate;
  final bool calendar;
  final String createLabel;
  final bool canOwnerOverride;

  @override
  State<MarketingRecordsModule> createState() => _MarketingRecordsModuleState();
}

class _MarketingRecordsModuleState extends State<MarketingRecordsModule> {
  static const _limit = 20;
  int _page = 1;
  int _total = 0;
  int _token = 0;
  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _items = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _authFailed() {
    _token++;
    _items = [];
    widget.onAuthFailure();
  }

  Future<void> _load() async {
    final token = ++_token;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await widget.api.managerRecords(widget.kind,
          category: widget.category,
          status: widget.status,
          page: _page,
          limit: _limit);
      if (!mounted || token != _token) return;
      setState(() {
        _items = mmMaps(data['items']);
        _total = mmInt(data['total']);
        _loading = false;
      });
    } catch (e) {
      if (!mounted || token != _token) return;
      if (mmIsAuthFailure(e)) return _authFailed();
      setState(() {
        _error = mmSafeError(e);
        _loading = false;
      });
    }
  }

  int get _pages => _total <= 0 ? 1 : ((_total + _limit - 1) ~/ _limit);

  String get _effectiveCategory =>
      widget.kind == 'content' && widget.category.isEmpty
          ? 'content'
          : widget.category;

  Future<void> _openEditor([Map<String, dynamic>? record]) async {
    var auth = false;
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => MarketingRecordEditor(
        kind: widget.kind,
        category: record == null
            ? _effectiveCategory
            : mmText(mmMap(record['data'])['category'], 'content'),
        record: record,
        onSubmit: (payload, key) async {
          try {
            if (record == null) {
              await widget.api.managerCreateRecord(widget.kind, payload,
                  idempotencyKey: key);
            } else {
              await widget.api
                  .managerUpdateRecord(widget.kind, mmId(record), payload);
            }
          } catch (e) {
            if (mmIsAuthFailure(e)) auth = true;
            rethrow;
          }
        },
      ),
    );
    if (!mounted) return;
    if (auth) return _authFailed();
    if (saved == true) {
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(
          content: Text(record != null
              ? 'Changes saved.'
              : widget.kind == 'lead'
                  ? 'Lead saved.'
                  : widget.kind == 'referral'
                      ? 'Referral plan saved.'
                      : 'Draft saved.')));
      _load();
      widget.onChanged?.call();
    }
  }

  Future<void> _action(Map<String, dynamic> record, String next) async {
    var auth = false;
    final done = await showDialog<bool>(
      context: context,
      builder: (_) => _ActionDialog(
        title: '${mmPretty(next)}: ${mmText(record['title'], 'Untitled')}',
        revision: mmInt(record['revision']),
        next: next,
        onSubmit: (reason) async {
          try {
            await widget.api.managerAction(widget.kind, mmId(record), {
              'revision': mmInt(record['revision']),
              'status': next,
              'reason': reason,
            });
          } catch (e) {
            if (mmIsAuthFailure(e)) auth = true;
            rethrow;
          }
        },
      ),
    );
    if (!mounted) return;
    if (auth) return _authFailed();
    if (done == true) {
      _load();
      widget.onChanged?.call();
    }
  }

  Future<void> _ownerOverride(Map<String, dynamic> record) async {
    var auth = false;
    final done = await showDialog<bool>(
      context: context,
      builder: (_) => _ActionDialog(
        title: 'Owner Override Approval',
        revision: mmInt(record['revision']),
        next: 'OWNER_OVERRIDE',
        onSubmit: (reason) async {
          try {
            await widget.api.managerOwnerOverride(mmId(record), {
              'revision': mmInt(record['revision']),
              'reason': reason,
              'confirmed': true,
              'noIndependentReviewer': true,
            });
          } catch (e) {
            if (mmIsAuthFailure(e)) auth = true;
            rethrow;
          }
        },
      ),
    );
    if (!mounted) return;
    if (auth) return _authFailed();
    if (done == true) {
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(const SnackBar(
          content:
              Text('Owner Override Approved. Content remains unpublished.')));
      _load();
      widget.onChanged?.call();
    }
  }

  void _openDetail(Map<String, dynamic> record) {
    final data = mmMap(record['data']);
    final status = mmText(record['status']).toUpperCase();
    final next = mmNextStatuses(widget.kind, record, widget.actorId);
    final override = widget.canOwnerOverride &&
        widget.kind == 'content' &&
        status == 'SUBMITTED' &&
        widget.actorId.isNotEmpty &&
        mmCreator(record) == widget.actorId &&
        data['archivedAt'] == null &&
        data['ownerOverride'] == null;
    final overrideDetails = mmMap(data['ownerOverride']);
    final editable = widget.kind == 'lead' ||
        {'DRAFT', 'REJECTED', 'APPROVED'}.contains(status);
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: MmColors.card,
        title: Text(mmText(record['title'], 'Untitled'),
            style: const TextStyle(color: MmColors.ink)),
        content: SizedBox(
          width: double.maxFinite,
          child: SingleChildScrollView(
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Wrap(spacing: 8, runSpacing: 6, children: [
                    MmStatus(status),
                    Text('Revision ${mmInt(record['revision'])}',
                        style: const TextStyle(
                            color: MmColors.muted, fontSize: 12)),
                  ]),
                  const SizedBox(height: 12),
                  if (data['category'] == 'poster' &&
                      PosterDesign.isDesigned(record)) ...[
                    MarketingPosterRecordPreview(
                        api: widget.api,
                        record: record,
                        onAuthFailure: () {
                          Navigator.pop(ctx);
                          _authFailed();
                        }),
                    const SizedBox(height: 12),
                  ] else if (data['category'] == 'poster') ...[
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 300),
                      child: MmPosterPreview(
                          headline: mmText(data['headline']),
                          body: mmText(record['description']),
                          cta: mmText(data['cta'])),
                    ),
                    const SizedBox(height: 12),
                  ],
                  if (mmText(record['description']).isNotEmpty)
                    SelectableText(mmText(record['description']),
                        style: const TextStyle(height: 1.5)),
                  const SizedBox(height: 10),
                  for (final entry in {
                    'Category': data['category'],
                    'Language': data['language'],
                    'Headline': data['headline'],
                    'Call to action': data['cta'],
                    'Channel': data['channel'],
                    'Objective': data['objective'],
                    'Scheduled': data['scheduledAt'] == null
                        ? null
                        : mmDate(data['scheduledAt']),
                    'Contact': data['contact'],
                    'Consent': data['consent'] == null
                        ? null
                        : (data['consent'] == true ? 'Given' : 'Not given'),
                    'Consent note': data['consentNote'],
                    'Published URL': data['publishedUrl'],
                    'Published at': data['publishedAt'] == null
                        ? null
                        : mmDate(data['publishedAt']),
                    'Campaign': record['campaignId'],
                    'Updated': mmDate(record['updatedAt']),
                  }.entries)
                    if (mmText(entry.value).isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: Text.rich(TextSpan(children: [
                          TextSpan(
                              text: '${entry.key}: ',
                              style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  color: MmColors.ink)),
                          TextSpan(text: mmText(entry.value)),
                        ])),
                      ),
                  if (widget.kind == 'content' &&
                      status == 'APPROVED' &&
                      next.isEmpty)
                    const MmNotice(
                        'Publishing is recorded only after a person publishes externally. Edit this record to add the published URL and time, then log it as published.'),
                  if (overrideDetails.isNotEmpty) ...[
                    const Text('Owner Override Approved',
                        style: TextStyle(fontWeight: FontWeight.w700)),
                    Text('Owner: ${mmText(overrideDetails['actorId'])}'),
                    Text('Approved: ${mmDate(overrideDetails['timestamp'])}'),
                    Text(
                        'Submitted revision: ${mmInt(overrideDetails['submittedRevision'])}'),
                    Text('Reason: ${mmText(overrideDetails['reason'])}'),
                  ],
                  if (status == 'SUBMITTED' && next.isEmpty)
                    const MmNotice(
                        'Review requires an administrator who did not create or contribute to this record.'),
                ]),
          ),
        ),
        actions: [
          // The legacy SVG layout cannot represent designer templates, so it
          // is offered only for posters saved before the designer existed.
          if (data['category'] == 'poster' && !PosterDesign.isDesigned(record))
            OutlinedButton.icon(
              icon: const Icon(Icons.download_outlined),
              label: const Text('Export SVG layout'),
              onPressed: () async {
                try {
                  await FilePicker.platform.saveFile(
                    dialogTitle: 'Save ServicePay poster layout',
                    fileName: 'servicepay-poster.svg',
                    type: FileType.custom,
                    allowedExtensions: ['svg'],
                    bytes: marketingPosterSvg(
                      headline: mmText(data['headline']),
                      body: mmText(record['description']),
                      cta: mmText(data['cta']),
                      approved: {'APPROVED', 'PUBLISHED'}.contains(status),
                    ),
                  );
                } catch (_) {
                  if (!mounted || !ctx.mounted) return;
                  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                      content: Text(
                          'Poster export could not be saved. Please try again.')));
                }
              },
            ),
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('Close')),
          if (override)
            OutlinedButton(
                onPressed: () {
                  Navigator.pop(ctx);
                  _ownerOverride(record);
                },
                child: const Text('Owner Override Approval')),
          if (editable)
            OutlinedButton(
                onPressed: () {
                  Navigator.pop(ctx);
                  _openEditor(record);
                },
                child: const Text('Edit')),
          for (final s in next)
            FilledButton(
                style: mmPrimary(),
                onPressed: () {
                  Navigator.pop(ctx);
                  _action(record, s);
                },
                child: Text(switch (s) {
                  'SUBMITTED' => 'Submit for review',
                  'PUBLISHED' => 'Log as published',
                  _ => mmPretty(s),
                })),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final items = [..._items];
    if (widget.calendar) {
      items.sort((a, b) => mmText(mmMap(a['data'])['scheduledAt'], '9999')
          .compareTo(mmText(mmMap(b['data'])['scheduledAt'], '9999')));
    }
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 18, 16, 32),
      children: [
        MmHeading(widget.title, widget.subtitle,
            trailing: Wrap(spacing: 8, children: [
              IconButton(
                  tooltip: 'Refresh',
                  onPressed: _loading ? null : _load,
                  icon: const Icon(Icons.refresh)),
              if (widget.allowCreate)
                FilledButton.icon(
                    style: mmPrimary(),
                    onPressed: () => _openEditor(),
                    icon: const Icon(Icons.add, size: 18),
                    label: Text(widget.createLabel)),
            ])),
        const SizedBox(height: 16),
        if (widget.calendar)
          const Padding(
            padding: EdgeInsets.only(bottom: 12),
            child: MmNotice(
                'Showing one page of content records ordered by scheduled time within this page. Other pages may contain more scheduled items.'),
          ),
        if (_loading)
          const MmSkeleton()
        else if (_error != null)
          MmNotice(_error!,
              error: true,
              action: OutlinedButton(
                  onPressed: _load, child: const Text('Try again')))
        else if (items.isEmpty)
          MmPanel(
              child: Column(children: [
            const Icon(Icons.inbox_outlined, color: MmColors.muted, size: 32),
            const SizedBox(height: 8),
            Text(
                widget.status == 'SUBMITTED'
                    ? 'Nothing is waiting for review.'
                    : 'No records yet.',
                style: const TextStyle(
                    fontWeight: FontWeight.w700, color: MmColors.ink)),
          ]))
        else
          for (final r in items) _row(r),
        if (!_loading && _error == null && _total > 0) _pager(),
      ],
    );
  }

  Widget _row(Map<String, dynamic> r) {
    final data = mmMap(r['data']);
    final meta = <String>[
      if (widget.calendar) 'Scheduled ${mmDate(data['scheduledAt'])}',
      if (mmText(data['category']).isNotEmpty)
        mmPretty(mmText(data['category'])),
      if (mmText(data['language']).isNotEmpty) mmText(data['language']),
      if (mmText(data['channel']).isNotEmpty) mmText(data['channel']),
      if (mmText(data['contact']).isNotEmpty) mmText(data['contact']),
      'Rev ${mmInt(r['revision'])}',
    ];
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: MmColors.card,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: () => _openDetail(r),
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: MmColors.line),
            ),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(mmText(r['title'], 'Untitled'),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              color: MmColors.ink,
                              fontSize: 15)),
                      if (mmMap(data['ownerOverride']).isNotEmpty)
                        const Text('Owner Override Approved',
                            style: TextStyle(
                                fontWeight: FontWeight.w700,
                                color: MmColors.forest)),
                      if (mmText(data['headline']).isNotEmpty)
                        Text(mmText(data['headline']),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: MmColors.forest)),
                      const SizedBox(height: 4),
                      Text(meta.join(' · '),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              color: MmColors.muted, fontSize: 12)),
                    ]),
              ),
              const SizedBox(width: 8),
              MmStatus(mmText(r['status'])),
            ]),
          ),
        ),
      ),
    );
  }

  Widget _pager() => Padding(
        padding: const EdgeInsets.only(top: 6),
        child: Wrap(
          alignment: WrapAlignment.center,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8,
          children: [
            IconButton(
                tooltip: 'Previous page',
                onPressed: _page > 1
                    ? () {
                        _page--;
                        _load();
                      }
                    : null,
                icon: const Icon(Icons.chevron_left)),
            Text('Page $_page of $_pages · $_total records',
                style: const TextStyle(color: MmColors.muted, fontSize: 12)),
            IconButton(
                tooltip: 'Next page',
                onPressed: _page < _pages
                    ? () {
                        _page++;
                        _load();
                      }
                    : null,
                icon: const Icon(Icons.chevron_right)),
          ],
        ),
      );
}

class _ActionDialog extends StatefulWidget {
  const _ActionDialog(
      {required this.title,
      required this.revision,
      required this.next,
      required this.onSubmit});
  final String title;
  final int revision;
  final String next;
  final Future<void> Function(String reason) onSubmit;
  @override
  State<_ActionDialog> createState() => _ActionDialogState();
}

class _ActionDialogState extends State<_ActionDialog> {
  final _reason = TextEditingController();
  bool _busy = false;
  String? _error;
  bool _confirmed = false;
  bool get _ownerOverride => widget.next == 'OWNER_OVERRIDE';

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  Future<void> _go() async {
    if (_ownerOverride && !_confirmed) {
      setState(() => _error = 'Confirm the owner override before approval.');
      return;
    }
    if (_reason.text.trim().length < 3) {
      setState(() => _error = 'Add a short reason for the audit record.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.onSubmit(_reason.text.trim());
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      if (mmIsAuthFailure(e)) return Navigator.pop(context, false);
      setState(() {
        _busy = false;
        _error = mmSafeError(e);
      });
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text(widget.title),
        content: SingleChildScrollView(
            child: SizedBox(
          width: double.maxFinite,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text('Acting on revision ${widget.revision}.',
                style: const TextStyle(color: MmColors.muted)),
            const SizedBox(height: 10),
            if (_ownerOverride) ...[
              const Text(
                  'Approve your own submitted content only when no independent administrator is available. This does not publish content or authorize spending.'),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text(
                    'I confirm no independent administrator is available and approve this revision as owner.'),
                value: _confirmed,
                onChanged: _busy
                    ? null
                    : (value) => setState(() => _confirmed = value == true),
              ),
            ],
            TextField(
              controller: _reason,
              maxLines: 3,
              decoration: const InputDecoration(
                  labelText: 'Reason', border: OutlineInputBorder()),
            ),
            if (_error != null) ...[
              const SizedBox(height: 10),
              MmNotice(_error!, error: true),
            ],
          ]),
        )),
        actions: [
          TextButton(
              onPressed: _busy ? null : () => Navigator.pop(context, false),
              child: const Text('Cancel')),
          FilledButton(
              style: mmPrimary(),
              onPressed: _busy ? null : _go,
              child: Text(_busy ? 'Saving...' : 'Confirm')),
        ],
      );
}

class MarketingRecordEditor extends StatefulWidget {
  const MarketingRecordEditor({
    super.key,
    required this.kind,
    required this.category,
    required this.onSubmit,
    this.record,
  });
  final String kind;
  final String category;
  final Map<String, dynamic>? record;
  final Future<void> Function(Map<String, dynamic> payload, String key)
      onSubmit;
  @override
  State<MarketingRecordEditor> createState() => _MarketingRecordEditorState();
}

class _MarketingRecordEditorState extends State<MarketingRecordEditor> {
  late final Map<String, dynamic> _data = mmMap(widget.record?['data']);
  late final _title =
      TextEditingController(text: mmText(widget.record?['title']));
  late final _description =
      TextEditingController(text: mmText(widget.record?['description']));
  late final _campaign =
      TextEditingController(text: mmText(widget.record?['campaignId']));
  late final _headline = TextEditingController(text: mmText(_data['headline']));
  late final _cta = TextEditingController(text: mmText(_data['cta']));
  late final _channel = TextEditingController(text: mmText(_data['channel']));
  late final _contact = TextEditingController(text: mmText(_data['contact']));
  late final _consentNote =
      TextEditingController(text: mmText(_data['consentNote']));
  late final _objective =
      TextEditingController(text: mmText(_data['objective']));
  late final _publishedUrl =
      TextEditingController(text: mmText(_data['publishedUrl']));
  late String _language = mmText(_data['language'], 'English');
  late bool _consent = _data['consent'] == true;
  late String? _scheduledAt = mmText(_data['scheduledAt']).isEmpty
      ? null
      : mmText(_data['scheduledAt']);
  late String? _publishedAt = mmText(_data['publishedAt']).isEmpty
      ? null
      : mmText(_data['publishedAt']);
  // Retained for the life of this dialog so a retry after an ambiguous
  // failure cannot create a duplicate record.
  final String _key = mmIdempotencyKey('rec');
  bool _busy = false;
  String? _error;

  bool get _isContent => widget.kind == 'content';
  bool get _isPoster => _isContent && widget.category == 'poster';
  bool get _showPublished =>
      _isContent &&
      mmText(widget.record?['status']).toUpperCase() == 'APPROVED';

  @override
  void initState() {
    super.initState();
    if (_isPoster) {
      for (final c in [_headline, _description, _cta]) {
        c.addListener(_refresh);
      }
    }
  }

  void _refresh() => setState(() {});

  @override
  void dispose() {
    for (final c in [
      _title,
      _description,
      _campaign,
      _headline,
      _cta,
      _channel,
      _contact,
      _consentNote,
      _objective,
      _publishedUrl
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<String?> _pickDateTime(String? current) async {
    final now = DateTime.now();
    final initial = DateTime.tryParse(current ?? '')?.toLocal() ?? now;
    final date = await showDatePicker(
        context: context,
        initialDate: initial,
        firstDate: DateTime(now.year - 2),
        lastDate: DateTime(now.year + 3));
    if (date == null || !mounted) return null;
    final time = await showTimePicker(
        context: context, initialTime: TimeOfDay.fromDateTime(initial));
    if (time == null) return null;
    return DateTime(date.year, date.month, date.day, time.hour, time.minute)
        .toUtc()
        .toIso8601String();
  }

  Map<String, dynamic> _payload() {
    // Approved copy remains immutable; only actual publication evidence may be
    // added without changing the approved material.
    if (_showPublished) {
      return {
        'revision': mmInt(widget.record!['revision']),
        'data': {
          if (_publishedUrl.text.trim().isNotEmpty)
            'publishedUrl': _publishedUrl.text.trim(),
          if (_publishedAt != null) 'publishedAt': _publishedAt,
        },
      };
    }
    final data = <String, dynamic>{
      if (_isContent) ...{
        'category': widget.category,
        'language': _language,
        'headline': _headline.text.trim(),
        'cta': _cta.text.trim(),
        'channel': _channel.text.trim().toUpperCase(),
        if (_scheduledAt != null) 'scheduledAt': _scheduledAt,
        if (_showPublished && _publishedUrl.text.trim().isNotEmpty)
          'publishedUrl': _publishedUrl.text.trim(),
        if (_showPublished && _publishedAt != null) 'publishedAt': _publishedAt,
      },
      if (widget.kind == 'lead') ...{
        'contact': _contact.text.trim(),
        'consent': _consent,
        'consentNote': _consentNote.text.trim(),
      },
      if (widget.kind == 'referral') ...{
        'channel': _channel.text.trim().toUpperCase(),
        'objective': _objective.text.trim(),
      },
    };
    return {
      if (widget.record != null) 'revision': mmInt(widget.record!['revision']),
      'title': _title.text.trim(),
      'description': _description.text.trim(),
      if (_isContent || widget.kind == 'referral')
        'campaignId':
            _campaign.text.trim().isEmpty ? null : _campaign.text.trim(),
      'data': data,
    };
  }

  Future<void> _save() async {
    String? problem;
    if (_title.text.trim().isEmpty) problem = 'Add a title.';
    if (_description.text.trim().length > 5000) {
      problem = 'Keep the text under 5000 characters.';
    }
    if (widget.kind == 'lead' && _contact.text.trim().isEmpty) {
      problem = 'Add the WhatsApp contact.';
    }
    if (widget.kind == 'lead' && _consent && _consentNote.text.trim().isEmpty) {
      problem = 'Record how consent was given.';
    }
    if (problem != null) return setState(() => _error = problem);
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.onSubmit(_payload(), _key);
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      if (mmIsAuthFailure(e)) return Navigator.pop(context, false);
      setState(() {
        _busy = false;
        _error = mmSafeError(e);
      });
    }
  }

  Widget _field(TextEditingController c, String label,
          {int lines = 1, String? hint}) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: TextField(
          controller: c,
          enabled: !_busy,
          readOnly: _showPublished && c != _publishedUrl,
          maxLines: lines,
          decoration: InputDecoration(
              labelText: label,
              hintText: hint,
              border: const OutlineInputBorder()),
        ),
      );

  Widget _dateButton(String label, String? value, ValueChanged<String> set) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: OutlinedButton.icon(
          onPressed: _busy || (_showPublished && label == 'Scheduled')
              ? null
              : () async {
                  final v = await _pickDateTime(value);
                  if (v != null && mounted) setState(() => set(v));
                },
          icon: const Icon(Icons.event_outlined, size: 18),
          label: Text('$label: ${value == null ? 'Not set' : mmDate(value)}',
              overflow: TextOverflow.ellipsis),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final isNew = widget.record == null;
    final noun = switch (widget.kind) {
      'lead' => 'lead',
      'referral' => 'referral plan',
      _ => switch (widget.category) {
          'poster' => 'poster',
          'video' => 'video brief',
          'social' => 'social post',
          _ => 'content draft',
        },
    };
    return AlertDialog(
      backgroundColor: MmColors.card,
      title: Text(isNew ? 'New $noun' : 'Edit $noun'),
      content: SizedBox(
        width: double.maxFinite,
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            _field(_title, widget.kind == 'lead' ? 'Lead name' : 'Title'),
            if (_isContent) ...[
              _field(_headline, 'Headline'),
              _field(
                  _description,
                  switch (widget.category) {
                    'video' => 'Script and production brief',
                    'poster' => 'Poster body text',
                    _ => 'Body copy',
                  },
                  lines: widget.category == 'video' ? 8 : 4),
              _field(_cta, 'Call to action'),
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: DropdownButtonFormField<String>(
                  value: _language,
                  isExpanded: true,
                  decoration: const InputDecoration(
                      labelText: 'Language', border: OutlineInputBorder()),
                  items: const [
                    DropdownMenuItem(value: 'English', child: Text('English')),
                    DropdownMenuItem(value: 'Hausa', child: Text('Hausa')),
                  ],
                  onChanged: _busy || _showPublished
                      ? null
                      : (v) => setState(() => _language = v ?? _language),
                ),
              ),
              _field(_channel, 'Planned channel',
                  hint: 'For example Instagram, Facebook, X'),
              _dateButton('Scheduled', _scheduledAt, (v) => _scheduledAt = v),
              if (_showPublished) ...[
                const MmNotice(
                    'Fill these only after a person has published this content outside ServicePay. This logs evidence; it does not publish.'),
                const SizedBox(height: 12),
                _field(_publishedUrl, 'Published URL'),
                _dateButton(
                    'Published at', _publishedAt, (v) => _publishedAt = v),
              ],
              if (_isPoster) ...[
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 280),
                  child: MmPosterPreview(
                      headline: _headline.text,
                      body: _description.text,
                      cta: _cta.text),
                ),
                const SizedBox(height: 12),
              ],
            ],
            if (widget.kind == 'lead') ...[
              _field(_contact, 'WhatsApp number', hint: '+234...'),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: _consent,
                activeColor: MmColors.forest,
                title: const Text('Explicit consent recorded'),
                subtitle: const Text(
                    'Turning this off records a revocation. No messages are sent from here.'),
                onChanged: _busy ? null : (v) => setState(() => _consent = v),
              ),
              _field(_consentNote, 'Consent evidence', lines: 2),
              _field(_description, 'Notes', lines: 2),
            ],
            if (widget.kind == 'referral') ...[
              _field(_objective, 'Objective', lines: 2),
              _field(_channel, 'Channel'),
              _field(_description, 'Plan details', lines: 4),
              const MmNotice(
                  'Planning only. Referral plans cannot create rewards, payouts or wallet credits.'),
              const SizedBox(height: 12),
            ],
            if (widget.kind != 'lead')
              _field(_campaign, 'Campaign ID (optional)'),
            if (_error != null) MmNotice(_error!, error: true),
          ]),
        ),
      ),
      actions: [
        TextButton(
            onPressed: _busy ? null : () => Navigator.pop(context, false),
            child: const Text('Cancel')),
        FilledButton(
            style: mmPrimary(),
            onPressed: _busy ? null : _save,
            child: Text(_busy ? 'Saving...' : 'Save')),
      ],
    );
  }
}
