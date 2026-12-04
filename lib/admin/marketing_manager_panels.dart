import 'package:flutter/material.dart';

import 'marketing_api.dart';
import 'marketing_management_screen.dart';
import 'marketing_manager_records.dart';
import 'marketing_manager_shared.dart';

class MarketingOverviewPanel extends StatelessWidget {
  const MarketingOverviewPanel(
      {super.key, required this.workspace, required this.onOpen});
  final Map<String, dynamic> workspace;
  final ValueChanged<String> onOpen;

  @override
  Widget build(BuildContext context) {
    final summary = mmMap(workspace['summary']);
    final ai = mmMap(workspace['ai']);
    final limits = (workspace['limitations'] is List)
        ? (workspace['limitations'] as List).map((e) => '$e').toList()
        : <String>[];
    final stats = <(String, String, String)>[
      ('Content records', '${mmInt(summary['content'])}', 'content'),
      ('Awaiting review', '${mmInt(summary['pendingReviews'])}', 'approvals'),
      ('Consent leads', '${mmInt(summary['leads'])}', 'leads'),
      ('Referral plans', '${mmInt(summary['referralPlans'])}', 'referrals'),
    ];
    return ListView(
        padding: const EdgeInsets.fromLTRB(16, 18, 16, 32),
        children: [
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
                color: MmColors.forest,
                borderRadius: BorderRadius.circular(16)),
            child: const Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('HEAD OFFICE · MARKETING',
                      style: TextStyle(
                          color: MmColors.green,
                          fontSize: 11,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 2)),
                  SizedBox(height: 10),
                  Text('Drafts move only when a person approves them.',
                      style: TextStyle(
                          color: Colors.white,
                          fontSize: 22,
                          height: 1.2,
                          fontWeight: FontWeight.w800)),
                  SizedBox(height: 8),
                  Text(
                      'This workspace writes drafts, plans and consent records. It cannot publish, send messages, spend money or move funds.',
                      style: TextStyle(color: Color(0xffbfe3d5), height: 1.45)),
                ]),
          ),
          const SizedBox(height: 14),
          LayoutBuilder(builder: (context, c) {
            final w = c.maxWidth < 520
                ? (c.maxWidth - 10) / 2
                : (c.maxWidth - 30) / 4;
            return Wrap(spacing: 10, runSpacing: 10, children: [
              for (final s in stats)
                SizedBox(
                  width: w,
                  child: Material(
                    color: MmColors.card,
                    borderRadius: BorderRadius.circular(14),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(14),
                      onTap: () => onOpen(s.$3),
                      child: Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: MmColors.line)),
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(s.$2,
                                  style: const TextStyle(
                                      fontSize: 26,
                                      fontWeight: FontWeight.w800,
                                      color: MmColors.forest)),
                              Text(s.$1,
                                  maxLines: 2,
                                  style: const TextStyle(
                                      color: MmColors.muted, fontSize: 12)),
                            ]),
                      ),
                    ),
                  ),
                ),
            ]);
          }),
          const SizedBox(height: 14),
          MmPanel(
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('AI drafting',
                  style: TextStyle(
                      fontWeight: FontWeight.w800, color: MmColors.ink)),
              const SizedBox(height: 8),
              Wrap(spacing: 8, runSpacing: 6, children: [
                MmStatus(
                    ai['configured'] == true ? 'CONFIGURED' : 'NOT_CONNECTED'),
                MmStatus(ai['enabled'] == true ? 'APPROVED' : 'DISABLED'),
                Text(
                    '${mmInt(ai['usedToday'])} of ${mmInt(ai['dailyLimit'])} used today',
                    style:
                        const TextStyle(color: MmColors.muted, fontSize: 12)),
              ]),
            ]),
          ),
          const SizedBox(height: 14),
          const MmPanel(
            child: Text(
                'Initial budget planning range: ₦100,000–₦300,000. This is not an approved budget or permission to spend. Campaign proposals require human approval; no advertising funds or customer wallets are connected.'),
          ),
          const SizedBox(height: 14),
          MarketingIntegrationsPanel(workspace: workspace),
          if (limits.isNotEmpty) ...[
            const SizedBox(height: 14),
            MmPanel(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Known limits',
                        style: TextStyle(
                            fontWeight: FontWeight.w800, color: MmColors.ink)),
                    const SizedBox(height: 8),
                    for (final l in limits)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Padding(
                                  padding: EdgeInsets.only(top: 6, right: 8),
                                  child: Icon(Icons.circle,
                                      size: 6, color: MmColors.forest)),
                              Expanded(
                                  child: Text(l,
                                      style: const TextStyle(height: 1.4))),
                            ]),
                      ),
                  ]),
            ),
          ],
        ]);
  }
}

class MarketingIntegrationsPanel extends StatelessWidget {
  const MarketingIntegrationsPanel({super.key, required this.workspace});
  final Map<String, dynamic> workspace;
  @override
  Widget build(BuildContext context) {
    final items = mmMaps(workspace['integrations']);
    return MmPanel(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('Connections',
            style: TextStyle(fontWeight: FontWeight.w800, color: MmColors.ink)),
        const SizedBox(height: 4),
        const Text('Reported by the server. Nothing here posts or spends.',
            style: TextStyle(color: MmColors.muted, fontSize: 12)),
        const ExpansionTile(
          tilePadding: EdgeInsets.zero,
          title: Text('Official integration setup'),
          children: [
            Padding(
              padding: EdgeInsets.only(bottom: 12),
              child: Text(
                  'Facebook / Instagram: an authorized Meta business account, approved app permissions and server-side OAuth integration are required. Never enter social passwords here.\n\n'
                  'WhatsApp: an approved WhatsApp Business API sender and server-side integration are required. Record consent before outreach, and respect opt-outs. This workspace does not send messages.\n\n'
                  'Video: no rendering service is connected. Video Studio stores scripts and production briefs only.\n\n'
                  'Connections and credentials must be configured separately by an authorized administrator. Human approval is required before publication, messaging or advertising spend.'),
            ),
          ],
        ),
        const SizedBox(height: 8),
        if (items.isEmpty)
          const Text('No connections reported.',
              style: TextStyle(color: MmColors.muted)),
        for (final i in items)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(mmText(i['name'], 'Connection'),
                          style: const TextStyle(fontWeight: FontWeight.w700)),
                      if (mmText(i['detail']).isNotEmpty)
                        Text(mmText(i['detail']),
                            style: const TextStyle(
                                color: MmColors.muted, fontSize: 12)),
                    ]),
              ),
              const SizedBox(width: 8),
              MmStatus(mmText(i['status'], 'NOT_CONNECTED')),
            ]),
          ),
      ]),
    );
  }
}

class MarketingGeneratePanel extends StatefulWidget {
  const MarketingGeneratePanel({
    super.key,
    required this.api,
    required this.workspace,
    required this.onAuthFailure,
    required this.onGenerated,
  });
  final MarketingApi api;
  final Map<String, dynamic> workspace;
  final VoidCallback onAuthFailure;
  final VoidCallback onGenerated;
  @override
  State<MarketingGeneratePanel> createState() => _MarketingGeneratePanelState();
}

class _MarketingGeneratePanelState extends State<MarketingGeneratePanel> {
  final _prompt = TextEditingController();
  final _campaign = TextEditingController();
  String _category = 'content';
  String _language = 'English';
  bool _busy = false;
  String? _error;
  String? _pendingKey; // retained after ambiguous failures only
  Map<String, dynamic>? _result;

  @override
  void dispose() {
    _prompt.dispose();
    _campaign.dispose();
    super.dispose();
  }

  String? get _blocked {
    final ai = mmMap(widget.workspace['ai']);
    final facts = mmText(mmMap(widget.workspace['settings'])['approvedFacts']);
    if (ai['configured'] != true) {
      return 'The AI provider is not configured on the server. Drafts can still be written by hand in Content Studio.';
    }
    if (mmInt(ai['dailyLimit']) <= 0) {
      return 'AI drafting is disabled because the daily limit is 0. Separate owner approval is required before changing this limit or making a live provider request. Manual drafts remain available in Content Studio.';
    }
    if (ai['enabled'] != true) return 'AI drafting is disabled by the server.';
    if (facts.isEmpty) {
      return 'Add approved product facts in Settings before generating.';
    }
    if (mmInt(ai['usedToday']) >= mmInt(ai['dailyLimit'])) {
      return 'Today\'s AI limit has been reached.';
    }
    return null;
  }

  Future<void> _generate() async {
    if (_busy) return;
    if (_prompt.text.trim().length < 5) {
      setState(() => _error = 'Describe what to draft.');
      return;
    }
    final key = _pendingKey ?? mmIdempotencyKey('gen');
    setState(() {
      _busy = true;
      _error = null;
      _pendingKey = key;
    });
    try {
      final record = await widget.api.managerGenerate({
        'prompt': _prompt.text.trim(),
        'category': _category,
        'language': _language,
        if (_campaign.text.trim().isNotEmpty)
          'campaignId': _campaign.text.trim(),
      }, idempotencyKey: key);
      if (!mounted) return;
      setState(() {
        _busy = false;
        _pendingKey = null;
        _result = record;
      });
      widget.onGenerated();
    } catch (e) {
      if (!mounted) return;
      if (mmIsAuthFailure(e)) return widget.onAuthFailure();
      setState(() {
        _busy = false;
        if (!mmIsAmbiguous(e)) _pendingKey = null;
        _error = mmSafeError(e);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final blocked = _blocked;
    final locked = _busy || _pendingKey != null;
    final data = mmMap(_result?['data']);
    return ListView(
        padding: const EdgeInsets.fromLTRB(16, 18, 16, 32),
        children: [
          const MmHeading('AI Marketing Manager',
              'Drafts are written from your approved facts and saved as DRAFT. A person reviews every word.'),
          const SizedBox(height: 14),
          if (blocked != null) ...[
            MmNotice(blocked, error: true),
            const SizedBox(height: 12)
          ],
          MmPanel(
            child: Column(children: [
              TextField(
                controller: _prompt,
                readOnly: locked,
                maxLines: 4,
                decoration: const InputDecoration(
                    labelText: 'What should be drafted?',
                    hintText:
                        'Example: Short post on paying electricity bills in Kano',
                    border: OutlineInputBorder()),
              ),
              const SizedBox(height: 12),
              Wrap(spacing: 10, runSpacing: 10, children: [
                SizedBox(
                  width: 180,
                  child: DropdownButtonFormField<String>(
                    value: _category,
                    isExpanded: true,
                    decoration: const InputDecoration(
                        labelText: 'Format', border: OutlineInputBorder()),
                    items: const [
                      DropdownMenuItem(
                          value: 'content', child: Text('Article / copy')),
                      DropdownMenuItem(
                          value: 'poster', child: Text('Poster text')),
                      DropdownMenuItem(
                          value: 'video', child: Text('Video script')),
                      DropdownMenuItem(
                          value: 'social', child: Text('Social post')),
                    ],
                    onChanged:
                        locked ? null : (v) => setState(() => _category = v!),
                  ),
                ),
                SizedBox(
                  width: 150,
                  child: DropdownButtonFormField<String>(
                    value: _language,
                    isExpanded: true,
                    decoration: const InputDecoration(
                        labelText: 'Language', border: OutlineInputBorder()),
                    items: const [
                      DropdownMenuItem(
                          value: 'English', child: Text('English')),
                      DropdownMenuItem(value: 'Hausa', child: Text('Hausa')),
                    ],
                    onChanged:
                        locked ? null : (v) => setState(() => _language = v!),
                  ),
                ),
                SizedBox(
                  width: 200,
                  child: TextField(
                    controller: _campaign,
                    readOnly: locked,
                    decoration: const InputDecoration(
                        labelText: 'Campaign ID (optional)',
                        border: OutlineInputBorder()),
                  ),
                ),
              ]),
              const SizedBox(height: 14),
              if (_error != null) ...[
                MmNotice(_error!, error: true),
                const SizedBox(height: 10)
              ],
              if (_pendingKey != null && !_busy) ...[
                const MmNotice(
                    'The last request may have completed. Retrying reuses the same request key, so no duplicate draft is created.'),
                const SizedBox(height: 10),
              ],
              Wrap(
                  spacing: 10,
                  runSpacing: 8,
                  alignment: WrapAlignment.end,
                  children: [
                    if (_pendingKey != null && !_busy)
                      TextButton(
                          onPressed: () => setState(() {
                                _pendingKey = null;
                                _error = null;
                              }),
                          child: const Text('Start a new request')),
                    FilledButton.icon(
                      style: mmPrimary(),
                      onPressed: blocked != null || _busy ? null : _generate,
                      icon: const Icon(Icons.edit_note, size: 18),
                      label: Text(_busy
                          ? 'Drafting, up to 90 seconds...'
                          : _pendingKey != null
                              ? 'Retry same request'
                              : 'Generate draft'),
                    ),
                  ]),
            ]),
          ),
          if (_result != null) ...[
            const SizedBox(height: 14),
            MmPanel(
              color: MmColors.greenSoft,
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(spacing: 8, children: [
                      const Text('Saved draft',
                          style: TextStyle(
                              fontWeight: FontWeight.w800,
                              color: MmColors.forest)),
                      MmStatus(mmText(_result!['status'], 'DRAFT')),
                    ]),
                    const SizedBox(height: 8),
                    Text(mmText(_result!['title'], 'Untitled'),
                        style: const TextStyle(
                            fontWeight: FontWeight.w800, fontSize: 16)),
                    if (mmText(data['headline']).isNotEmpty)
                      Text(mmText(data['headline'])),
                    const SizedBox(height: 6),
                    SelectableText(mmText(_result!['description']),
                        style: const TextStyle(height: 1.5)),
                    const SizedBox(height: 6),
                    const Text('Edit and submit it from the matching studio.',
                        style: TextStyle(color: MmColors.muted, fontSize: 12)),
                  ]),
            ),
          ],
        ]);
  }
}

class MarketingSettingsPanel extends StatefulWidget {
  const MarketingSettingsPanel({
    super.key,
    required this.api,
    required this.workspace,
    required this.onAuthFailure,
    required this.onSaved,
  });
  final MarketingApi api;
  final Map<String, dynamic> workspace;
  final VoidCallback onAuthFailure;
  final VoidCallback onSaved;
  @override
  State<MarketingSettingsPanel> createState() => _MarketingSettingsPanelState();
}

class _MarketingSettingsPanelState extends State<MarketingSettingsPanel> {
  late final Map<String, dynamic> _settings =
      mmMap(widget.workspace['settings']);
  late final _facts =
      TextEditingController(text: mmText(_settings['approvedFacts']));
  late final _limit =
      TextEditingController(text: '${mmInt(_settings['dailyLimit'])}');
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _facts.dispose();
    _limit.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final limit = int.tryParse(_limit.text.trim());
    if (limit == null || limit < 0 || limit > 100) {
      setState(
          () => _error = 'Daily limit must be a whole number from 0 to 100.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.api.managerUpdateSettings({
        'revision': mmInt(_settings['revision']),
        'approvedFacts': _facts.text.trim(),
        'dailyLimit': limit,
      });
      if (!mounted) return;
      ScaffoldMessenger.maybeOf(context)
          ?.showSnackBar(const SnackBar(content: Text('Settings saved.')));
      widget.onSaved();
    } catch (e) {
      if (!mounted) return;
      if (mmIsAuthFailure(e)) return widget.onAuthFailure();
      setState(() {
        _busy = false;
        _error = mmSafeError(e);
      });
    }
  }

  @override
  Widget build(BuildContext context) => ListView(
        padding: const EdgeInsets.fromLTRB(16, 18, 16, 32),
        children: [
          MmHeading('Settings',
              'Approved facts ground every AI draft. Revision ${mmInt(_settings['revision'])}.'),
          const SizedBox(height: 14),
          MmPanel(
            child: Column(children: [
              TextField(
                controller: _facts,
                enabled: !_busy,
                maxLines: 8,
                decoration: const InputDecoration(
                    labelText: 'Approved product facts',
                    hintText:
                        'Fees, service names, coverage. Only verified statements.',
                    border: OutlineInputBorder()),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _limit,
                enabled: !_busy,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                    labelText: 'Daily AI draft limit (0 disables, max 100)',
                    border: OutlineInputBorder()),
              ),
              const SizedBox(height: 12),
              if (_error != null) ...[
                MmNotice(_error!, error: true),
                const SizedBox(height: 10)
              ],
              Align(
                alignment: Alignment.centerRight,
                child: FilledButton(
                    style: mmPrimary(),
                    onPressed: _busy ? null : _save,
                    child: Text(_busy ? 'Saving...' : 'Save settings')),
              ),
            ]),
          ),
          const SizedBox(height: 14),
          MmPanel(
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('Team, targets and department settings',
                  style: TextStyle(fontWeight: FontWeight.w800)),
              const SizedBox(height: 6),
              const Text('Managed in the existing Marketing Management screen.',
                  style: TextStyle(color: MmColors.muted)),
              const SizedBox(height: 10),
              OutlinedButton.icon(
                onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                        builder: (_) =>
                            MarketingManagementScreen(api: widget.api))),
                icon: const Icon(Icons.groups_2_outlined, size: 18),
                label: const Text('Open Marketing Management'),
              ),
            ]),
          ),
        ],
      );
}

class MarketingApprovalCenter extends StatefulWidget {
  const MarketingApprovalCenter(
      {super.key,
      required this.api,
      required this.actorId,
      this.canOwnerOverride = false,
      required this.onAuthFailure});
  final MarketingApi api;
  final String actorId;
  final bool canOwnerOverride;
  final VoidCallback onAuthFailure;
  @override
  State<MarketingApprovalCenter> createState() =>
      _MarketingApprovalCenterState();
}

class _MarketingApprovalCenterState extends State<MarketingApprovalCenter> {
  String _kind = 'content';
  @override
  Widget build(BuildContext context) => Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
          child: SegmentedButton<String>(
            segments: const [
              ButtonSegment(value: 'content', label: Text('Content')),
              ButtonSegment(value: 'referral', label: Text('Referral plans')),
            ],
            selected: {_kind},
            onSelectionChanged: (s) => setState(() => _kind = s.first),
          ),
        ),
        Expanded(
          child: MarketingRecordsModule(
            key: ValueKey('approvals-$_kind'),
            api: widget.api,
            kind: _kind,
            status: 'SUBMITTED',
            allowCreate: false,
            actorId: widget.actorId,
            canOwnerOverride: widget.canOwnerOverride,
            onAuthFailure: widget.onAuthFailure,
            title: 'Approval Center',
            subtitle:
                'Submitted items awaiting an independent reviewer. A reason is recorded with every decision.',
          ),
        ),
      ]);
}
