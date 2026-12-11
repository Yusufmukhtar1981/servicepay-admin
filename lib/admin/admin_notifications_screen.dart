import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'admin_push_api.dart';

const _green = Color(0xFF0E8A4A);
const _greenDark = Color(0xFF0A5C33);
const _surface = Color(0xFFF3F7F4);
const _ink = Color(0xFF15261C);
const _muted = Color(0xFF5E6E64);

const kPushTitleMax = 160;
const kPushMessageMax = 2000;

/// Head Office push notification composer and campaign history.
class AdminNotificationsScreen extends StatefulWidget {
  const AdminNotificationsScreen({super.key, this.api});

  final AdminPushApi? api;

  @override
  State<AdminNotificationsScreen> createState() =>
      _AdminNotificationsScreenState();
}

class _AdminNotificationsScreenState extends State<AdminNotificationsScreen> {
  late final AdminPushApi api = widget.api ?? AdminPushApi();

  final titleCtrl = TextEditingController();
  final messageCtrl = TextEditingController();
  final customerSearchCtrl = TextEditingController();
  final historySearchCtrl = TextEditingController();

  // Capabilities & Diagnostics
  bool capsLoading = true;
  String? capsError;
  bool deliveryEnabled = false;
  bool canSend = false;
  bool canView = false;
  bool manualOnly = false;
  String? manualBlockReason;
  Map<String, dynamic>? diagnostics;
  bool diagnosticsLoading = false;

  // Compose
  String audienceKind = 'ALL_CUSTOMERS';
  final Map<String, Map<String, dynamic>> selected = {};
  List<Map<String, dynamic>> customers = [];
  bool customersLoading = false;
  String? customersError;
  int? previewCount;
  int? previewEligibleDevices;
  int? previewReachableCustomers;
  bool previewLoading = false;
  String? composeError;
  String? composeNotice;

  // Submission
  String? idempotencyKey;
  String? keyFingerprint;
  bool submitting = false;
  bool ambiguous = false;

  // History
  List<Map<String, dynamic>> campaigns = [];
  bool historyLoading = false;
  String? historyError;
  int historyPage = 1;
  int historyTotal = 0;
  static const historyLimit = 20;

  bool get locked => submitting || ambiguous;

  @override
  void initState() {
    super.initState();
    titleCtrl.addListener(_onContentChanged);
    messageCtrl.addListener(_onContentChanged);
    _loadCapabilities();
  }

  @override
  void dispose() {
    titleCtrl.dispose();
    messageCtrl.dispose();
    customerSearchCtrl.dispose();
    historySearchCtrl.dispose();
    if (widget.api == null) api.close();
    super.dispose();
  }

  Map<String, dynamic> get audience => {
        'kind': audienceKind,
        if (audienceKind == 'SELECTED_CUSTOMERS')
          'userIds': selected.keys.toList()..sort(),
      };

  String get fingerprint =>
      '${titleCtrl.text.trim()}\u0000${messageCtrl.text.trim()}\u0000$audience';

  void _onContentChanged() {
    // A pending ambiguous request keeps its key; fields are read-only then.
    if (ambiguous || submitting) return;
    if (idempotencyKey != null && keyFingerprint != fingerprint) {
      idempotencyKey = null;
      keyFingerprint = null;
    }
    if (previewCount != null || composeError != null) {
      setState(() {
        previewCount = null;
        composeError = null;
      });
    } else {
      setState(() {});
    }
  }

  Future<void> _loadCapabilities() async {
    setState(() {
      capsLoading = true;
      capsError = null;
    });
    try {
      final c = await api.capabilities();
      if (!mounted) return;
      setState(() {
        manualOnly = c['manualOnly'] == true;
        manualBlockReason = c['manualBlockReason']?.toString();
        deliveryEnabled = manualOnly
            ? c['manualSendingEnabled'] == true
            : c['deliveryEnabled'] == true;
        canSend = c['canSend'] == true;
        canView = c['canView'] == true;
        capsLoading = false;
      });
      if (canView) {
        _loadHistory();
        _loadDiagnostics();
      }
    } on AdminPushException catch (e) {
      if (!mounted) return;
      setState(() {
        capsLoading = false;
        canSend = false;
        canView = false;
        capsError = e.statusCode == 403
            ? 'Your account does not have access to push notifications.'
            : e.message;
      });
    }
  }

  Future<void> _searchCustomers() async {
    setState(() {
      customersLoading = true;
      customersError = null;
    });
    try {
      final r = await api.customers(search: customerSearchCtrl.text);
      if (!mounted) return;
      setState(() {
        customers = ((r['customers'] as List?) ?? [])
            .whereType<Map>()
            .map((m) => Map<String, dynamic>.from(m))
            .toList();
        customersLoading = false;
      });
    } on AdminPushException catch (e) {
      if (!mounted) return;
      setState(() {
        customersLoading = false;
        customersError = e.message;
      });
    }
  }

  void _setAudience(String kind) {
    if (locked) return;
    setState(() => audienceKind = kind);
    _onContentChanged();
    if (kind == 'SELECTED_CUSTOMERS' && customers.isEmpty) _searchCustomers();
  }

  void _toggleCustomer(Map<String, dynamic> c, bool on) {
    if (locked) return;
    final id = c['id'].toString();
    setState(() {
      if (on) {
        selected[id] = c;
      } else {
        selected.remove(id);
      }
    });
    _onContentChanged();
  }

  String? _validate() {
    final t = titleCtrl.text.trim();
    final m = messageCtrl.text.trim();
    if (t.isEmpty) return 'Title is required.';
    if (t.length > kPushTitleMax) {
      return 'Title must be $kPushTitleMax characters or fewer.';
    }
    if (m.isEmpty) return 'Message is required.';
    if (m.length > kPushMessageMax) {
      return 'Message must be $kPushMessageMax characters or fewer.';
    }
    if (audienceKind == 'SELECTED_CUSTOMERS' && selected.isEmpty) {
      return 'Select at least one customer.';
    }
    return null;
  }

  Future<void> _loadDiagnostics() async {
    setState(() => diagnosticsLoading = true);
    try {
      final r = await api.diagnostics();
      if (!mounted) return;
      setState(() {
        diagnostics = r['diagnostics'] is Map
            ? Map<String, dynamic>.from(r['diagnostics'] as Map)
            : null;
        diagnosticsLoading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => diagnosticsLoading = false);
    }
  }

  Future<void> _preview() async {
    final err = _validate();
    if (err != null) {
      setState(() => composeError = err);
      return;
    }
    final requestedFingerprint = fingerprint;
    setState(() {
      previewLoading = true;
      composeError = null;
      composeNotice = null;
    });
    try {
      final r = await api.preview(audience);
      if (!mounted) return;
      setState(() {
        final matched = requestedFingerprint == fingerprint;
        previewCount = matched ? (r['count'] as num?)?.toInt() ?? 0 : null;
        previewEligibleDevices = matched ? (r['eligibleDevices'] as num?)?.toInt() : null;
        previewReachableCustomers = matched ? (r['reachableCustomers'] as num?)?.toInt() : null;
        if (!matched) {
          composeError = 'The draft changed. Preview the updated audience again.';
        }
        previewLoading = false;
      });
    } on AdminPushException catch (e) {
      if (!mounted) return;
      setState(() {
        previewLoading = false;
        composeError = e.message;
      });
    }
  }

  Future<void> _confirmAndSubmit() async {
    if (manualOnly && previewCount == null) await _preview();
    if (!mounted) return;
    if (previewCount == null || !canSend || !deliveryEnabled) return;
    if (previewCount == 0) {
      setState(() => composeError = 'No customers match this audience.');
      return;
    }
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(manualOnly ? 'Confirm manual notification' : 'Confirm push campaign'),
        content: SizedBox(
          width: 420,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${manualOnly ? 'Send this manual notification to registered devices for' : 'This will queue a push notification for'} $previewCount '
                'customer${previewCount == 1 ? '' : 's'} '
                '(${_audienceLabel(audienceKind)}).',
              ),
              const SizedBox(height: 14),
              _NotificationPreview(
                  title: titleCtrl.text.trim(),
                  message: messageCtrl.text.trim()),
              const SizedBox(height: 12),
              Text(
                manualOnly
                    ? 'Firebase acceptance is not proof of device delivery. Never include passwords, OTPs or private customer information.'
                    : 'Queued means accepted for processing, not delivered to devices.',
                style: TextStyle(fontSize: 12, color: _muted),
              ),
              const SizedBox(height: 8),
              Text(
                manualOnly
                    ? 'The title and message can appear on the device lock screen. Tapping opens ServicePay; normal authentication remains required.'
                    : 'For privacy, the Android lock screen shows a generic ServicePay '
                        'update. This title and message are visible inside the signed-in app.',
                style: TextStyle(fontSize: 12, color: _muted),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel')),
          FilledButton(
            key: const Key('push-confirm-send'),
            style: FilledButton.styleFrom(backgroundColor: _green),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(manualOnly ? 'Confirm and send' : 'Confirm and queue'),
          ),
        ],
      ),
    );
    if (ok == true) await _submit();
  }

  Future<void> _submit() async {
    if (submitting) return;
    idempotencyKey ??= AdminPushApi.newIdempotencyKey();
    keyFingerprint ??= fingerprint;
    setState(() {
      submitting = true;
      composeError = null;
      composeNotice = null;
    });
    try {
      final submit = manualOnly ? api.sendManual : api.createCampaign;
      final r = await submit(
        title: titleCtrl.text.trim(),
        message: messageCtrl.text.trim(),
        audience: audience,
        idempotencyKey: idempotencyKey!,
      );
      if (!mounted) return;
      final c = Map<String, dynamic>.from(
          (r[manualOnly ? 'request' : 'campaign'] as Map?) ?? {});
      final dup = r['duplicate'] == true;
      final uncertain = manualOnly &&
          const {'SENDING', 'UNKNOWN'}.contains(c['status']);
      if (!uncertain) {
        idempotencyKey = null;
        keyFingerprint = null;
      }
      setState(() {
        submitting = false;
        ambiguous = uncertain;
        if (!uncertain) {
          previewCount = null;
          selected.clear();
          audienceKind = 'ALL_CUSTOMERS';
        }
        if (manualOnly) {
          if (uncertain) {
            composeError = 'The original notification is ${c['status']}. '
                'Check the original request; do not send a new copy.';
          } else if (c['status'] == 'QUEUED') {
            composeNotice = '${dup ? 'Original request. ' : ''}'
                'Queued for ${c['totalDevices'] ?? 0} registered devices. '
                'Refresh history to track Firebase acceptance and device-reported delivery.';
          } else if (c['status'] == 'NO_DEVICES') {
            composeError = 'No eligible registered Customer devices were found. Nothing was sent.';
          } else if (c['status'] == 'FAILED') {
            composeError = 'Firebase accepted no devices. Failed: ${c['failedCount'] ?? 0}; skipped: ${c['skippedCount'] ?? 0}.';
          } else {
            composeNotice = '${dup ? 'Original request. ' : ''}'
                'Firebase accepted: ${c['acceptedCount'] ?? 0}; '
                'device delivered: ${c['deliveredCount'] ?? 0}; '
                'opened: ${c['openedCount'] ?? 0}; '
                'failed: ${c['failedCount'] ?? 0}; skipped: ${c['skippedCount'] ?? 0}.';
          }
        } else {
          composeNotice = dup
              ? 'This request was already recorded. Campaign status: ${c['status'] ?? 'PENDING'}.'
              : 'Campaign queued for ${c['recipientCount'] ?? 0} recipients. '
                  'Status: ${c['status'] ?? 'PENDING'}. Delivery is not confirmed.';
        }
      });
      if (!uncertain &&
          (!manualOnly || !const {'FAILED', 'NO_DEVICES'}.contains(c['status']))) {
        titleCtrl.clear();
        messageCtrl.clear();
      }
      historyPage = 1;
      _loadHistory();
    } on AdminPushException catch (e) {
      if (!mounted) return;
      setState(() {
        submitting = false;
        ambiguous = e.ambiguous;
        composeError = e.ambiguous
            ? '${e.message} Retry sends the identical request with the same '
                'key, so it cannot create a duplicate notification.'
            : e.message;
      });
    }
  }

  Future<void> _saveDraft() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('admin_push_draft_title', titleCtrl.text.trim());
    await prefs.setString('admin_push_draft_message', messageCtrl.text.trim());
    await prefs.setString('admin_push_draft_audience', audienceKind);
    if (!mounted) return;
    setState(() => composeNotice = 'Draft saved locally.');
  }

  Future<void> _loadDraft() async {
    final prefs = await SharedPreferences.getInstance();
    final t = prefs.getString('admin_push_draft_title') ?? '';
    final m = prefs.getString('admin_push_draft_message') ?? '';
    final a = prefs.getString('admin_push_draft_audience') ?? 'ALL_CUSTOMERS';
    if (!mounted) return;
    if (t.isEmpty && m.isEmpty) {
      setState(() => composeNotice = 'No saved draft found.');
      return;
    }
    setState(() {
      titleCtrl.text = t;
      messageCtrl.text = m;
      audienceKind = a;
      composeNotice = 'Draft loaded.';
    });
  }

  Future<void> _retryManual(String id) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Retry confirmed device failures?'),
        content: const Text(
          'Only devices with confirmed retryable errors will be re-queued. '
          'Accepted and uncertain deliveries are never resent.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: _green),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Confirm retry'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() {
      composeError = null;
      composeNotice = null;
    });
    try {
      final r = await api.retryManual(id,
          idempotencyKey: AdminPushApi.newIdempotencyKey());
      if (!mounted) return;
      final req = Map<String, dynamic>.from((r['request'] as Map?) ?? {});
      setState(() {
        composeNotice =
            'Retry queued — Status: ${req['status'] ?? 'QUEUED'}, queued: ${req['queuedCount'] ?? 0}, accepted: ${req['acceptedCount'] ?? 0}, delivered: ${req['deliveredCount'] ?? 0}, failed: ${req['failedCount'] ?? 0}.';
      });
      _loadHistory();
    } on AdminPushException catch (e) {
      if (!mounted) return;
      setState(() => composeError = e.message);
    }
  }

  Future<void> _loadHistory() async {
    setState(() {
      historyLoading = true;
      historyError = null;
    });
    try {
      if (manualOnly) {
        final r = await api.manualHistory(limit: historyLimit);
        if (!mounted) return;
        setState(() {
          campaigns = ((r['requests'] as List?) ?? [])
              .whereType<Map>()
              .map((m) => Map<String, dynamic>.from(m))
              .toList();
          historyTotal = campaigns.length;
          historyLoading = false;
        });
        return;
      }
      final r = await api.campaigns(
          search: historySearchCtrl.text, page: historyPage, limit: historyLimit);
      if (!mounted) return;
      setState(() {
        campaigns = ((r['campaigns'] as List?) ?? [])
            .whereType<Map>()
            .map((m) => Map<String, dynamic>.from(m))
            .toList();
        historyTotal = (r['total'] as num?)?.toInt() ?? campaigns.length;
        historyLoading = false;
      });
    } on AdminPushException catch (e) {
      if (!mounted) return;
      setState(() {
        historyLoading = false;
        historyError = e.message;
      });
    }
  }

  Future<void> _openDetail(String id) async {
    await showDialog<void>(
      context: context,
      builder: (_) => _CampaignDetailDialog(api: api, id: id),
    );
  }

  // ---------------------------------------------------------------- UI

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _surface,
      appBar: AppBar(
        title: const Text('Push Notifications'),
        backgroundColor: _green,
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            tooltip: 'Refresh',
            onPressed: capsLoading ? null : _loadCapabilities,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: SafeArea(child: _body()),
    );
  }

  Widget _body() {
    if (capsLoading) {
      return const Center(
          child: Padding(
        padding: EdgeInsets.all(32),
        child: LinearProgressIndicator(color: _green),
      ));
    }
    if (capsError != null || !canView) {
      return _StateMessage(
        icon: Icons.lock_outline,
        title: 'Push notifications unavailable',
        body: capsError ??
            'Your account does not have permission to view push notifications.',
        onRetry: _loadCapabilities,
      );
    }
    return LayoutBuilder(builder: (context, box) {
      final wide = box.maxWidth >= 1000;
      final diag = _diagnosticsCard();
      final compose = canSend ? _composeCard() : _noSendCard();
      final history = _historyCard();
      if (wide) {
        return SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              diag,
              const SizedBox(height: 16),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(flex: 5, child: compose),
                  const SizedBox(width: 20),
                  Expanded(flex: 4, child: history),
                ],
              ),
            ],
          ),
        );
      }
      return ListView(
        padding: const EdgeInsets.all(14),
        children: [diag, const SizedBox(height: 16), compose, const SizedBox(height: 16), history],
      );
    });
  }

  Widget _card({required Widget child}) => Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: const Color(0xFFFCFEFC),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: const Color(0xFFDCE8E0)),
        ),
        child: child,
      );

  Widget _heading(String text, {String? sub}) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(text,
              style: const TextStyle(
                  fontSize: 17, fontWeight: FontWeight.w700, color: _ink)),
          if (sub != null) ...[
            const SizedBox(height: 4),
            Text(sub, style: const TextStyle(fontSize: 13, color: _muted)),
          ],
        ],
      );

  Widget _diagnosticsCard() {
    final d = diagnostics;
    final totalReg = (d?['totalRegisteredDevices'] as num?)?.toInt() ?? 0;
    final eligible = (d?['eligibleDevices'] as num?)?.toInt() ?? 0;
    final reachable = (d?['uniqueCustomersWithEligibleDevice'] as num?)?.toInt() ?? 0;
    final stale = (d?['staleDevices'] as num?)?.toInt() ?? 0;
    final mismatch = (d?['tokenVersionMismatchDevices'] as num?)?.toInt() ?? 0;
    final inactive = (d?['inactiveOrRevokedDevices'] as num?)?.toInt() ?? 0;
    final fbReady = d?['firebaseReady'] == true;
    Widget stat(String label, String value) => Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: _surface,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: const Color(0xFFDCE8E0)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: const TextStyle(fontSize: 11, color: _muted)),
              const SizedBox(height: 2),
              Text(value,
                  style: const TextStyle(
                      fontSize: 15, fontWeight: FontWeight.w700, color: _ink)),
            ],
          ),
        );
    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: _heading(
                  'Device Registration & Diagnostics',
                  sub: d == null
                      ? 'Loading live customer FCM registration status...'
                      : 'Firebase Admin SDK: ${fbReady ? "Connected" : "Unavailable"}  |  Last registration: ${d['lastDeviceRegisteredAt'] != null ? _date(d['lastDeviceRegisteredAt']) : "None yet"}',
                ),
              ),
              IconButton(
                tooltip: 'Refresh diagnostics',
                onPressed: diagnosticsLoading ? null : _loadDiagnostics,
                icon: const Icon(Icons.refresh, color: _green),
              ),
            ],
          ),
          if (diagnosticsLoading)
            const Padding(
              padding: EdgeInsets.only(top: 10),
              child: LinearProgressIndicator(color: _green),
            )
          else if (d != null) ...[
            const SizedBox(height: 12),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                stat('Total Registered Devices', '$totalReg'),
                stat('Eligible Customer Devices', '$eligible'),
                stat('Reachable Customers', '$reachable'),
                stat('Stale (>60d)', '$stale'),
                stat('Session Mismatch', '$mismatch'),
                stat('Inactive / Revoked', '$inactive'),
              ],
            ),
            if (eligible == 0) ...[
              const SizedBox(height: 12),
              const _Banner(
                icon: Icons.info_outline,
                color: Color(0xFF9A6700),
                text: 'No eligible Customer Android devices are registered yet. '
                    'Devices register automatically once customers sign in on Android release 1.0.41+ and allow notifications.',
              ),
            ],
          ],
        ],
      ),
    );
  }

  Widget _noSendCard() => _card(
        child: _heading('View only',
            sub: 'Manual sending requires Head Office authority and the '
                'notifications.send permission.'),
      );

  Widget _composeCard() {
    final sendAllowed = deliveryEnabled && canSend;
    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _heading(manualOnly ? 'Manual Push Notification' : 'Compose push notification',
              sub: 'Choose an audience and confirm before sending.'),
          if (!deliveryEnabled) ...[
            const SizedBox(height: 14),
            _Banner(
              key: const Key('push-delivery-blocked'),
              icon: Icons.block,
              color: Color(0xFF8A5A0E),
              text: manualOnly
                  ? manualBlockReason ?? 'Manual sending is disabled until security and device checks pass.'
                  : 'Sending is blocked for this release. Push delivery has not '
                      'been enabled on the server, so campaigns cannot be queued. '
                      'You may still draft and preview the audience.',
            ),
          ],
          const SizedBox(height: 18),
          TextField(
            key: const Key('push-title'),
            controller: titleCtrl,
            enabled: !locked,
            maxLength: kPushTitleMax,
            decoration: _input('Title'),
          ),
          const SizedBox(height: 8),
          TextField(
            key: const Key('push-message'),
            controller: messageCtrl,
            enabled: !locked,
            maxLength: kPushMessageMax,
            minLines: 4,
            maxLines: 8,
            decoration: _input('Message'),
          ),
          const SizedBox(height: 12),
          const Text('Audience',
              style: TextStyle(fontWeight: FontWeight.w600, color: _ink)),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final k in const [
                'ALL_CUSTOMERS',
                'ACTIVE_CUSTOMERS',
                'SELECTED_CUSTOMERS'
              ])
                ChoiceChip(
                  key: Key('push-audience-$k'),
                  label: Text(_audienceLabel(k)),
                  selected: audienceKind == k,
                  selectedColor: _green.withValues(alpha: 0.16),
                  onSelected: locked ? null : (_) => _setAudience(k),
                ),
            ],
          ),
          if (audienceKind == 'SELECTED_CUSTOMERS') _customerPicker(),
          const SizedBox(height: 16),
          if (composeError != null)
            _Banner(
                key: const Key('push-compose-error'),
                icon: ambiguous ? Icons.help_outline : Icons.error_outline,
                color: const Color(0xFFA3302A),
                text: composeError!),
          if (composeNotice != null)
            _Banner(
                key: const Key('push-compose-notice'),
                icon: Icons.schedule,
                color: _greenDark,
                text: composeNotice!),
          if (previewCount != null && !ambiguous) ...[
            const SizedBox(height: 8),
            Text(
              key: const Key('push-preview-count'),
              previewEligibleDevices != null
                  ? 'Estimated recipients: $previewCount  |  Eligible registered devices: $previewEligibleDevices (${previewReachableCustomers ?? 0} reachable customers)'
                  : 'Estimated recipients: $previewCount',
              style: const TextStyle(
                  fontWeight: FontWeight.w700, color: _greenDark),
            ),
            const SizedBox(height: 10),
            _NotificationPreview(
                title: titleCtrl.text.trim(), message: messageCtrl.text.trim()),
          ],
          const SizedBox(height: 16),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              if (ambiguous)
                FilledButton.icon(
                  key: const Key('push-retry-same'),
                  style: FilledButton.styleFrom(backgroundColor: _green),
                  onPressed: submitting ? null : _submit,
                  icon: const Icon(Icons.replay),
                  label: Text(manualOnly ? 'Check original request' : 'Retry same request'),
                )
              else ...[
                OutlinedButton.icon(
                  key: const Key('push-preview'),
                  onPressed: locked || previewLoading ? null : _preview,
                  icon: const Icon(Icons.visibility_outlined),
                  label: Text(previewLoading ? 'Checking...' : 'Preview audience'),
                ),
                OutlinedButton.icon(
                  onPressed: locked ? null : _saveDraft,
                  icon: const Icon(Icons.save_outlined),
                  label: const Text('Save draft'),
                ),
                OutlinedButton.icon(
                  onPressed: locked ? null : _loadDraft,
                  icon: const Icon(Icons.drafts_outlined),
                  label: const Text('Load draft'),
                ),
                FilledButton.icon(
                  key: const Key('push-send'),
                  style: FilledButton.styleFrom(backgroundColor: _green),
                  onPressed: !sendAllowed || locked || previewLoading ||
                          (manualOnly ? _validate() != null : previewCount == null)
                      ? null
                      : _confirmAndSubmit,
                  icon: const Icon(Icons.send_outlined),
                  label: Text(submitting ? 'Submitting...' : manualOnly ? 'Send Notification' : 'Review and send'),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  Widget _customerPicker() {
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(children: [
            Expanded(
              child: TextField(
                key: const Key('push-customer-search'),
                controller: customerSearchCtrl,
                enabled: !locked,
                onSubmitted: (_) => _searchCustomers(),
                decoration: _input('Search name, email or phone',
                    icon: Icons.search),
              ),
            ),
            const SizedBox(width: 8),
            IconButton.filledTonal(
              tooltip: 'Search customers',
              onPressed: locked || customersLoading ? null : _searchCustomers,
              icon: const Icon(Icons.arrow_forward),
            ),
          ]),
          const SizedBox(height: 8),
          Text('${selected.length} selected',
              style: const TextStyle(fontSize: 12, color: _muted)),
          if (customersLoading)
            const Padding(
                padding: EdgeInsets.all(12),
                child: LinearProgressIndicator(color: _green)),
          if (customersError != null)
            Text(customersError!, style: const TextStyle(color: Colors.red)),
          if (!customersLoading && customers.isEmpty && customersError == null)
            const Padding(
              padding: EdgeInsets.all(12),
              child: Text('No customers found.',
                  style: TextStyle(color: _muted)),
            ),
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 280),
            child: ListView(
              shrinkWrap: true,
              children: [
                for (final c in customers)
                  CheckboxListTile(
                    key: Key('push-customer-${c['id']}'),
                    dense: true,
                    activeColor: _green,
                    value: selected.containsKey(c['id'].toString()),
                    onChanged:
                        locked ? null : (v) => _toggleCustomer(c, v == true),
                    title: Text('${c['fullName'] ?? 'Customer'}'),
                    subtitle: Text(
                        [c['email'], c['phone'], c['status']]
                            .where((v) => v != null && '$v'.isNotEmpty)
                            .join('  |  '),
                        style: const TextStyle(fontSize: 12)),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _historyCard() {
    final pages = (historyTotal / historyLimit).ceil().clamp(1, 1 << 30);
    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _heading(manualOnly ? 'Notification history' : 'Campaign history',
              sub: 'Accepted is Firebase acceptance; physical device delivery requires a registered device.'),
          const SizedBox(height: 14),
          TextField(
            key: const Key('push-history-search'),
            controller: historySearchCtrl,
            onSubmitted: (_) {
              historyPage = 1;
              _loadHistory();
            },
            decoration: _input('Search campaigns', icon: Icons.search),
          ),
          const SizedBox(height: 12),
          if (historyLoading)
            const LinearProgressIndicator(color: _green)
          else if (historyError != null)
            _StateMessage(
                icon: Icons.error_outline,
                title: 'Could not load history',
                body: historyError!,
                onRetry: _loadHistory)
          else if (campaigns.isEmpty)
            const Padding(
              padding: EdgeInsets.all(20),
              child: Text('No campaigns yet.',
                  textAlign: TextAlign.center, style: TextStyle(color: _muted)),
            )
          else
            for (final c in campaigns)
              ListTile(
                key: Key('push-campaign-${c['id']}'),
                contentPadding: EdgeInsets.zero,
                onTap: manualOnly ? null : () => _openDetail(c['id'].toString()),
                title: Text('${c['title'] ?? ''}',
                    maxLines: 1, overflow: TextOverflow.ellipsis),
                subtitle: Text(
                  manualOnly
                      ? '${_audienceLabel('${c['audience'] ?? ''}')}'
                        '  |  Queued: ${c['queuedCount'] ?? 0}'
                        '  |  Firebase Accepted: ${c['acceptedCount'] ?? 0}'
                        '  |  Delivered: ${c['deliveredCount'] ?? 0}'
                        '  |  Opened: ${c['openedCount'] ?? 0}'
                        '  |  Failed: ${c['failedCount'] ?? 0}'
                        '  |  Skipped: ${c['skippedCount'] ?? 0}'
                        '  |  ${_date(c['createdAt'])}'
                      : '${_audienceLabel('${(c['audience'] as Map?)?['kind'] ?? ''}')}'
                        '  |  ${c['recipientCount'] ?? 0} recipients'
                        '  |  ${c['senderName'] ?? ''}  |  ${_date(c['createdAt'])}',
                  style: const TextStyle(fontSize: 12),
                ),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (manualOnly && ((c['retryableCount'] as num?)?.toInt() ?? 0) > 0)
                      TextButton(
                        onPressed: () => _retryManual(c['id'].toString()),
                        child: const Text('Retry'),
                      ),
                    _StatePill('${c['status'] ?? 'UNKNOWN'}'),
                  ],
                ),
              ),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              IconButton(
                tooltip: 'Previous page',
                onPressed: historyPage > 1 && !historyLoading
                    ? () {
                        historyPage--;
                        _loadHistory();
                      }
                    : null,
                icon: const Icon(Icons.chevron_left),
              ),
              Text('Page $historyPage of $pages'),
              IconButton(
                tooltip: 'Next page',
                onPressed: historyPage < pages && !historyLoading
                    ? () {
                        historyPage++;
                        _loadHistory();
                      }
                    : null,
                icon: const Icon(Icons.chevron_right),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

InputDecoration _input(String label, {IconData? icon}) => InputDecoration(
      labelText: label,
      prefixIcon: icon == null ? null : Icon(icon),
      filled: true,
      fillColor: Colors.white.withValues(alpha: 0.7),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: _green, width: 1.6),
      ),
    );

String _audienceLabel(String kind) => switch (kind) {
      'ALL_CUSTOMERS' => 'All customers',
      'ACTIVE_CUSTOMERS' => 'Active customers',
      'SELECTED_CUSTOMERS' => 'Selected customers',
      _ => kind,
    };

String _date(dynamic v) {
  final d = DateTime.tryParse('${v ?? ''}');
  if (d == null) return '';
  final l = d.toLocal();
  String two(int n) => n.toString().padLeft(2, '0');
  return '${l.year}-${two(l.month)}-${two(l.day)} ${two(l.hour)}:${two(l.minute)}';
}

class _StatePill extends StatelessWidget {
  const _StatePill(this.state);
  final String state;

  @override
  Widget build(BuildContext context) {
    final color = switch (state) {
      'ACCEPTED' => _green,
      'FAILED' => const Color(0xFFA3302A),
      'SKIPPED' || 'UNKNOWN' => _muted,
      _ => const Color(0xFF8A5A0E),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(state,
          style: TextStyle(
              fontSize: 11, fontWeight: FontWeight.w700, color: color)),
    );
  }
}

class _Banner extends StatelessWidget {
  const _Banner(
      {super.key, required this.icon, required this.color, required this.text});
  final IconData icon;
  final Color color;
  final String text;

  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: color.withValues(alpha: 0.3)),
        ),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(icon, color: color, size: 20),
          const SizedBox(width: 10),
          Expanded(child: Text(text, style: TextStyle(color: color, height: 1.4))),
        ]),
      );
}

class _NotificationPreview extends StatelessWidget {
  const _NotificationPreview({required this.title, required this.message});
  final String title;
  final String message;

  @override
  Widget build(BuildContext context) => Container(
        key: const Key('push-visual-preview'),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: const Color(0xFF1C2B22),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(
            width: 34,
            height: 34,
            alignment: Alignment.center,
            decoration: BoxDecoration(
                color: _green, borderRadius: BorderRadius.circular(9)),
            child: const Text('SP',
                style: TextStyle(
                    color: Colors.white, fontWeight: FontWeight.w800)),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('ServicePay  |  now',
                  style: TextStyle(color: Color(0xFF9DB5A6), fontSize: 11)),
              const SizedBox(height: 3),
              Text(title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      color: Color(0xFFF1F7F3), fontWeight: FontWeight.w700)),
              const SizedBox(height: 2),
              Text(message,
                  maxLines: 4,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Color(0xFFCFDCD4), fontSize: 13)),
            ]),
          ),
        ]),
      );
}

class _StateMessage extends StatelessWidget {
  const _StateMessage(
      {required this.icon,
      required this.title,
      required this.body,
      required this.onRetry});
  final IconData icon;
  final String title;
  final String body;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(icon, size: 40, color: _muted),
            const SizedBox(height: 10),
            Text(title,
                style: const TextStyle(
                    fontWeight: FontWeight.w700, fontSize: 16, color: _ink)),
            const SizedBox(height: 6),
            Text(body,
                textAlign: TextAlign.center,
                style: const TextStyle(color: _muted)),
            const SizedBox(height: 12),
            OutlinedButton(onPressed: onRetry, child: const Text('Retry')),
          ]),
        ),
      );
}

class _CampaignDetailDialog extends StatefulWidget {
  const _CampaignDetailDialog({required this.api, required this.id});
  final AdminPushApi api;
  final String id;

  @override
  State<_CampaignDetailDialog> createState() => _CampaignDetailDialogState();
}

class _CampaignDetailDialogState extends State<_CampaignDetailDialog> {
  Map<String, dynamic>? data;
  String? error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => error = null);
    try {
      final r = await widget.api.campaign(widget.id);
      if (mounted) setState(() => data = r);
    } on AdminPushException catch (e) {
      if (mounted) setState(() => error = e.message);
    }
  }

  List<Widget> _stats(String label, dynamic list) {
    final rows = (list as List?)?.whereType<Map>().toList() ?? [];
    return [
      const SizedBox(height: 12),
      Text(label,
          style: const TextStyle(fontWeight: FontWeight.w700, color: _ink)),
      const SizedBox(height: 6),
      if (rows.isEmpty)
        const Text('No data.', style: TextStyle(color: _muted))
      else
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final r in rows)
            Chip(
              label: Text('${r['state']}: ${r['count']}'),
              backgroundColor: _green.withValues(alpha: 0.08),
            ),
        ]),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final c = Map<String, dynamic>.from((data?['campaign'] as Map?) ?? {});
    final stats = (data?['statistics'] as Map?) ?? {};
    final recipients = (data?['recipients'] as List?)?.whereType<Map>().toList() ?? [];
    return AlertDialog(
      title: Text(data == null ? 'Campaign' : '${c['title'] ?? ''}'),
      content: SizedBox(
        width: 520,
        child: error != null
            ? Text(error!, style: const TextStyle(color: Colors.red))
            : data == null
                ? const LinearProgressIndicator(color: _green)
                : SingleChildScrollView(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text('${c['message'] ?? ''}'),
                        const SizedBox(height: 10),
                        Wrap(spacing: 8, runSpacing: 6, children: [
                          _StatePill('${c['status'] ?? 'UNKNOWN'}'),
                          Text(
                              '${c['recipientCount'] ?? 0} recipients  |  '
                              '${_audienceLabel('${(c['audience'] as Map?)?['kind'] ?? ''}')}  |  '
                              '${c['senderName'] ?? ''}  |  ${_date(c['createdAt'])}',
                              style: const TextStyle(fontSize: 12, color: _muted)),
                        ]),
                        ..._stats('Notification records', stats['notifications']),
                        ..._stats('Provider hand-off', stats['provider']),
                        const SizedBox(height: 10),
                        const Text(
                          'Provider ACCEPTED means the push service took the '
                          'message. Delivery to devices is not measurable.',
                          style: TextStyle(fontSize: 12, color: _muted),
                        ),
                        if (recipients.isNotEmpty) ...[
                          const SizedBox(height: 12),
                          const Text('Recipients',
                              style: TextStyle(
                                  fontWeight: FontWeight.w700, color: _ink)),
                          for (final r in recipients.take(50))
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 3),
                              child: Row(children: [
                                Expanded(
                                    child: Text('${r['userId']}',
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(fontSize: 12))),
                                _StatePill('${r['state'] ?? 'UNKNOWN'}'),
                              ]),
                            ),
                          if (recipients.length > 50)
                            Text('and ${recipients.length - 50} more',
                                style: const TextStyle(color: _muted)),
                        ],
                      ],
                    ),
                  ),
      ),
      actions: [
        if (error != null)
          TextButton(onPressed: _load, child: const Text('Retry')),
        TextButton(
            onPressed: () => Navigator.pop(context), child: const Text('Close')),
      ],
    );
  }
}
