import 'package:flutter/material.dart';

import 'admin_permissions.dart';
import 'marketing_api.dart';
import 'marketing_department_screen.dart';
import 'marketing_manager_panels.dart';
import 'marketing_manager_records.dart';
import 'marketing_manager_shared.dart';
import 'marketing_performance_screen.dart';
import 'marketing_poster_designer.dart';

/// Navigation is not an access grant; the backend enforces admin-only access
/// on every /manager request.
bool canAccessMarketingHubNavigation(String role) =>
    AdminAccess(role: role, permissions: const <String>{}).isHeadOffice;

const marketingHubModules = <(String, String, IconData)>[
  ('overview', 'Overview', Icons.space_dashboard_outlined),
  ('ai', 'AI Marketing Manager', Icons.edit_note),
  ('content', 'Content Studio', Icons.article_outlined),
  ('poster', 'Poster Designer', Icons.crop_portrait_outlined),
  ('video', 'Video Studio', Icons.movie_creation_outlined),
  ('campaigns', 'Campaign Manager', Icons.flag_outlined),
  ('social', 'Social Media Manager', Icons.forum_outlined),
  ('leads', 'WhatsApp Leads', Icons.contact_phone_outlined),
  ('referrals', 'Referral Marketing', Icons.share_outlined),
  ('calendar', 'Marketing Calendar', Icons.calendar_month_outlined),
  ('analytics', 'Analytics', Icons.insights_outlined),
  ('performance', 'Performance & Reports', Icons.assessment_outlined),
  ('approvals', 'Approval Center', Icons.fact_check_outlined),
  ('settings', 'Settings', Icons.tune_outlined),
  ('audit', 'Audit Trail', Icons.history_outlined),
];

class MarketingHubScreen extends StatefulWidget {
  const MarketingHubScreen({super.key, required this.role, this.api});
  final String role;
  final MarketingApi? api;
  @override
  State<MarketingHubScreen> createState() => _MarketingHubScreenState();
}

class _MarketingHubScreenState extends State<MarketingHubScreen> {
  late final MarketingApi _api = widget.api ?? MarketingApi();
  String _module = 'overview';
  Map<String, dynamic>? _workspace;
  bool _loading = true;
  bool _denied = false;
  String? _error;
  int _token = 0;
  int _generation = 0; // bumps to rebuild children after writes

  @override
  void initState() {
    super.initState();
    if (canAccessMarketingHubNavigation(widget.role)) {
      _load();
    } else {
      _loading = false;
    }
  }

  @override
  void dispose() {
    _token++;
    if (widget.api == null) _api.close();
    super.dispose();
  }

  void _authFailure() {
    if (!mounted) return;
    setState(() {
      _token++;
      _workspace = null;
      _denied = true;
      _loading = false;
      _error = null;
    });
  }

  Future<void> _load() async {
    final token = ++_token;
    setState(() {
      _loading = _workspace == null;
      _error = null;
      _denied = false;
    });
    try {
      final ws = await _api.managerWorkspace();
      if (!mounted || token != _token) return;
      setState(() {
        _workspace = ws;
        _loading = false;
      });
    } catch (e) {
      if (!mounted || token != _token) return;
      if (mmIsAuthFailure(e)) return _authFailure();
      setState(() {
        _loading = false;
        _error = mmSafeError(e);
      });
    }
  }

  void _select(String id) {
    if (id == _module) return;
    setState(() => _module = id);
  }

  void _afterWrite() {
    _generation++;
    _load();
  }

  @override
  Widget build(BuildContext context) {
    if (!canAccessMarketingHubNavigation(widget.role)) {
      return const Center(child: Text('Administrator access required.'));
    }
    return Material(
      color: MmColors.paper,
      child: LayoutBuilder(builder: (context, c) {
        final wide = c.maxWidth >= 900;
        final body = _body();
        if (wide) {
          return Row(children: [_rail(), Expanded(child: body)]);
        }
        return Column(children: [_mobileBar(), Expanded(child: body)]);
      }),
    );
  }

  Widget _brand({bool compact = false}) => Row(children: [
        Container(
          width: 34,
          height: 34,
          alignment: Alignment.center,
          decoration: BoxDecoration(
              color: MmColors.green, borderRadius: BorderRadius.circular(9)),
          child: Image.asset('assets/image/servicepay_logo.png',
              width: 28, height: 28, semanticLabel: 'ServicePay'),
        ),
        const SizedBox(width: 10),
        const Expanded(
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Marketing & AI Manager',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w800,
                    fontSize: 15)),
            Text('Human approval required',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: Color(0xff9fcdbc), fontSize: 11)),
          ]),
        ),
        if (compact)
          IconButton(
              tooltip: 'Refresh workspace',
              onPressed: _loading ? null : _load,
              icon: const Icon(Icons.refresh, color: Colors.white)),
      ]);

  Widget _rail() => Container(
        width: 248,
        color: MmColors.forest,
        child: Column(children: [
          Padding(
              padding: const EdgeInsets.fromLTRB(16, 20, 12, 18),
              child: _brand()),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              children: [
                for (final m in marketingHubModules)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 2),
                    child: Material(
                      color: _module == m.$1
                          ? MmColors.forestDeep
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(10),
                      child: ListTile(
                        dense: true,
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10)),
                        leading: Icon(m.$3,
                            size: 19,
                            color: _module == m.$1
                                ? MmColors.green
                                : const Color(0xff9fcdbc)),
                        title: Text(m.$2,
                            style: TextStyle(
                                color: _module == m.$1
                                    ? Colors.white
                                    : const Color(0xffd3e8df),
                                fontWeight: _module == m.$1
                                    ? FontWeight.w800
                                    : FontWeight.w500)),
                        onTap: () => _select(m.$1),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(14),
            child: TextButton.icon(
              onPressed: _loading ? null : _load,
              icon: const Icon(Icons.refresh, color: MmColors.green, size: 18),
              label: const Text('Refresh workspace',
                  style: TextStyle(color: MmColors.green)),
            ),
          ),
        ]),
      );

  Widget _mobileBar() => Container(
        color: MmColors.forest,
        padding: const EdgeInsets.fromLTRB(14, 10, 6, 10),
        child: Column(children: [
          _brand(compact: true),
          const SizedBox(height: 10),
          SizedBox(
            height: 38,
            child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(children: [
                  for (final m in marketingHubModules)
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: ChoiceChip(
                        label: Text(m.$2),
                        selected: _module == m.$1,
                        showCheckmark: false,
                        selectedColor: MmColors.green,
                        backgroundColor: MmColors.forestDeep,
                        side: BorderSide.none,
                        labelStyle: TextStyle(
                            color: _module == m.$1
                                ? MmColors.forest
                                : Colors.white,
                            fontWeight: FontWeight.w700),
                        onSelected: (_) => _select(m.$1),
                      ),
                    ),
                ])),
          ),
          const SizedBox(height: 4),
          const Align(
            alignment: Alignment.centerLeft,
            child: Text('Swipe to see all marketing tools',
                style: TextStyle(color: Colors.white, fontSize: 12)),
          ),
        ]),
      );

  Widget _body() {
    if (_denied) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Icon(Icons.lock_outline, color: MmColors.forest, size: 36),
            const SizedBox(height: 10),
            const Text('Access to the marketing workspace was refused.',
                textAlign: TextAlign.center,
                style: TextStyle(
                    fontWeight: FontWeight.w800, color: MmColors.ink)),
            const SizedBox(height: 6),
            const Text(
                'Marketing records were cleared from this screen. Sign in again with an administrator account.',
                textAlign: TextAlign.center,
                style: TextStyle(color: MmColors.muted)),
            const SizedBox(height: 12),
            OutlinedButton(onPressed: _load, child: const Text('Check again')),
          ]),
        ),
      );
    }
    if (_loading) {
      return const Padding(
          padding: EdgeInsets.all(16), child: MmSkeleton(rows: 5));
    }
    if (_error != null || _workspace == null) {
      return Padding(
        padding: const EdgeInsets.all(16),
        child: MmNotice(_error ?? 'Workspace unavailable.',
            error: true,
            action: OutlinedButton(
                onPressed: _load, child: const Text('Try again'))),
      );
    }
    final ws = _workspace!;
    final actor = mmText(ws['actorId']);
    MarketingRecordsModule records(String kind, String title, String subtitle,
            {String category = '',
            bool calendar = false,
            String label = 'New draft'}) =>
        MarketingRecordsModule(
          key: ValueKey('$_module-$kind-$category-$_generation'),
          api: _api,
          kind: kind,
          category: category,
          title: title,
          subtitle: subtitle,
          actorId: actor,
          calendar: calendar,
          createLabel: label,
          onAuthFailure: _authFailure,
          onChanged: _load,
        );
    Widget department(String section) => MarketingDepartmentScreen(
          key: ValueKey('dept-$section'),
          permissions: const {'marketing.view'},
          isHeadOffice: true,
          api: _api,
          initialSection: section,
        );
    return switch (_module) {
      'ai' => MarketingGeneratePanel(
          key: ValueKey('ai-$_generation'),
          api: _api,
          workspace: ws,
          onAuthFailure: _authFailure,
          onGenerated: _load),
      'content' => records('content', 'Content Studio',
          'Articles and copy. Save, edit, then submit for independent review.',
          category: 'content'),
      'poster' => MarketingPosterDesigner(
          key: ValueKey('poster-designer-$_generation'),
          api: _api,
          actorId: actor,
          onAuthFailure: _authFailure,
          onChanged: _load),
      'video' => records('content', 'Video Studio',
          'Scripts and production briefs for a human crew. No video is rendered.',
          category: 'video', label: 'New brief'),
      'social' => Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
            child: MarketingIntegrationsPanel(workspace: ws),
          ),
          Expanded(
            child: records('content', 'Social Media Manager',
                'Social drafts are posted by a person after approval.',
                category: 'social', label: 'New post'),
          ),
        ]),
      'leads' => records('lead', 'WhatsApp Leads',
          'Consent register only. Nothing here sends WhatsApp messages.',
          label: 'New lead'),
      'referrals' => records('referral', 'Referral Marketing',
          'Planning only. No rewards, payouts or wallet credits.',
          label: 'New plan'),
      'calendar' => records('content', 'Marketing Calendar',
          'Content records with their scheduled times.',
          calendar: true, label: 'Schedule content'),
      'approvals' => MarketingApprovalCenter(
          key: ValueKey('approvals-$_generation'),
          api: _api,
          actorId: actor,
          canOwnerOverride:
              mmMap(ws['capabilities'])['ownerOverrideApproval'] == true,
          onAuthFailure: _authFailure),
      'settings' => MarketingSettingsPanel(
          key: ValueKey('settings-${mmInt(mmMap(ws['settings'])['revision'])}'),
          api: _api,
          workspace: ws,
          onAuthFailure: _authFailure,
          onSaved: _afterWrite),
      'campaigns' => department('campaign'),
      'analytics' => department('overview'),
      'performance' => MarketingPerformanceScreen(
          key: const ValueKey('marketing-performance'),
          api: _api,
          initialView: 'department'),
      'audit' => department('audit'),
      _ => MarketingOverviewPanel(workspace: ws, onOpen: _select),
    };
  }
}
