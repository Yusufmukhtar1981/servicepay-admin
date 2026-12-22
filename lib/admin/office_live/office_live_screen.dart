import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../admin_session_gate.dart';
import '../login_screen.dart';
import 'office_live_api.dart';
import 'office_live_fullscreen_stub.dart'
    if (dart.library.html) 'office_live_fullscreen_web.dart' as fullscreen;
import 'office_live_widgets.dart';

const String officeLiveRouteName = '/office-live';

bool isOfficeLivePath(String path) =>
    path == officeLiveRouteName || path == '$officeLiveRouteName/';

/// Route entry. Deliberately NOT wrapped in AdminSessionGate: a scoped display
/// token alone must be enough to reload the office screen. With no credential
/// at all, the existing Admin login is shown.
class OfficeLiveEntry extends StatefulWidget {
  const OfficeLiveEntry({super.key, this.store, this.apiFactory});
  final OfficeLiveSessionStore? store;
  final OfficeLiveApi Function()? apiFactory;

  @override
  State<OfficeLiveEntry> createState() => _OfficeLiveEntryState();
}

class _OfficeLiveEntryState extends State<OfficeLiveEntry> {
  late final OfficeLiveSessionStore _store =
      widget.store ?? OfficeLiveSessionStore();
  late final Future<OfficeLiveCredential?> _cred = _store.load();

  @override
  Widget build(BuildContext context) => FutureBuilder<OfficeLiveCredential?>(
        future: _cred,
        builder: (context, s) {
          if (s.connectionState != ConnectionState.done) {
            return const _OfficeLiveLoadingScaffold();
          }
          final OfficeLiveCredential? c = s.data;
          if (c == null) {
            return AdminLoginScreen(
                afterSignIn: (_) => OfficeLiveEntry(
                    store: widget.store, apiFactory: widget.apiFactory));
          }
          return OfficeLiveScreen(
            scoped: c.scoped,
            api: widget.apiFactory?.call() ?? OfficeLiveApi(store: _store),
          );
        },
      );
}

class _OfficeLiveLoadingScaffold extends StatelessWidget {
  const _OfficeLiveLoadingScaffold();
  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: OL.bg,
        body: Center(
          child: Semantics(
            label: 'Loading office live dashboard',
            container: true,
            child: SizedBox(
                width: 28,
                height: 28,
                child: CircularProgressIndicator(color: OL.green)),
          ),
        ),
      );
}

enum _Gate { none, expired, denied }

class OfficeLiveScreen extends StatefulWidget {
  const OfficeLiveScreen({
    super.key,
    required this.api,
    required this.scoped,
    this.pollInterval = const Duration(seconds: 25),
    this.clockInterval = const Duration(seconds: 1),
    this.now = DateTime.now,
    this.onSignIn,
    this.onBackToAdmin,
    this.entryBuilder,
  });

  final OfficeLiveApi api;
  final bool scoped;
  final Duration pollInterval;
  final Duration clockInterval;
  final DateTime Function() now;
  final VoidCallback? onSignIn;
  final VoidCallback? onBackToAdmin;

  /// Builds the fresh office entry mounted after display mode starts.
  final WidgetBuilder? entryBuilder;

  @override
  State<OfficeLiveScreen> createState() => _OfficeLiveScreenState();
}

class _OfficeLiveScreenState extends State<OfficeLiveScreen>
    with WidgetsBindingObserver {
  OfficeLiveSnapshot? _snap;
  bool _loading = true;
  bool _stale = false;
  bool _inFlight = false;
  bool _paused = false;
  bool _kiosk = false;
  bool _starting = false;
  _Gate _gate = _Gate.none;
  DateTime? _lastSuccess;
  String _period = 'hourly';
  Timer? _poll;
  Timer? _clock;
  StreamSubscription<bool>? _fsSub;
  final FocusNode _focus = FocusNode(debugLabel: 'office-live');

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _fsSub = fullscreen.officeLiveFullscreenChanges().listen((bool on) {
      if (!on && _kiosk && mounted) setState(() => _kiosk = false);
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => _refresh());
    _startTimers();
  }

  void _startTimers() {
    _poll?.cancel();
    _clock?.cancel();
    _poll = Timer.periodic(widget.pollInterval, (_) => _refresh());
    _clock = Timer.periodic(widget.clockInterval, (_) {
      if (mounted && !_paused) setState(() {});
    });
  }

  void _stopTimers() {
    _poll?.cancel();
    _clock?.cancel();
    _poll = null;
    _clock = null;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      if (_paused) {
        _paused = false;
        _startTimers();
        _refresh();
      }
    } else if (state == AppLifecycleState.hidden ||
        state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      _paused = true;
      _stopTimers();
    }
  }

  Future<void> _refresh() async {
    if (_inFlight || _paused || _gate != _Gate.none || !mounted) return;
    final ModalRoute<Object?>? route = ModalRoute.of(context);
    if (route != null && !route.isCurrent && _snap != null) return;
    _inFlight = true;
    try {
      final OfficeLiveSnapshot s = await widget.api.fetchSnapshot();
      if (!mounted) return;
      setState(() {
        _snap = s;
        _stale = false;
        _loading = false;
        _lastSuccess = s.asOf;
      });
    } on OfficeLiveException catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        if (e.kind == OfficeLiveFailure.unavailable) {
          _stale = true;
        } else {
          // Sensitive totals are discarded immediately on 401/403.
          _snap = null;
          _lastSuccess = null;
          _stale = false;
          _gate = e.kind == OfficeLiveFailure.unauthorized
              ? _Gate.expired
              : _Gate.denied;
          _stopTimers();
        }
      });
    } finally {
      _inFlight = false;
    }
  }

  void _retryNow() {
    setState(() => _gate = _Gate.none);
    if (_poll == null && !_paused) _startTimers();
    _refresh();
  }

  void _signIn() {
    if (widget.onSignIn != null) return widget.onSignIn!();
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute<void>(builder: (_) => const AdminLoginScreen()),
      (_) => false,
    );
  }

  void _backToAdmin() {
    if (widget.onBackToAdmin != null) return widget.onBackToAdmin!();
    final NavigatorState nav = Navigator.of(context);
    if (nav.canPop()) {
      nav.pop();
    } else {
      nav.pushAndRemoveUntil(
        MaterialPageRoute<void>(builder: (_) => const AdminSessionGate()),
        (_) => false,
      );
    }
  }

  Future<void> _endDisplay() async {
    final bool ok = await _confirm(
      title: 'End office display?',
      body:
          'This removes the office display session from this browser. An administrator will need to sign in again to restart it.',
      action: 'End display',
    );
    if (!ok || !mounted) return;
    await widget.api.endDisplaySession();
    if (!mounted) return;
    setState(() {
      _snap = null;
      _lastSuccess = null;
    });
    _stopTimers();
    _signIn();
  }

  Future<void> _startDisplay() async {
    final bool ok = await _confirm(
      title: 'Switch this browser to office display?',
      body:
          'Your administrator session will be signed out on THIS browser. The screen will keep showing the office dashboard using a limited display pass that cannot open any other Admin page. It expires automatically.',
      action: 'Sign out and start display',
    );
    if (!ok || !mounted) return;
    setState(() => _starting = true);
    try {
      await widget.api.startDisplaySession();
      if (!mounted) return;
      _stopTimers();
      // Drop the whole Admin stack so Back cannot reveal a mounted Admin shell.
      Navigator.of(context).pushAndRemoveUntil(
        PageRouteBuilder<void>(
          settings: const RouteSettings(name: officeLiveRouteName),
          pageBuilder: (ctx, _, __) =>
              widget.entryBuilder?.call(ctx) ?? const OfficeLiveEntry(),
        ),
        (_) => false,
      );
    } on OfficeLiveException catch (e) {
      if (!mounted) return;
      setState(() => _starting = false);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        backgroundColor: OL.panelHi,
        content: Text(
          e.kind == OfficeLiveFailure.forbidden
              ? 'This account cannot start an office display. You are still signed in.'
              : 'Office display could not be started. You are still signed in.',
          style: olText(13),
        ),
      ));
    }
  }

  Future<bool> _confirm(
      {required String title,
      required String body,
      required String action}) async {
    final bool? r = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: OL.panel,
        title: Text(title, style: olText(18, weight: FontWeight.w700)),
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 460),
          child: Text(body, style: olText(14, color: OL.muted, height: 1.45)),
        ),
        actions: <Widget>[
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text('Cancel', style: olText(14, color: OL.muted))),
          FilledButton(
            style: FilledButton.styleFrom(
                backgroundColor: OL.green, foregroundColor: OL.bgDeep),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(action,
                style: olText(14, weight: FontWeight.w700, color: OL.bgDeep)),
          ),
        ],
      ),
    );
    return r == true;
  }

  Future<void> _toggleKiosk() async {
    if (_kiosk) {
      await fullscreen.officeLiveExitFullscreen();
      if (mounted) setState(() => _kiosk = false);
    } else {
      setState(() => _kiosk = true);
      if (fullscreen.officeLiveFullscreenSupported()) {
        await fullscreen.officeLiveEnterFullscreen();
      }
      _focus.requestFocus();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _stopTimers();
    _fsSub?.cancel();
    _focus.dispose();
    widget.api.close();
    super.dispose();
  }

  // ---------------------------------------------------------------- build --

  @override
  Widget build(BuildContext context) {
    return CallbackShortcuts(
      bindings: <ShortcutActivator, VoidCallback>{
        const SingleActivator(LogicalKeyboardKey.escape): () {
          if (_kiosk) _toggleKiosk();
        },
      },
      child: Focus(
        focusNode: _focus,
        autofocus: true,
        child: Scaffold(
          backgroundColor: OL.bg,
          body: SafeArea(
            child: LayoutBuilder(builder: (context, c) {
              final double w = c.maxWidth;
              final double scale = w >= 1700 ? 1.18 : (w >= 1200 ? 1.0 : .94);
              final double pad = w < 700 ? 14 : (w >= 1700 ? 28 : 20);
              return DecoratedBox(
                decoration: const BoxDecoration(
                  gradient: RadialGradient(
                    center: Alignment(-0.9, -1.1),
                    radius: 1.6,
                    colors: <Color>[Color(0xFF0E3A2B), OL.bg],
                  ),
                ),
                child: Column(
                  children: <Widget>[
                    _header(w, scale, pad),
                    if (_stale && _snap != null) _staleBanner(pad),
                    Expanded(child: _body(w, scale, pad)),
                  ],
                ),
              );
            }),
          ),
        ),
      ),
    );
  }

  Widget _header(double w, double scale, double pad) {
    final DateTime now = widget.now();
    final bool narrow = w < 700;
    final List<Widget> actions = <Widget>[
      _HeaderButton(
        icon: _kiosk ? Icons.fullscreen_exit : Icons.fullscreen,
        label: _kiosk ? 'Exit kiosk (Esc)' : 'Kiosk mode',
        onTap: _toggleKiosk,
        compact: narrow,
      ),
      if (!_kiosk && !widget.scoped) ...<Widget>[
        _HeaderButton(
          icon: Icons.tv_outlined,
          label: _starting ? 'Starting...' : 'Start office display',
          onTap: _starting ? null : _startDisplay,
          compact: narrow,
        ),
        _HeaderButton(
          icon: Icons.arrow_back,
          label: 'Back to Admin',
          onTap: _backToAdmin,
          compact: narrow,
        ),
      ],
      if (!_kiosk && widget.scoped)
        _HeaderButton(
          icon: Icons.logout,
          label: 'End display',
          onTap: _endDisplay,
          compact: narrow,
        ),
    ];
    final Widget brand = Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Container(
          width: 34 * scale,
          height: 34 * scale,
          decoration: BoxDecoration(
              color: OL.green, borderRadius: BorderRadius.circular(9)),
          alignment: Alignment.center,
          child: Text('S',
              style: olText(19 * scale,
                  weight: FontWeight.w800, color: OL.bgDeep)),
        ),
        const SizedBox(width: 12),
        Flexible(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Text('ONE ServicePay',
                  style: olText(12 * scale,
                      weight: FontWeight.w700, color: OL.green, spacing: 1.5)),
              Text('Office Live',
                  overflow: TextOverflow.ellipsis,
                  style: olText(22 * scale,
                      weight: FontWeight.w700, spacing: -0.3)),
            ],
          ),
        ),
        const SizedBox(width: 12),
        _LiveDot(stale: _stale, paused: _paused),
      ],
    );
    final Widget clock = Semantics(
      label: 'Lagos time ${fmtWatTime(now, seconds: true)}',
      child: ExcludeSemantics(
        child: Column(
          crossAxisAlignment:
              narrow ? CrossAxisAlignment.start : CrossAxisAlignment.end,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Text(fmtWatTime(now, seconds: true),
                style: olText(22 * scale, weight: FontWeight.w700)),
            Text(
                '${fmtWatDate(now)}  |  Updated ${fmtWatTime(_lastSuccess, seconds: true)}',
                style: olText(11.5 * scale, color: OL.muted)),
          ],
        ),
      ),
    );
    return Container(
      padding: EdgeInsets.fromLTRB(pad, pad * .8, pad, pad * .6),
      decoration: const BoxDecoration(
          border: Border(bottom: BorderSide(color: OL.line))),
      child: narrow
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                brand,
                const SizedBox(height: 10),
                clock,
                const SizedBox(height: 10),
                Wrap(spacing: 8, runSpacing: 8, children: actions),
              ],
            )
          : Row(
              children: <Widget>[
                Expanded(child: brand),
                clock,
                const SizedBox(width: 18),
                Flexible(
                  child: Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      alignment: WrapAlignment.end,
                      children: actions),
                ),
              ],
            ),
    );
  }

  Widget _staleBanner(double pad) => Semantics(
        liveRegion: true,
        child: Container(
          key: const ValueKey<String>('office-live-stale'),
          width: double.infinity,
          color: OL.amber.withValues(alpha: .16),
          padding: EdgeInsets.symmetric(horizontal: pad, vertical: 9),
          child: Row(
            children: <Widget>[
              const Icon(Icons.wifi_off_rounded, color: OL.amber, size: 18),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Live connection interrupted. Showing figures as of ${fmtWatDateTime(_lastSuccess)}. Retrying automatically.',
                  style: olText(13, color: OL.amber, weight: FontWeight.w600),
                ),
              ),
            ],
          ),
        ),
      );

  Widget _body(double w, double scale, double pad) {
    if (_gate != _Gate.none) return _gatePanel();
    if (_loading && _snap == null) return _skeleton(w, pad);
    final OfficeLiveSnapshot? s = _snap;
    if (s == null) return _unavailablePanel();
    return _Dashboard(
      snap: s,
      width: w,
      scale: scale,
      pad: pad,
      period: _period,
      onPeriod: (p) => setState(() => _period = p),
    );
  }

  Widget _gatePanel() {
    final bool expired = _gate == _Gate.expired;
    return Center(
      child: Container(
        key: ValueKey<String>(
            expired ? 'office-live-expired' : 'office-live-denied'),
        constraints: const BoxConstraints(maxWidth: 460),
        margin: const EdgeInsets.all(24),
        padding: const EdgeInsets.all(28),
        decoration: BoxDecoration(
            color: OL.panel,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: OL.line)),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(expired ? Icons.lock_clock_outlined : Icons.block_outlined,
                color: OL.amber, size: 40),
            const SizedBox(height: 14),
            Text(expired ? 'Session expired' : 'Access denied',
                style: olText(22, weight: FontWeight.w700)),
            const SizedBox(height: 8),
            Text(
              expired
                  ? 'This display is no longer signed in. Figures have been cleared from the screen. An administrator needs to sign in to continue.'
                  : 'This account is not permitted to view the office dashboard. Figures have been cleared from the screen.',
              textAlign: TextAlign.center,
              style: olText(14, color: OL.muted, height: 1.45),
            ),
            const SizedBox(height: 20),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              alignment: WrapAlignment.center,
              children: <Widget>[
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                      backgroundColor: OL.green, foregroundColor: OL.bgDeep),
                  onPressed: _signIn,
                  icon: const Icon(Icons.login),
                  label: const Text('Sign in'),
                ),
                if (widget.scoped)
                  OutlinedButton(
                    onPressed: _endDisplay,
                    child: Text('End display', style: olText(14)),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _unavailablePanel() => Center(
        child: Container(
          key: const ValueKey<String>('office-live-unavailable'),
          constraints: const BoxConstraints(maxWidth: 440),
          margin: const EdgeInsets.all(24),
          padding: const EdgeInsets.all(26),
          decoration: BoxDecoration(
              color: OL.panel,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: OL.line)),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              const Icon(Icons.cloud_off_outlined, color: OL.amber, size: 38),
              const SizedBox(height: 12),
              Text('Live figures are unavailable',
                  style: olText(20, weight: FontWeight.w700)),
              const SizedBox(height: 8),
              Text(
                  'The office dashboard could not be reached. It will retry automatically every few seconds.',
                  textAlign: TextAlign.center,
                  style: olText(14, color: OL.muted, height: 1.45)),
              const SizedBox(height: 16),
              FilledButton(
                style: FilledButton.styleFrom(
                    backgroundColor: OL.green, foregroundColor: OL.bgDeep),
                onPressed: _retryNow,
                child: const Text('Retry now'),
              ),
            ],
          ),
        ),
      );

  Widget _skeleton(double w, double pad) {
    final int cols = w < 700 ? 1 : (w < 1200 ? 2 : 4);
    Widget block(double h) => Container(
          height: h,
          decoration: BoxDecoration(
              color: OL.panel, borderRadius: BorderRadius.circular(14)),
        );
    return Semantics(
      label: 'Loading office live figures',
      child: ListView(
        key: const ValueKey<String>('office-live-loading'),
        padding: EdgeInsets.all(pad),
        children: <Widget>[
          GridView.count(
            crossAxisCount: cols,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 12,
            crossAxisSpacing: 12,
            childAspectRatio: 2.6,
            children: List<Widget>.generate(cols * 2, (_) => block(90)),
          ),
          const SizedBox(height: 12),
          block(260),
          const SizedBox(height: 12),
          block(200),
        ],
      ),
    );
  }
}

class _HeaderButton extends StatelessWidget {
  const _HeaderButton(
      {required this.icon,
      required this.label,
      required this.onTap,
      this.compact = false});
  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final bool compact;
  @override
  Widget build(BuildContext context) => OutlinedButton.icon(
        onPressed: onTap,
        style: OutlinedButton.styleFrom(
          foregroundColor: OL.text,
          side: const BorderSide(color: OL.line),
          backgroundColor: OL.panel,
          padding: EdgeInsets.symmetric(
              horizontal: compact ? 10 : 14, vertical: compact ? 8 : 12),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        ),
        icon: Icon(icon, size: 17, color: OL.greenSoft),
        label: Text(label, style: olText(13, weight: FontWeight.w600)),
      );
}

class _LiveDot extends StatelessWidget {
  const _LiveDot({required this.stale, required this.paused});
  final bool stale, paused;
  @override
  Widget build(BuildContext context) {
    final String label = paused ? 'PAUSED' : (stale ? 'STALE' : 'LIVE');
    final Color c = paused ? OL.slate : (stale ? OL.amber : OL.green);
    return Semantics(
      label: 'Feed status $label',
      child: ExcludeSemantics(child: OLStatusChip(label, c)),
    );
  }
}

// ------------------------------------------------------------- dashboard --

class _Dashboard extends StatelessWidget {
  const _Dashboard({
    required this.snap,
    required this.width,
    required this.scale,
    required this.pad,
    required this.period,
    required this.onPeriod,
  });
  final OfficeLiveSnapshot snap;
  final double width, scale, pad;
  final String period;
  final ValueChanged<String> onPeriod;

  @override
  Widget build(BuildContext context) {
    final bool mobile = width < 700;
    final bool tv = width >= 1600;
    const double gap = 14;
    final OfficeLiveKpis k = snap.kpis;

    final List<Widget> kpis = <Widget>[
      OLKpi(
        hero: true,
        scale: scale,
        label: 'Transactions today',
        value: fmtInt(k.todayTransactions),
        detail:
            '${fmtInt(k.successful)} successful  ${fmtInt(k.pending)} pending  ${fmtInt(k.failed)} failed',
      ),
      OLKpi(
        hero: true,
        scale: scale,
        label: 'Transaction volume',
        value: fmtNairaCompact(k.volume),
        detail:
            'Principal value. ${fmtNairaFull(k.successfulVolume)} successful',
        semantic:
            'Transaction volume ${fmtNairaFull(k.volume)}, successful volume ${fmtNairaFull(k.successfulVolume)}. Principal value, not company revenue.',
      ),
      OLKpi(
        scale: scale,
        label: 'Success rate',
        accent: k.successRate == null ? OL.slate : OL.green,
        value: k.successRate == null
            ? 'Not available'
            : '${k.successRate!.toStringAsFixed(1)}%',
        detail:
            '${fmtInt(k.refunded)} refunded  ${fmtInt(k.other)} other status',
      ),
      _revenueKpi(),
      OLKpi(
        scale: scale,
        accent: OL.mint,
        label: 'Registered customers',
        value: fmtInt(k.registeredCustomers),
        detail: '${fmtInt(k.newCustomersToday)} joined today',
      ),
      OLKpi(
        scale: scale,
        accent: OL.mint,
        label: 'Active customers (30 days)',
        value: fmtInt(k.activeCustomers30d),
        detail: 'With a successful transaction in the last 30 days',
      ),
    ];

    final Widget kpiGrid = LayoutBuilder(builder: (context, c) {
      final int cols = mobile ? 2 : (tv ? 6 : 3);
      final double cw = (c.maxWidth - gap * (cols - 1)) / cols;
      return Wrap(
        spacing: gap,
        runSpacing: gap,
        children: <Widget>[
          for (int i = 0; i < kpis.length; i++)
            SizedBox(width: mobile && i < 2 ? c.maxWidth : cw, child: kpis[i]),
        ],
      );
    });

    final Widget trend = _trendPanel();
    final Widget services = OLPanel(
      scale: scale,
      title: 'Services today',
      caption: 'Ranked by principal volume. Bar colour shows status mix.',
      child: OLServiceBars(services: snap.services, limit: tv ? 7 : 8),
    );
    final Widget staff = _staffPanel();
    final Widget recent = _recentPanel();
    final Widget health = _healthPanel();
    final Widget va = _virtualAccountsPanel();
    final Widget alerts = _alertsPanel();
    final Widget coverage = _coverageNote();

    Widget col(List<Widget> c) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            for (int i = 0; i < c.length; i++) ...<Widget>[
              if (i > 0) const SizedBox(height: gap),
              c[i],
            ],
          ],
        );

    final Widget layout;
    if (mobile) {
      layout = col(<Widget>[
        kpiGrid,
        alerts,
        trend,
        services,
        staff,
        va,
        recent,
        health,
        coverage
      ]);
    } else if (!tv) {
      layout = col(<Widget>[
        kpiGrid,
        alerts,
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Expanded(flex: 3, child: col(<Widget>[trend, staff])),
            const SizedBox(width: gap),
            Expanded(
                flex: 2, child: col(<Widget>[services, va, health, recent])),
          ],
        ),
        coverage,
      ]);
    } else {
      layout = col(<Widget>[
        kpiGrid,
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Expanded(flex: 5, child: col(<Widget>[trend, staff])),
            const SizedBox(width: gap),
            Expanded(flex: 3, child: col(<Widget>[services, va])),
            const SizedBox(width: gap),
            Expanded(flex: 3, child: col(<Widget>[alerts, health, recent])),
          ],
        ),
        coverage,
      ]);
    }
    return SingleChildScrollView(
      key: const ValueKey<String>('office-live-dashboard'),
      padding: EdgeInsets.all(pad),
      child: layout,
    );
  }

  Widget _revenueKpi() {
    final OfficeLiveRevenue r = snap.revenue;
    final String value = r.knownAmount == null
        ? 'Not available'
        : fmtNairaCompact(r.knownAmount!);
    final String gpText = r.grossProfit == null
        ? ''
        : '  |  Gross profit ${fmtNairaCompact(r.grossProfit!)}';
    final String provText =
        '  |  TA ${fmtNairaCompact(r.telecomAbodeRevenue ?? 0)} · VTU ${fmtNairaCompact(r.vtugateRevenue ?? 0)}';
    final String detail = r.complete
        ? '${fmtInt(r.confirmedTransactions)} verified$gpText$provText'
        : 'Verified subtotal$gpText$provText · ${fmtInt(r.unverifiedTransactions)} unverified';
    return OLKpi(
      key: const ValueKey<String>('office-live-revenue'),
      scale: scale,
      accent: r.complete ? OL.green : OL.amber,
      label: r.complete ? 'Verified company revenue' : 'Verified revenue (reconciling)',
      value: value,
      detail: detail,
      semantic:
          'Verified company revenue, separate from transaction volume: ${r.knownAmount == null ? 'not available' : fmtNairaFull(r.knownAmount!)}. $detail. ${fmtInt(r.knownTransactions)} transactions with verified revenue, as of ${fmtWatTime(r.asOf)}.',
    );
  }

  Widget _trendPanel() {
    const Map<String, String> names = <String, String>{
      'hourly': 'Today by hour',
      'daily': '30 days',
      'weekly': '12 weeks',
      'monthly': '6 months',
    };
    final List<OfficeLiveTrendPoint> pts = snap.trends[period] ?? const [];
    return OLPanel(
      scale: scale,
      title: 'Activity trend',
      caption: 'Transaction count by status, line shows principal volume',
      trailing: Wrap(
        spacing: 4,
        children: <Widget>[
          for (final MapEntry<String, String> e in names.entries)
            Semantics(
              button: true,
              selected: e.key == period,
              child: InkWell(
                borderRadius: BorderRadius.circular(8),
                onTap: () => onPeriod(e.key),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                  decoration: BoxDecoration(
                    color: e.key == period ? OL.green : Colors.transparent,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(e.value,
                      style: olText(11.5,
                          weight: FontWeight.w700,
                          color: e.key == period ? OL.bgDeep : OL.muted)),
                ),
              ),
            ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          OLTrendChart(
              points: pts, periodLabel: names[period]!, height: 230 * scale),
          const SizedBox(height: 10),
          const Wrap(spacing: 16, runSpacing: 6, children: <Widget>[
            OLLegendDot(OL.green, 'Successful'),
            OLLegendDot(OL.amber, 'Pending'),
            OLLegendDot(OL.red, 'Failed'),
            OLLegendDot(OL.slate, 'Other'),
            OLLegendDot(OL.mint, 'Volume'),
          ]),
        ],
      ),
    );
  }

  static String _metricName(String m) => switch (m) {
        'newCustomers' => 'New customers',
        'transactions' => 'Transactions',
        _ => humanize(m),
      };

  Widget _staffPanel() {
    final List<OfficeLiveStaff> rows = <OfficeLiveStaff>[...snap.staff]
      ..sort((a, b) => b.transactions.compareTo(a.transactions));
    return OLPanel(
      scale: scale,
      title: 'Team today',
      caption:
          'Attributed through the recorded staff hierarchy. Shows captured attribution, not who personally handled each request.',
      child: rows.isEmpty
          ? const OLEmpty('No staff attribution was recorded today.',
              icon: Icons.groups_outlined)
          : Column(
              children: <Widget>[
                for (int i = 0; i < rows.length && i < 10; i++)
                  _staffRow(i + 1, rows[i]),
                if (rows.length > 10)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                        'Top 10 of ${rows.length} by attributed transactions',
                        style: olText(11.5, color: OL.muted)),
                  ),
              ],
            ),
    );
  }

  Widget _staffRow(int rank, OfficeLiveStaff s) {
    final String targets = s.targets.isEmpty
        ? 'Daily targets not configured'
        : s.targets
            .map((t) =>
                '${_metricName(t.metric)} ${t.actual == null ? "unavailable" : fmtInt(t.actual!)} of ${fmtInt(t.target)}')
            .join(', ');
    return Semantics(
      label:
          'Position $rank by attributed transactions: ${s.label}, ${s.role}. ${fmtInt(s.transactions)} transactions, ${fmtNairaFull(s.volume)} volume, ${fmtInt(s.registrations)} new customers. $targets.',
      child: ExcludeSemantics(
        child: Container(
          margin: const EdgeInsets.only(bottom: 8),
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
              color: OL.bgDeep.withValues(alpha: .4),
              borderRadius: BorderRadius.circular(10)),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              SizedBox(
                width: 26,
                child: Text('$rank',
                    style: olText(15,
                        weight: FontWeight.w800,
                        color: rank <= 3 ? OL.green : OL.muted)),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Row(children: <Widget>[
                      Expanded(
                        child: Text(s.label,
                            overflow: TextOverflow.ellipsis,
                            style: olText(14, weight: FontWeight.w700)),
                      ),
                      Text('${fmtInt(s.transactions)} tx',
                          style: olText(13, weight: FontWeight.w700)),
                      const SizedBox(width: 10),
                      Text(fmtNairaCompact(s.volume),
                          style: olText(13, color: OL.greenSoft)),
                    ]),
                    const SizedBox(height: 2),
                    Text(
                        '${humanize(s.role)}  |  ${fmtInt(s.registrations)} new customers',
                        style: olText(11.5, color: OL.muted)),
                    const SizedBox(height: 6),
                    if (s.targets.isEmpty)
                      Text('Daily targets: Not configured',
                          style: olText(11.5, color: OL.slate))
                    else
                      for (final OfficeLiveTarget t in s.targets) _targetBar(t),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _targetBar(OfficeLiveTarget t) {
    final double ratio = t.actual == null || t.target <= 0
        ? 0
        : (t.actual! / t.target).clamp(0, 1).toDouble();
    return Padding(
      padding: const EdgeInsets.only(top: 3),
      child: Row(children: <Widget>[
        SizedBox(
            width: 104,
            child: Text(_metricName(t.metric),
                style: olText(11, color: OL.muted))),
        Expanded(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(3),
            child: LinearProgressIndicator(
              value: ratio,
              minHeight: 5,
              backgroundColor: OL.line,
              color: ratio >= 1 ? OL.green : OL.greenSoft,
            ),
          ),
        ),
        const SizedBox(width: 8),
        Text(
            '${t.actual == null ? "Unavailable" : fmtInt(t.actual!)} / ${fmtInt(t.target)}',
            style: olText(11, weight: FontWeight.w600)),
      ]),
    );
  }

  Widget _virtualAccountsPanel() {
    final OfficeLiveVirtualAccounts? v = snap.virtualAccounts;
    return OLPanel(
      scale: scale,
      title: 'Virtual accounts',
      caption: v == null ? null : '${fmtInt(v.total)} customer records',
      child: v == null
          ? const OLEmpty('Virtual account coverage was not reported.')
          : OLSegmentBar(segments: <(String, int, Color)>[
              ('Assigned', v.assigned, OL.green),
              ('Pending', v.pending, OL.amber),
              ('Failed', v.failed, OL.red),
              ('Not created', v.notCreated, OL.line),
              ('Other', v.other, OL.slate),
            ]),
    );
  }

  Widget _recentPanel() {
    final List<OfficeLiveRecentGroup> r = snap.recent;
    return OLPanel(
      scale: scale,
      title: 'Recent activity',
      caption: 'Anonymous hourly groups by service and status',
      child: r.isEmpty
          ? const OLEmpty('No recent activity groups were returned.')
          : Column(children: <Widget>[
              for (final OfficeLiveRecentGroup g in r.take(8))
                Semantics(
                  label:
                      '${humanize(g.service)}, ${humanize(g.status)}: ${fmtInt(g.count)} transactions, ${fmtNairaFull(g.volume)}, hour of ${fmtWatTime(g.at)}',
                  child: ExcludeSemantics(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 5),
                      child: Row(children: <Widget>[
                        SizedBox(
                            width: 74,
                            child: Text(fmtWatTime(g.at),
                                style: olText(11.5, color: OL.muted))),
                        Expanded(
                            child: Text(humanize(g.service),
                                overflow: TextOverflow.ellipsis,
                                style: olText(13, weight: FontWeight.w600))),
                        OLStatusChip(humanize(g.status), statusColor(g.status)),
                        const SizedBox(width: 10),
                        SizedBox(
                          width: 92,
                          child: Text(
                              '${fmtInt(g.count)} | ${fmtNairaCompact(g.volume)}',
                              textAlign: TextAlign.right,
                              style: olText(12)),
                        ),
                      ]),
                    ),
                  ),
                ),
            ]),
    );
  }

  Widget _healthPanel() {
    final OfficeLiveHealth h = snap.health;
    Widget row(String name, String status, Color c, String? extra) => Semantics(
          label: '$name: $status${extra == null ? '' : ', $extra'}',
          child: ExcludeSemantics(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 5),
              child: Row(children: <Widget>[
                Expanded(
                    child: Text(name,
                        overflow: TextOverflow.ellipsis,
                        style: olText(13, weight: FontWeight.w600))),
                if (extra != null) ...<Widget>[
                  Flexible(
                    flex: 2,
                    child: Text(extra,
                        textAlign: TextAlign.right,
                        overflow: TextOverflow.ellipsis,
                        style: olText(11.5, color: OL.muted)),
                  ),
                  const SizedBox(width: 10),
                ],
                OLStatusChip(status, c),
              ]),
            ),
          ),
        );
    String sys(String s) => s.isEmpty ? 'NOT REPORTED' : s;
    return OLPanel(
      scale: scale,
      title: 'System health',
      caption:
          '${fmtInt(h.recordedServerErrors15m)} recorded server errors (15 min)  |  ${fmtInt(h.openCriticalAlerts)} open critical alerts',
      child: Column(children: <Widget>[
        row('API', sys(h.api), statusColor(h.api), null),
        row(
            'Database',
            sys(h.database),
            statusColor(h.database),
            h.databaseQueryMs == null
                ? null
                : '${h.databaseQueryMs!.toStringAsFixed(0)} ms snapshot'),
        const Divider(color: OL.line, height: 16),
        Builder(builder: (_) {
          final OfficeLiveCommissionQueue q = snap.commissionQueue;
          return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                row(
                    'Commission jobs',
                    q.available ? humanize(q.status) : 'UNAVAILABLE',
                    q.failed > 0 || q.reversalPending > 0 ? OL.red : OL.slate,
                    null),
                if (q.available) ...<Widget>[
                  Text(
                      'Pending ${fmtInt(q.pending)} · Processing ${fmtInt(q.processing)}\n'
                      'Completed ${fmtInt(q.completed)} · Failed / blocked ${fmtInt(q.failed)}\n'
                      'Pending reversals ${fmtInt(q.reversalPending)}',
                      style: olText(13)),
                  Text(
                      'Company verification holds: ${q.companyVerificationPending == null ? 'unavailable' : fmtInt(q.companyVerificationPending!)}\n'
                      'Last processed: ${fmtWatTime(q.lastProcessedAt)}\n'
                      'Reporting from ${q.windowStart == null ? 'unavailable' : fmtWatDate(q.windowStart!)}. Job completion is not payment or withdrawal proof.',
                      style: olText(11, color: OL.muted)),
                  if (q.errorCodes.isNotEmpty)
                    Text(q.errorCodes.join('\n'),
                        style: olText(11, color: OL.red)),
                ],
              ]);
        }),
        const Divider(color: OL.line, height: 16),
        if (h.providers.isEmpty)
          const OLEmpty('No provider activity was reported.')
        else
          for (final OfficeLiveProvider p in h.providers) ...<Widget>[
            row(
                humanize(p.name),
                p.status == 'NOT_PROBED' ? 'UNVERIFIED' : sys(p.status),
                p.status == 'NOT_PROBED' ? OL.slate : statusColor(p.status),
                'Last ${fmtWatTime(p.lastActivityAt)}  ·  ${p.successRate == null ? 'No tx' : '${p.successRate!.toStringAsFixed(1)}% ok'}'),
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Text(
                'OK ${fmtInt(p.successful)} · Pend ${fmtInt(p.pending)} · Fail ${fmtInt(p.failed)} · Ref ${fmtInt(p.refunded)}'
                '${p.other > 0 ? ' · Other ${fmtInt(p.other)}' : ''}'
                '  |  Vol ${fmtNairaCompact(p.volume)}'
                '${p.verifiedRevenue != null ? '  |  Rev ${fmtNairaCompact(p.verifiedRevenue!)}' : ''}',
                style: olText(11.5, color: OL.muted),
              ),
            ),
            if (p.configuredServices.isNotEmpty)
              Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Text(
                      'Configuration: ${p.configuredServices.join(' · ')}',
                      style: olText(11, color: OL.muted))),
          ],
        if (h.providers.any((p) => p.status == 'NOT_PROBED'))
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
                'Unverified: provider availability is only shown when independently probed. Success rate divides successful by total 24h transactions (including failed, pending, refunded, and unknown statuses).',
                style: olText(11, color: OL.slate)),
          ),
      ]),
    );
  }

  Widget _alertsPanel() {
    if (snap.alerts.isEmpty) {
      return OLPanel(
        scale: scale,
        title: 'Alerts',
        child: const OLEmpty('No active alerts reported.',
            icon: Icons.check_circle_outline),
      );
    }
    return OLPanel(
      scale: scale,
      title: 'Alerts',
      caption: '${snap.alerts.length} reported',
      child: Column(children: <Widget>[
        for (final OfficeLiveAlert a in snap.alerts)
          Semantics(
            label: '${a.severity} alert: ${a.title}. ${a.detail}',
            child: ExcludeSemantics(
              child: Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: statusColor(a.severity).withValues(alpha: .1),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                      color: (statusColor(a.severity) == OL.slate
                              ? OL.amber
                              : statusColor(a.severity))
                          .withValues(alpha: .6)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(a.title, style: olText(13.5, weight: FontWeight.w700)),
                    if (a.detail.isNotEmpty)
                      Text(a.detail,
                          style: olText(12, color: OL.muted, height: 1.35)),
                  ],
                ),
              ),
            ),
          ),
      ]),
    );
  }

  Widget _coverageNote() {
    final OfficeLiveCoverage c = snap.coverage;
    return Semantics(
      label: 'Coverage note',
      child: Text(
        'Coverage ${fmtWatDateTime(c.start)} to ${fmtWatDateTime(c.end)}'
        '${c.transactionBasis.isEmpty ? '' : '  |  Basis: ${c.transactionBasis}'}'
        '  |  Snapshot ${fmtWatDateTime(snap.asOf)}  |  Amounts in naira. Volume is principal value, not revenue.',
        style: olText(11.5, color: OL.slate, height: 1.4),
      ),
    );
  }
}

/// Compact launcher page for the Admin primary navigation.
class OfficeLiveLauncher extends StatelessWidget {
  const OfficeLiveLauncher({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: OL.bg,
        body: Center(
          child: Container(
            constraints: const BoxConstraints(maxWidth: 520),
            margin: const EdgeInsets.all(24),
            padding: const EdgeInsets.all(28),
            decoration: BoxDecoration(
                color: OL.panel,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: OL.line)),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                const Icon(Icons.tv_rounded, color: OL.green, size: 36),
                const SizedBox(height: 14),
                Text('Office Live Display',
                    style: olText(24, weight: FontWeight.w700)),
                const SizedBox(height: 8),
                Text(
                    'A read-only company activity board for office screens. No customer details are shown. You can switch a browser into display-only mode from the board.',
                    style: olText(14, color: OL.muted, height: 1.5)),
                const SizedBox(height: 20),
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                      backgroundColor: OL.green, foregroundColor: OL.bgDeep),
                  onPressed: () =>
                      Navigator.of(context).pushNamed(officeLiveRouteName),
                  icon: const Icon(Icons.open_in_full),
                  label: const Text('Open Office Live'),
                ),
              ],
            ),
          ),
        ),
      );
}
