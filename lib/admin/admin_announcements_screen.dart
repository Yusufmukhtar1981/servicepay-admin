import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';

import 'admin_announcements_api.dart';
import 'admin_permissions.dart';
import 'admin_promo_participants_screen.dart';

List<String> announcementDeliveryIssues(Map<String, dynamic> item,
    {DateTime? now}) {
  final instant = now ?? DateTime.now();
  DateTime? date(dynamic value) => DateTime.tryParse('${value ?? ''}');
  final start = date(item['startAt']);
  final end = date(item['endAt']);
  return [
    if (item['isActive'] != true) 'Inactive',
    if (start != null && instant.isBefore(start)) 'Scheduled for the future',
    if (end != null && !instant.isBefore(end)) 'Expired',
    if (item['campaignTrackingEnabled'] == true &&
        item['campaignStatus'] != 'ACTIVE')
      'Campaign ${item['campaignStatus'] ?? 'DRAFT'}',
    if (item['style'] == 'POPUP') 'Popup only — not a dashboard banner',
  ];
}

class AdminAnnouncementsScreen extends StatefulWidget {
  const AdminAnnouncementsScreen({super.key, this.api, this.initialAccess});

  final AdminAnnouncementsApi? api;
  final AdminAccess? initialAccess;

  @override
  State<AdminAnnouncementsScreen> createState() =>
      _AdminAnnouncementsScreenState();
}

class _AdminAnnouncementsScreenState extends State<AdminAnnouncementsScreen> {
  late final AdminAnnouncementsApi _api;
  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _items = [];
  Map<String, dynamic> _summary = {};
  AdminAccess? _access;

  @override
  void initState() {
    super.initState();
    _api = widget.api ?? AdminAnnouncementsApi();
    _load();
  }

  @override
  void dispose() {
    _api.close();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final access =
          widget.initialAccess ?? await AdminSessionStore.loadAccess();
      final responses = access.has(AdminPermissions.announcementsSummary)
          ? await Future.wait([_api.list(), _api.summary()])
          : [await _api.list(), <String, dynamic>{}];
      final listData = responses[0]['data'];
      final raw = listData is Map ? listData['announcements'] : null;
      final summaryData = responses[1]['data'];
      setState(() {
        _items = raw is List
            ? raw.whereType<Map>().map(Map<String, dynamic>.from).toList()
            : [];
        _summary = summaryData is Map && summaryData['summary'] is Map
            ? Map<String, dynamic>.from(summaryData['summary'])
            : <String, dynamic>{};
        _access = access;
        _loading = false;
      });
    } catch (e) {
      setState(() {
        _error = e.toString().replaceFirst('Exception: ', '');
        _loading = false;
      });
    }
  }

  bool _can(String permission) => _access?.has(permission) == true;

  Future<void> _delete(Map<String, dynamic> item) async {
    final id = (item['_id'] ?? item['id'])?.toString();
    if (id == null || id.isEmpty) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete announcement?'),
        content: const Text(
            'This removes the notice from the publishing workspace. This action cannot be undone.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Delete')),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await _api.remove(id);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Announcement deleted.')));
        _load();
      }
    } catch (e) {
      if (mounted) _message(e);
    }
  }

  Future<void> _toggle(Map<String, dynamic> item) async {
    final id = (item['_id'] ?? item['id'])?.toString();
    if (id == null || id.isEmpty) return;
    final active = item['isActive'] == true;
    try {
      await _api.updateStatus(id, !active);
      _load();
    } catch (e) {
      if (mounted) _message(e);
    }
  }

  void _message(Object error) => ScaffoldMessenger.of(context)
      .showSnackBar(SnackBar(content: Text(error.toString())));

  Future<void> _openParticipants(Map<String, dynamic> item) async {
    final id = (item['_id'] ?? item['id'])?.toString();
    if (id == null ||
        id.isEmpty ||
        !_can(AdminPermissions.announcementsParticipantsView)) {
      return;
    }
    await Navigator.of(context).push<void>(MaterialPageRoute(
      builder: (_) => AdminPromoParticipantsScreen(
        announcementId: id,
        announcementTitle: _value(item, 'title'),
        api: _api,
        initialAccess: _access,
      ),
    ));
  }

  String _value(Map<String, dynamic> item, String key,
          [String fallback = '']) =>
      item[key]?.toString().trim().isNotEmpty == true
          ? item[key].toString()
          : fallback;

  @override
  Widget build(BuildContext context) {
    const ink = Color(0xFF102A43);
    const teal = Color(0xFF0F766E);
    return Scaffold(
      backgroundColor: const Color(0xFFF4F7F6),
      appBar: AppBar(
        title: const Text('Customer Announcements'),
        backgroundColor: Colors.white,
        foregroundColor: ink,
        elevation: 0,
        actions: [
          IconButton(onPressed: _load, icon: const Icon(Icons.refresh_rounded)),
          if (_can(AdminPermissions.announcementsCreate))
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: FilledButton.icon(
                onPressed: _openEditor,
                icon: const Icon(Icons.add_rounded),
                label: const Text('New announcement'),
                style: FilledButton.styleFrom(backgroundColor: teal),
              ),
            ),
        ],
      ),
      body: _loading
          ? const _LoadingState()
          : _error != null
              ? _ErrorState(message: _error!, retry: _load)
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView(
                    padding: const EdgeInsets.all(20),
                    children: [
                      if (_can(AdminPermissions.announcementsSummary))
                        _SummaryStrip(summary: _summary),
                      const SizedBox(height: 20),
                      if (_items.isEmpty)
                        const _EmptyState()
                      else
                        ..._items.map((item) => _AnnouncementTile(
                              item: item,
                              value: _value,
                              canEdit:
                                  _can(AdminPermissions.announcementsUpdate),
                              canActivate:
                                  _can(AdminPermissions.announcementsActivate),
                              canDelete:
                                  _can(AdminPermissions.announcementsDelete),
                              canViewParticipants: _can(AdminPermissions
                                  .announcementsParticipantsView),
                              tracked: _isTracked(item),
                              onEdit: () => _openEditor(item),
                              onToggle: () => _toggle(item),
                              onDelete: () => _delete(item),
                              onParticipants: () => _openParticipants(item),
                            )),
                    ],
                  ),
                ),
    );
  }

  bool _isTracked(Map<String, dynamic> item) {
    if (item['campaignTrackingEnabled'] == true ||
        item['trackingEnabled'] == true ||
        item['isTracked'] == true) {
      return true;
    }
    final tracking = item['tracking'];
    return tracking is Map &&
        (tracking['enabled'] == true || tracking['isEnabled'] == true);
  }

  Future<void> _openEditor([Map<String, dynamic>? item]) async {
    final result = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => _AnnouncementEditor(item: item, api: _api),
    );
    if (result == null) return;
    try {
      if (item == null) {
        await _api.create(result);
      } else {
        final id = (item['_id'] ?? item['id']).toString();
        await _api.update(id, result);
      }
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(item == null
                ? 'Announcement created.'
                : 'Announcement updated.')));
        _load();
      }
    } catch (e) {
      if (mounted) _message(e);
    }
  }
}

class _SummaryStrip extends StatelessWidget {
  const _SummaryStrip({required this.summary});
  final Map<String, dynamic> summary;
  @override
  Widget build(BuildContext context) {
    final values = [
      ['Total', summary['total'] ?? 0],
      ['Active', summary['active'] ?? 0],
      ['Scheduled', summary['scheduled'] ?? 0],
      ['Expired', summary['expired'] ?? 0],
      ['Views', summary['views'] ?? 0],
      ['Acknowledgements', summary['acknowledgements'] ?? 0],
      ['Dismissals', summary['dismissals'] ?? 0],
      ['Clicks', summary['clicks'] ?? 0],
    ];
    return Wrap(
      spacing: 12,
      runSpacing: 12,
      children: values
          .map((v) => Container(
                width: 180,
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: const Color(0xFFDCE7E3)),
                ),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(v[0].toString(),
                          style: const TextStyle(color: Colors.black54)),
                      const SizedBox(height: 8),
                      Text('${v[1]}',
                          style: const TextStyle(
                              fontSize: 24, fontWeight: FontWeight.w800)),
                    ]),
              ))
          .toList(),
    );
  }
}

class _AnnouncementTile extends StatelessWidget {
  const _AnnouncementTile(
      {required this.item,
      required this.value,
      required this.onEdit,
      required this.onToggle,
      required this.onDelete,
      required this.canEdit,
      required this.canActivate,
      required this.canDelete,
      required this.tracked,
      required this.canViewParticipants,
      required this.onParticipants});
  final Map<String, dynamic> item;
  final String Function(Map<String, dynamic>, String, [String]) value;
  final VoidCallback onEdit;
  final VoidCallback onToggle;
  final VoidCallback onDelete;
  final bool canEdit;
  final bool canActivate;
  final bool canDelete;
  final bool tracked;
  final bool canViewParticipants;
  final VoidCallback onParticipants;
  @override
  Widget build(BuildContext context) {
    final active = item['isActive'] == true;
    final metrics = item['metrics'] is Map
        ? Map<String, dynamic>.from(item['metrics'])
        : const <String, dynamic>{};
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      elevation: 0,
      color: Colors.white,
      shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: Color(0xFFDCE7E3))),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(value(item, 'title', 'Untitled announcement'),
                        style: const TextStyle(
                            fontSize: 17, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 6),
                    Text(value(item, 'message', 'No message'),
                        maxLines: 2, overflow: TextOverflow.ellipsis),
                  ]),
            ),
            PopupMenuButton<String>(
              enabled: canEdit || canDelete,
              onSelected: (v) => v == 'edit' ? onEdit() : onDelete(),
              itemBuilder: (_) => [
                if (canEdit)
                  const PopupMenuItem(value: 'edit', child: Text('Edit')),
                if (canDelete)
                  const PopupMenuItem(value: 'delete', child: Text('Delete')),
              ],
            ),
          ]),
          const SizedBox(height: 14),
          Wrap(spacing: 8, runSpacing: 8, children: [
            Chip(label: Text(value(item, 'type', 'GENERAL'))),
            Chip(label: Text(value(item, 'visibility', 'IN_APP'))),
            Chip(label: Text(active ? 'ACTIVE' : 'INACTIVE')),
            ...announcementDeliveryIssues(item)
                .map((issue) => Chip(label: Text(issue))),
          ]),
          const SizedBox(height: 12),
          Wrap(spacing: 20, runSpacing: 8, children: [
            Text('Views ${metrics['views'] ?? 0}'),
            Text('Acknowledgements ${metrics['acknowledgements'] ?? 0}'),
            Text('Dismissals ${metrics['dismissals'] ?? 0}'),
            Text('Clicks ${metrics['clicks'] ?? 0}'),
          ]),
          const Divider(height: 24),
          Wrap(
            spacing: 12,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (tracked && canViewParticipants)
                OutlinedButton.icon(
                    onPressed: onParticipants,
                    icon: const Icon(Icons.people_outline),
                    label: const Text('Promo Participants')),
              if (canActivate)
                TextButton.icon(
                    onPressed: onToggle,
                    icon: Icon(active
                        ? Icons.pause_circle_outline
                        : Icons.play_circle_outline),
                    label: Text(active ? 'Deactivate' : 'Activate')),
              Text('Priority ${value(item, 'priority', 'NORMAL')}',
                  style: const TextStyle(color: Colors.black54)),
            ],
          ),
        ]),
      ),
    );
  }
}

class _AnnouncementEditor extends StatefulWidget {
  const _AnnouncementEditor({this.item, required this.api});
  final AdminAnnouncementsApi api;
  final Map<String, dynamic>? item;
  @override
  State<_AnnouncementEditor> createState() => _AnnouncementEditorState();
}

class _AnnouncementEditorState extends State<_AnnouncementEditor> {
  late final TextEditingController _title;
  late final TextEditingController _message;
  late final TextEditingController _image;
  late final TextEditingController _ctaLabel;
  late final TextEditingController _ctaUrl;
  late final TextEditingController _startAt;
  late final TextEditingController _endAt;
  late final TextEditingController _selectedCustomerIds;
  late final TextEditingController _selectedRole;
  late final TextEditingController _priority;
  late final TextEditingController _trackingGoal;
  late final TextEditingController _trackingMetric;
  late final TextEditingController _qualifyingTransactionCount;
  late final TextEditingController _qualifyingTransactionValue;
  late final TextEditingController _eligibilityStartAt;
  late final TextEditingController _eligibilityEndAt;
  late final TextEditingController _eligibleTransactionTypes;
  late final TextEditingController _rewardDescription;
  String _type = 'PROMOTION';
  String _style = 'BANNER';
  String _visibility = 'UNTIL_DISMISSED';
  String _audience = 'ALL';
  String _campaignStatus = 'DRAFT';
  bool _isActive = true;
  bool _trackingEnabled = false;
  bool _uploading = false;

  Future<void> _pickIsoDateTime(TextEditingController target) async {
    final existing = DateTime.tryParse(target.text.trim())?.toLocal();
    final now = DateTime.now();
    final pickedDate = await showDatePicker(
      context: context,
      initialDate: existing ?? now,
      firstDate: DateTime(now.year - 1),
      lastDate: DateTime(now.year + 5),
    );
    if (pickedDate == null || !mounted) return;
    final pickedTime = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(existing ?? now),
    );
    final dt = DateTime(
      pickedDate.year,
      pickedDate.month,
      pickedDate.day,
      pickedTime?.hour ?? 0,
      pickedTime?.minute ?? 0,
    ).toUtc();
    if (mounted) {
      setState(() => target.text = dt.toIso8601String());
    }
  }
  Future<void> _uploadImage() async {
    setState(() => _uploading = true);
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['jpg', 'jpeg', 'png', 'webp'],
        withData: true,
        allowMultiple: false,
      );
      if (result == null) return;
      final file = result.files.single;
      if (file.size > 5 * 1024 * 1024 || file.bytes == null) {
        throw Exception('Choose a JPEG, PNG, or WebP image, 5 MB or smaller.');
      }
      final url = await widget.api.uploadImage(file.bytes!, file.name);
      if (mounted) setState(() => _image.text = url);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('Image upload failed. Use a valid image up to 5 MB, '
                'or paste an existing HTTPS image URL.')));
      }
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }
  final _formKey = GlobalKey<FormState>();
  @override
  void initState() {
    super.initState();
    final i = widget.item ?? {};
    _title = TextEditingController(text: i['title']?.toString());
    _message = TextEditingController(text: i['message']?.toString());
    _image = TextEditingController(text: i['imageUrl']?.toString());
    final cta = i['cta'] is Map ? i['cta'] as Map : {};
    _ctaLabel = TextEditingController(text: cta['label']?.toString());
    _ctaUrl = TextEditingController(text: cta['url']?.toString());
    _startAt = TextEditingController(text: i['startAt']?.toString());
    _endAt = TextEditingController(text: i['endAt']?.toString());
    _selectedCustomerIds = TextEditingController(
        text: (i['selectedCustomerIds'] is List)
            ? (i['selectedCustomerIds'] as List).join(', ')
            : '');
    _selectedRole = TextEditingController(text: i['selectedRole']?.toString());
    _priority = TextEditingController(text: '${i['priority'] ?? 0}');
    final tracking = i['tracking'] is Map
        ? Map<String, dynamic>.from(i['tracking'] as Map)
        : <String, dynamic>{};
    _trackingEnabled = i['campaignTrackingEnabled'] == true ||
        i['trackingEnabled'] == true ||
        i['isTracked'] == true ||
        tracking['enabled'] == true ||
        tracking['isEnabled'] == true;
    final String fallbackMetric =
        i['qualifyingTransactionValue'] != null ? 'VALUE' : 'TRANSACTIONS';
    final String metric =
        '${i['trackingMetric'] ?? tracking['metric'] ?? fallbackMetric}';
    final dynamic fallbackGoal = metric == 'TRANSACTIONS'
        ? i['qualifyingTransactionCount']
        : i['qualifyingTransactionValue'];
    _trackingGoal = TextEditingController(
        text: '${i['trackingGoal'] ?? tracking['goal'] ?? fallbackGoal ?? ''}');
    _trackingMetric = TextEditingController(text: metric);
    _qualifyingTransactionCount =
        TextEditingController(text: '${i['qualifyingTransactionCount'] ?? ''}');
    _qualifyingTransactionValue =
        TextEditingController(text: '${i['qualifyingTransactionValue'] ?? ''}');
    _eligibilityStartAt =
        TextEditingController(text: '${i['eligibilityStartAt'] ?? ''}');
    _eligibilityEndAt =
        TextEditingController(text: '${i['eligibilityEndAt'] ?? ''}');
    _eligibleTransactionTypes = TextEditingController(
        text: i['eligibleTransactionTypes'] is List
            ? (i['eligibleTransactionTypes'] as List).join(', ')
            : '');
    _rewardDescription =
        TextEditingController(text: '${i['rewardDescription'] ?? ''}');
    _type = i['type']?.toString() ?? _type;
    _style = i['style']?.toString() ?? _style;
    _visibility = i['visibility']?.toString() ?? _visibility;
    _audience = i['audience']?.toString() ?? _audience;
    _campaignStatus = i['campaignStatus']?.toString() ?? _campaignStatus;
    _isActive = widget.item == null ? true : i['isActive'] == true;
  }

  @override
  void dispose() {
    for (final c in [
      _title,
      _message,
      _image,
      _ctaLabel,
      _ctaUrl,
      _startAt,
      _endAt,
      _selectedCustomerIds,
      _selectedRole,
      _priority,
      _trackingGoal,
      _trackingMetric,
      _qualifyingTransactionCount,
      _qualifyingTransactionValue,
      _eligibilityStartAt,
      _eligibilityEndAt,
      _eligibleTransactionTypes,
      _rewardDescription
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  InputDecoration _dec(String label) =>
      InputDecoration(labelText: label, border: const OutlineInputBorder());
  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text(
            widget.item == null ? 'New announcement' : 'Edit announcement'),
        content: SizedBox(
          width: 560,
          child: Form(
            key: _formKey,
            child: SingleChildScrollView(
              child: Column(children: [
                TextFormField(
                    controller: _title,
                    decoration: _dec('Title'),
                    validator: (v) =>
                        v!.trim().isEmpty ? 'Title is required' : null),
                const SizedBox(height: 12),
                TextFormField(
                    controller: _message,
                    decoration: _dec('Message'),
                    minLines: 4,
                    maxLines: 7,
                    validator: (v) =>
                        v!.trim().isEmpty ? 'Message is required' : null),
                const SizedBox(height: 12),
                Column(children: [
                  DropdownButtonFormField<String>(
                      isExpanded: true,
                      value: _type,
                      decoration: _dec('Type'),
                      items: [
                        'INFO',
                        'SUCCESS',
                        'WARNING',
                        'CRITICAL',
                        'PROMOTION',
                        'MAINTENANCE',
                        'SECURITY'
                      ]
                          .map(
                              (v) => DropdownMenuItem(value: v, child: Text(v)))
                          .toList(),
                      onChanged: (v) => setState(() => _type = v!)),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                      isExpanded: true,
                      value: _style,
                      decoration: _dec('Display style'),
                      items: ['POPUP', 'BANNER', 'BOTH']
                          .map(
                              (v) => DropdownMenuItem(value: v, child: Text(v)))
                          .toList(),
                      onChanged: (v) => setState(() => _style = v!)),
                ]),
                const SizedBox(height: 12),
                Column(children: [
                  DropdownButtonFormField<String>(
                      isExpanded: true,
                      value: _audience,
                      decoration: _dec('Audience'),
                      items: [
                        'ALL',
                        'ACTIVE',
                        'KYC_PENDING',
                        'KYC_VERIFIED',
                        'SELECTED_CUSTOMERS',
                        'SELECTED_ROLE'
                      ]
                          .map(
                              (v) => DropdownMenuItem(value: v, child: Text(v)))
                          .toList(),
                      onChanged: (v) => setState(() => _audience = v!)),
                  const SizedBox(height: 12),
                  TextFormField(
                      controller: _priority,
                      keyboardType: TextInputType.number,
                      decoration: _dec('Priority (integer)'),
                      validator: (v) => int.tryParse(v?.trim() ?? '') == null
                          ? 'Enter a whole number'
                          : null),
                ]),
                const SizedBox(height: 12),
                if (_audience == 'SELECTED_CUSTOMERS' ||
                    _audience == 'SELECTED_ROLE')
                  TextFormField(
                    controller: _audience == 'SELECTED_CUSTOMERS'
                        ? _selectedCustomerIds
                        : _selectedRole,
                    decoration: _dec(_audience == 'SELECTED_CUSTOMERS'
                        ? 'Selected customer IDs (comma separated)'
                        : 'Selected role'),
                    validator: (v) => v!.trim().isEmpty
                        ? 'Targeting values are required'
                        : null,
                  ),
                const SizedBox(height: 12),
                TextFormField(
                    controller: _image,
                    onFieldSubmitted: (_) => setState(() {}),
                    decoration: _dec('Image URL (optional)').copyWith(
                        helperText: 'Upload an image or paste its existing HTTPS URL.')),
                const SizedBox(height: 8),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  OutlinedButton.icon(
                    onPressed: _uploading ? null : _uploadImage,
                    icon: const Icon(Icons.upload_outlined),
                    label: Text(_uploading ? 'Uploading…' : 'Upload banner image'),
                  ),
                  TextButton(
                      onPressed: () => setState(() {}),
                      child: const Text('Preview image')),
                ]),
                if (Uri.tryParse(_image.text.trim())?.scheme == 'https')
                  SizedBox(
                    width: double.infinity,
                    height: 180,
                    child: Image.network(_image.text.trim(),
                        fit: BoxFit.contain,
                        errorBuilder: (_, __, ___) => const Center(
                            child: Text('Image could not be loaded. Check the URL.'))),
                  ),
                const SizedBox(height: 12),
                Column(children: [
                  TextFormField(
                      controller: _ctaLabel,
                      decoration: _dec('CTA label (optional)')),
                  const SizedBox(height: 12),
                  TextFormField(
                      controller: _ctaUrl,
                      decoration: _dec('CTA URL (optional)')),
                ]),
                const SizedBox(height: 12),
                Column(children: [
                  TextFormField(
                      controller: _startAt,
                      decoration: _dec('Start at (ISO 8601, optional)').copyWith(
                          helperText: 'Blank: publish immediately with no start limit.',
                          suffixIcon: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              IconButton(
                                tooltip: 'Pick start date & time',
                                icon: const Icon(Icons.calendar_today_outlined, size: 18),
                                onPressed: () => _pickIsoDateTime(_startAt),
                              ),
                              if (_startAt.text.isNotEmpty)
                                IconButton(
                                  tooltip: 'Clear start date',
                                  icon: const Icon(Icons.clear, size: 18),
                                  onPressed: () => setState(() => _startAt.clear()),
                                ),
                            ],
                          ))),
                  const SizedBox(height: 12),
                  TextFormField(
                      controller: _endAt,
                      decoration: _dec('Expiry / End at (ISO 8601, optional)').copyWith(
                          helperText: 'Expired promotions are automatically hidden.',
                          suffixIcon: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              IconButton(
                                tooltip: 'Pick expiry date & time',
                                icon: const Icon(Icons.calendar_today_outlined, size: 18),
                                onPressed: () => _pickIsoDateTime(_endAt),
                              ),
                              if (_endAt.text.isNotEmpty)
                                IconButton(
                                  tooltip: 'Clear expiry date',
                                  icon: const Icon(Icons.clear, size: 18),
                                  onPressed: () => setState(() => _endAt.clear()),
                                ),
                            ],
                          ))),
                ]),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                    isExpanded: true,
                    value: _visibility,
                    decoration: _dec('Visibility'),
                    items: [
                      'UNTIL_DISMISSED',
                      'EVERY_LOGIN',
                      'ONCE',
                      'MANDATORY'
                    ]
                        .map((v) => DropdownMenuItem(value: v, child: Text(v)))
                        .toList(),
                    onChanged: (v) => setState(() => _visibility = v!)),
                const SizedBox(height: 8),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Publish immediately (Active)'),
                  subtitle: const Text(
                      'When enabled, this promo banner appears on Customer Web & Android within 30 seconds.'),
                  value: _isActive,
                  onChanged: (value) => setState(() => _isActive = value),
                ),
                 const SizedBox(height: 16),
                 Card(
                   elevation: 0,
                   color: const Color(0xFFF4F7F6),
                   child: Padding(
                     padding: const EdgeInsets.all(12),
                     child: Column(
                       crossAxisAlignment: CrossAxisAlignment.start,
                       children: [
                         SwitchListTile(
                           contentPadding: EdgeInsets.zero,
                           title: const Text('Enable campaign tracking'),
                           subtitle: const Text(
                               'Track participant progress and qualified winners for this promotion.'),
                           value: _trackingEnabled,
                           onChanged: (value) =>
                               setState(() => _trackingEnabled = value),
                         ),
                         if (_trackingEnabled) ...[
                           const SizedBox(height: 8),
                           TextFormField(
                             controller: _qualifyingTransactionCount,
                             keyboardType: TextInputType.number,
                             decoration:
                                 _dec('Qualifying transaction count (optional)'),
                             validator: (value) {
                               if (value == null || value.trim().isEmpty) {
                                 return null;
                               }
                               final count = int.tryParse(value.trim());
                               return count == null || count < 1
                                   ? 'Enter a positive whole number'
                                   : null;
                             },
                           ),
                           const SizedBox(height: 12),
                           TextFormField(
                             controller: _qualifyingTransactionValue,
                             keyboardType: TextInputType.number,
                             decoration:
                                 _dec('Qualifying transaction value (optional)'),
                             validator: (value) {
                               if (value == null || value.trim().isEmpty) {
                                 return null;
                               }
                               final amount = int.tryParse(value.trim());
                               return amount == null || amount < 0
                                   ? 'Enter a nonnegative whole number'
                                   : null;
                             },
                           ),
                           const SizedBox(height: 12),
                           TextFormField(
                             controller: _eligibilityStartAt,
                             decoration:
                                 _dec('Eligibility starts at (ISO 8601)'),
                             validator: (value) => value == null ||
                                     value.trim().isEmpty ||
                                     DateTime.tryParse(value.trim()) != null
                                 ? null
                                 : 'Enter a valid ISO 8601 date',
                           ),
                           const SizedBox(height: 12),
                           TextFormField(
                             controller: _eligibilityEndAt,
                             decoration: _dec('Eligibility ends at (ISO 8601)'),
                             validator: (value) {
                               if (value == null ||
                                   value.trim().isEmpty ||
                                   DateTime.tryParse(value.trim()) != null) {
                                 return null;
                               }
                               return 'Enter a valid ISO 8601 date';
                             },
                           ),
                           const SizedBox(height: 12),
                           TextFormField(
                             controller: _eligibleTransactionTypes,
                             decoration: _dec(
                                 'Eligible transaction types (comma separated)'),
                           ),
                           const SizedBox(height: 12),
                           TextFormField(
                             controller: _rewardDescription,
                             decoration: _dec('Reward description (optional)'),
                             maxLength: 500,
                           ),
                           const SizedBox(height: 12),
                           DropdownButtonFormField<String>(
                             value: const ['DRAFT', 'ACTIVE', 'ENDED']
                                     .contains(_campaignStatus)
                                 ? _campaignStatus
                                 : 'DRAFT',
                             decoration: _dec('Campaign status'),
                             items: const [
                               DropdownMenuItem(
                                   value: 'DRAFT', child: Text('Draft')),
                               DropdownMenuItem(
                                   value: 'ACTIVE', child: Text('Active')),
                               DropdownMenuItem(
                                   value: 'ENDED', child: Text('Ended')),
                             ],
                             onChanged: (value) => setState(
                                 () => _campaignStatus = value ?? 'DRAFT'),
                           ),
                           const SizedBox(height: 12),
                           TextFormField(
                             controller: _trackingGoal,
                             keyboardType: TextInputType.number,
                             decoration: _dec('Qualification goal (optional)'),
                             validator: (value) {
                               if (!_trackingEnabled ||
                                   value == null ||
                                   value.trim().isEmpty) {
                                 return null;
                               }
                               final goal = num.tryParse(value.trim());
                               return goal == null || goal <= 0
                                   ? 'Enter a goal greater than zero'
                                   : null;
                             },
                           ),
                           const SizedBox(height: 12),
                           DropdownButtonFormField<String>(
                             value: const ['VALUE', 'PROGRESS', 'TRANSACTIONS']
                                     .contains(_trackingMetric.text)
                                 ? _trackingMetric.text
                                 : 'VALUE',
                             decoration: _dec('Qualification metric'),
                             items: const [
                               DropdownMenuItem(
                                   value: 'VALUE', child: Text('Value')),
                               DropdownMenuItem(
                                   value: 'PROGRESS', child: Text('Progress')),
                               DropdownMenuItem(
                                   value: 'TRANSACTIONS',
                                   child: Text('Transactions')),
                             ],
                             onChanged: (value) => setState(
                                 () => _trackingMetric.text = value ?? 'VALUE'),
                           ),
                         ],
                       ],
                     ),
                   ),
                 ),
              ]),
            ),
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel')),
          OutlinedButton(
              onPressed: () {
                if (_formKey.currentState!.validate()) _preview();
              },
              child: const Text('Preview')),
          FilledButton(
              onPressed: _uploading ? null : () {
                if (_formKey.currentState!.validate()) {
                  Navigator.pop(context, _payload());
                }
              },
              child: const Text('Save')),
        ],
      );
  Map<String, dynamic> _payload() => {
        'title': _title.text.trim(),
        'message': _message.text.trim(),
        'type': _type,
        'style': _style,
        'imageUrl': _image.text.trim(),
        'cta': {'label': _ctaLabel.text.trim(), 'url': _ctaUrl.text.trim()},
        'priority': int.parse(_priority.text.trim()),
        'audience': _audience,
        'selectedCustomerIds': _selectedCustomerIds.text
            .split(',')
            .map((v) => v.trim())
            .where((v) => v.isNotEmpty)
            .toList(),
        'selectedRole': _selectedRole.text.trim().isEmpty
            ? null
            : _selectedRole.text.trim(),
        'startAt': _startAt.text.trim().isEmpty ? null : _startAt.text.trim(),
        'endAt': _endAt.text.trim().isEmpty ? null : _endAt.text.trim(),
        'visibility': _visibility,
        'trackingEnabled': _trackingEnabled,
        'campaignTrackingEnabled': _trackingEnabled,
        'qualifyingTransactionCount':
            int.tryParse(_qualifyingTransactionCount.text.trim()),
        'qualifyingTransactionValue':
            int.tryParse(_qualifyingTransactionValue.text.trim()),
        'eligibilityStartAt': _eligibilityStartAt.text.trim().isEmpty
            ? null
            : _eligibilityStartAt.text.trim(),
        'eligibilityEndAt': _eligibilityEndAt.text.trim().isEmpty
            ? null
            : _eligibilityEndAt.text.trim(),
        'eligibleTransactionTypes': _eligibleTransactionTypes.text
            .split(',')
            .map((value) => value.trim().toUpperCase())
            .where((value) => value.isNotEmpty)
            .toList(),
        'campaignStatus': _campaignStatus,
        'rewardDescription': _rewardDescription.text.trim(),
        'tracking': {
          'enabled': _trackingEnabled,
          if (num.tryParse(_trackingGoal.text.trim()) != null)
            'goal': num.parse(_trackingGoal.text.trim()),
          'metric': _trackingMetric.text.trim().isEmpty
              ? 'VALUE'
              : _trackingMetric.text.trim(),
        },
        'isActive': _isActive,
      };
  void _preview() => showDialog<void>(
        context: context,
        builder: (_) => AlertDialog(
          title: const Text('Customer preview'),
          content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(_title.text,
                    style: const TextStyle(
                        fontSize: 20, fontWeight: FontWeight.w800)),
                const SizedBox(height: 12),
                Text(_message.text),
                if (_ctaLabel.text.trim().isNotEmpty) ...[
                  const SizedBox(height: 16),
                  FilledButton(onPressed: null, child: Text('Preview CTA'))
                ],
              ]),
        ),
      );
}

class _LoadingState extends StatelessWidget {
  const _LoadingState();
  @override
  Widget build(BuildContext context) =>
      const Center(child: CircularProgressIndicator());
}

class _ErrorState extends StatelessWidget {
  const _ErrorState({required this.message, required this.retry});
  final String message;
  final VoidCallback retry;
  @override
  Widget build(BuildContext context) => Center(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
        const Icon(Icons.error_outline, size: 44),
        const SizedBox(height: 12),
        Text(message, textAlign: TextAlign.center),
        const SizedBox(height: 16),
        FilledButton(onPressed: retry, child: const Text('Retry'))
      ]));
}

class _EmptyState extends StatelessWidget {
  const _EmptyState();
  @override
  Widget build(BuildContext context) => const Padding(
      padding: EdgeInsets.symmetric(vertical: 90),
      child: Column(children: [
        Icon(Icons.campaign_outlined, size: 54, color: Colors.black38),
        SizedBox(height: 12),
        Text('No customer announcements yet',
            style: TextStyle(fontWeight: FontWeight.w800)),
        SizedBox(height: 6),
        Text(
            'Create a notice to reach customers from one controlled workspace.')
      ]));
}
