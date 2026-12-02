import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'office_live_api.dart';

/// Office Live palette: deep forest night with ServicePay signal green.
abstract final class OL {
  static const Color bg = Color(0xFF07211A);
  static const Color bgDeep = Color(0xFF041712);
  static const Color panel = Color(0xFF0C2E24);
  static const Color panelHi = Color(0xFF113A2E);
  static const Color line = Color(0xFF1C4A3B);
  static const Color green = Color(0xFF22D46B);
  static const Color greenSoft = Color(0xFF7FE6A6);
  static const Color mint = Color(0xFFB9F3CF);
  static const Color text = Color(0xFFEAF5EE);
  static const Color muted = Color(0xFF93B5A4);
  static const Color amber = Color(0xFFF2B544);
  static const Color red = Color(0xFFF2705F);
  static const Color slate = Color(0xFF6E8F82);
  static const List<FontFeature> tabular = <FontFeature>[
    FontFeature.tabularFigures()
  ];
}

String fmtInt(num v) {
  final String s = v.round().abs().toString();
  final StringBuffer b = StringBuffer(v < 0 ? '-' : '');
  for (int i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) b.write(',');
    b.write(s[i]);
  }
  return b.toString();
}

/// Full naira with kobo, values are already naira (never divided by 100).
String fmtNairaFull(num v) {
  final String fixed = v.abs().toStringAsFixed(2);
  final List<String> parts = fixed.split('.');
  return '${v < 0 ? '-' : ''}\u20A6${fmtInt(int.parse(parts[0]))}.${parts[1]}';
}

String fmtNairaCompact(num v) {
  final num a = v.abs();
  final String sign = v < 0 ? '-' : '';
  String c(num n, String suffix) =>
      '$sign\u20A6${n.toStringAsFixed(n >= 100 ? 0 : (n >= 10 ? 1 : 2))}$suffix';
  if (a >= 1e9) return c(a / 1e9, 'B');
  if (a >= 1e6) return c(a / 1e6, 'M');
  if (a >= 1e4) return c(a / 1e3, 'K');
  return '$sign\u20A6${fmtInt(a)}';
}

String fmtCompact(num v) {
  final num a = v.abs();
  if (a >= 1e6) return '${(v / 1e6).toStringAsFixed(1)}M';
  if (a >= 1e4) return '${(v / 1e3).toStringAsFixed(1)}K';
  return fmtInt(v);
}

String _two(int n) => n.toString().padLeft(2, '0');
const List<String> _months = <String>[
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec'
];

String fmtWatTime(DateTime? v, {bool seconds = false}) {
  if (v == null) return 'Not reported';
  final DateTime w = toWat(v);
  return '${_two(w.hour)}:${_two(w.minute)}${seconds ? ':${_two(w.second)}' : ''} WAT';
}

String fmtWatDateTime(DateTime? v) {
  if (v == null) return 'Not reported';
  final DateTime w = toWat(v);
  return '${w.day} ${_months[w.month - 1]}, ${_two(w.hour)}:${_two(w.minute)} WAT';
}

String fmtWatDate(DateTime v) {
  final DateTime w = toWat(v);
  const List<String> days = <String>[
    'Monday',
    'Tuesday',
    'Wednesday',
    'Thursday',
    'Friday',
    'Saturday',
    'Sunday'
  ];
  return '${days[w.weekday - 1]} ${w.day} ${_months[w.month - 1]} ${w.year}';
}

String humanize(String raw) {
  final String s = raw.replaceAll(RegExp(r'[_\-]+'), ' ').trim().toLowerCase();
  if (s.isEmpty) return 'Unspecified';
  return s
      .split(RegExp(r'\s+'))
      .map((w) => w.isEmpty ? w : '${w[0].toUpperCase()}${w.substring(1)}')
      .join(' ');
}

TextStyle olText(double size,
        {FontWeight weight = FontWeight.w500,
        Color color = OL.text,
        double? spacing,
        double? height}) =>
    TextStyle(
      fontSize: size,
      fontWeight: weight,
      color: color,
      letterSpacing: spacing,
      height: height,
      fontFeatures: OL.tabular,
    );

class OLPanel extends StatelessWidget {
  const OLPanel({
    super.key,
    required this.title,
    required this.child,
    this.caption,
    this.trailing,
    this.scale = 1,
  });
  final String title;
  final String? caption;
  final Widget? trailing;
  final Widget child;
  final double scale;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: OL.panel,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: OL.line),
      ),
      padding: EdgeInsets.all(16 * scale),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          LayoutBuilder(builder: (context, c) {
            final Widget heading = Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Semantics(
                  header: true,
                  child: Text(title.toUpperCase(),
                      style: olText(12 * scale,
                          weight: FontWeight.w700,
                          color: OL.greenSoft,
                          spacing: 1.4)),
                ),
                if (caption != null) ...<Widget>[
                  const SizedBox(height: 3),
                  Text(caption!, style: olText(11.5 * scale, color: OL.muted)),
                ],
              ],
            );
            if (trailing == null) return heading;
            if (c.maxWidth < 560) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  heading,
                  const SizedBox(height: 10),
                  trailing!
                ],
              );
            }
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[Expanded(child: heading), trailing!],
            );
          }),
          SizedBox(height: 14 * scale),
          child,
        ],
      ),
    );
  }
}

class OLEmpty extends StatelessWidget {
  const OLEmpty(this.message, {super.key, this.icon = Icons.inbox_outlined});
  final String message;
  final IconData icon;
  @override
  Widget build(BuildContext context) => Semantics(
        label: message,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 22, horizontal: 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: OL.line),
            color: OL.bgDeep.withValues(alpha: .35),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: <Widget>[
              Icon(icon, size: 18, color: OL.slate),
              const SizedBox(width: 10),
              Flexible(
                child: ExcludeSemantics(
                  child: Text(message,
                      textAlign: TextAlign.center,
                      style: olText(13, color: OL.muted)),
                ),
              ),
            ],
          ),
        ),
      );
}

class OLKpi extends StatelessWidget {
  const OLKpi({
    super.key,
    required this.label,
    required this.value,
    this.detail,
    this.accent = OL.green,
    this.semantic,
    this.scale = 1,
    this.hero = false,
  });
  final String label;
  final String value;
  final String? detail;
  final Color accent;
  final String? semantic;
  final double scale;
  final bool hero;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: semantic ?? '$label: $value${detail == null ? '' : '. $detail'}',
      container: true,
      child: ExcludeSemantics(
        child: Container(
          padding: EdgeInsets.fromLTRB(
              16 * scale, 14 * scale, 14 * scale, 14 * scale),
          decoration: BoxDecoration(
            color: hero ? OL.panelHi : OL.panel,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: OL.line),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Container(
                  width: 26 * scale,
                  height: 3,
                  margin: EdgeInsets.only(bottom: 9 * scale),
                  decoration: BoxDecoration(
                      color: accent, borderRadius: BorderRadius.circular(2))),
              Text(label.toUpperCase(),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: olText(11 * scale,
                      weight: FontWeight.w700, color: OL.muted, spacing: 1.2)),
              SizedBox(height: 6 * scale),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(value,
                    style: olText((hero ? 40 : 30) * scale,
                        weight: FontWeight.w700,
                        color: OL.text,
                        spacing: -0.5,
                        height: 1.05)),
              ),
              if (detail != null) ...<Widget>[
                SizedBox(height: 6 * scale),
                Text(detail!,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: olText(12 * scale, color: OL.muted, height: 1.3)),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class OLLegendDot extends StatelessWidget {
  const OLLegendDot(this.color, this.label, {super.key});
  final Color color;
  final String label;
  @override
  Widget build(BuildContext context) => Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Container(
              width: 9,
              height: 9,
              decoration: BoxDecoration(
                  color: color, borderRadius: BorderRadius.circular(2))),
          const SizedBox(width: 6),
          Text(label, style: olText(11.5, color: OL.muted)),
        ],
      );
}

/// Stacked transaction-status columns with a volume line over the same axis
/// positions. Pure CustomPaint over API points.
class OLTrendChart extends StatelessWidget {
  const OLTrendChart({
    super.key,
    required this.points,
    required this.periodLabel,
    this.height = 220,
  });
  final List<OfficeLiveTrendPoint> points;
  final String periodLabel;
  final double height;

  @override
  Widget build(BuildContext context) {
    final bool noData =
        points.isEmpty || points.every((p) => p.transactions == 0);
    if (points.isEmpty) {
      return SizedBox(
          height: height,
          child: Center(
              child: OLEmpty('No $periodLabel trend data was returned.',
                  icon: Icons.show_chart)));
    }
    final int total = points.fold(0, (s, p) => s + p.transactions);
    final num vol = points.fold<num>(0, (s, p) => s + p.volume);
    final OfficeLiveTrendPoint peak =
        points.reduce((a, b) => b.transactions > a.transactions ? b : a);
    final String summary = noData
        ? '$periodLabel trend: ${points.length} buckets, no transactions recorded.'
        : '$periodLabel trend: ${points.length} buckets, ${fmtInt(total)} transactions, '
            '${fmtNairaFull(vol)} volume. Busiest bucket ${peak.label} with '
            '${fmtInt(peak.transactions)} transactions.';
    return Semantics(
      label: summary,
      image: true,
      child: ExcludeSemantics(
        child: Stack(
          children: <Widget>[
            SizedBox(
              height: height,
              width: double.infinity,
              child: CustomPaint(painter: _TrendPainter(points)),
            ),
            if (noData)
              Positioned.fill(
                child: Center(
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                        color: OL.bg.withValues(alpha: .9),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: OL.line)),
                    child: Text('No transactions in this window',
                        style: olText(12.5, color: OL.muted)),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _TrendPainter extends CustomPainter {
  _TrendPainter(this.points);
  final List<OfficeLiveTrendPoint> points;

  @override
  void paint(Canvas canvas, Size size) {
    const double left = 40, bottom = 22, top = 8, right = 8;
    final double w = size.width - left - right;
    final double h = size.height - top - bottom;
    if (w <= 0 || h <= 0) return;
    final int maxTx =
        math.max(1, points.map((p) => p.transactions).reduce(math.max));
    final num maxVol =
        math.max<num>(1, points.map((p) => p.volume).reduce(math.max));
    final Paint grid = Paint()
      ..color = OL.line
      ..strokeWidth = 1;
    final TextPainter tp = TextPainter(textDirection: TextDirection.ltr);
    for (int i = 0; i <= 3; i++) {
      final double y = top + h - h * i / 3;
      canvas.drawLine(Offset(left, y), Offset(left + w, y), grid);
      tp.text = TextSpan(
          text: fmtCompact(maxTx * i / 3), style: olText(10, color: OL.slate));
      tp.layout();
      tp.paint(canvas, Offset(left - tp.width - 6, y - tp.height / 2));
    }
    final double slot = w / points.length;
    final double barW = math.max(2, math.min(26, slot * .64));
    final List<Offset> volPts = <Offset>[];
    final int labelEvery = math.max(1, (points.length / (w / 46)).ceil());
    for (int i = 0; i < points.length; i++) {
      final OfficeLiveTrendPoint p = points[i];
      final double cx = left + slot * i + slot / 2;
      double y = top + h;
      void seg(int v, Color c) {
        if (v <= 0) return;
        final double sh = h * v / maxTx;
        canvas.drawRRect(
            RRect.fromRectAndRadius(
                Rect.fromLTWH(cx - barW / 2, y - sh, barW, sh),
                const Radius.circular(2)),
            Paint()..color = c);
        y -= sh;
      }

      seg(p.successful, OL.green);
      seg(p.pending, OL.amber);
      seg(p.failed, OL.red);
      seg(p.otherCount, OL.slate);
      volPts.add(Offset(cx, top + h - h * (p.volume / maxVol)));
      if (i % labelEvery == 0) {
        tp.text = TextSpan(text: p.label, style: olText(10, color: OL.slate));
        tp.layout(maxWidth: math.max(slot * labelEvery, 20));
        tp.paint(canvas, Offset(cx - tp.width / 2, top + h + 5));
      }
    }
    if (volPts.length > 1 && points.any((p) => p.volume > 0)) {
      final Path path = Path()..moveTo(volPts.first.dx, volPts.first.dy);
      for (final Offset o in volPts.skip(1)) {
        path.lineTo(o.dx, o.dy);
      }
      canvas.drawPath(
          path,
          Paint()
            ..color = OL.mint
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.6);
    }
  }

  @override
  bool shouldRepaint(_TrendPainter old) => old.points != points;
}

/// Horizontal ranked bars, used for services.
class OLServiceBars extends StatelessWidget {
  const OLServiceBars({super.key, required this.services, this.limit = 8});
  final List<OfficeLiveService> services;
  final int limit;

  @override
  Widget build(BuildContext context) {
    if (services.isEmpty) {
      return const OLEmpty('No service activity was returned for today.');
    }
    final List<OfficeLiveService> sorted = <OfficeLiveService>[...services]
      ..sort((a, b) => b.volume.compareTo(a.volume));
    final List<OfficeLiveService> shown = sorted.take(limit).toList();
    final num maxVol =
        math.max<num>(1, shown.map((s) => s.volume).reduce(math.max));
    return Column(
      children: <Widget>[
        for (final OfficeLiveService s in shown)
          Semantics(
            label:
                '${humanize(s.serviceType)}: ${fmtInt(s.count)} transactions, '
                '${fmtNairaFull(s.volume)} volume, ${fmtInt(s.successful)} successful, '
                '${fmtInt(s.failed)} failed, ${fmtInt(s.pending)} pending',
            child: ExcludeSemantics(
              child: Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        Expanded(
                          child: Text(humanize(s.serviceType),
                              overflow: TextOverflow.ellipsis,
                              style: olText(13, weight: FontWeight.w600)),
                        ),
                        Text('${fmtInt(s.count)} tx',
                            style: olText(12, color: OL.muted)),
                        const SizedBox(width: 12),
                        SizedBox(
                          width: 78,
                          child: Text(fmtNairaCompact(s.volume),
                              textAlign: TextAlign.right,
                              style: olText(13, weight: FontWeight.w700)),
                        ),
                      ],
                    ),
                    const SizedBox(height: 5),
                    LayoutBuilder(builder: (context, c) {
                      final double full = c.maxWidth * (s.volume / maxVol);
                      final int t = math.max(1, s.count);
                      return Stack(children: <Widget>[
                        Container(
                            height: 7,
                            decoration: BoxDecoration(
                                color: OL.bgDeep,
                                borderRadius: BorderRadius.circular(4))),
                        SizedBox(
                          width: math.max(s.volume > 0 ? 3 : 0, full),
                          height: 7,
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(4),
                            child: Row(children: <Widget>[
                              if (s.successful > 0)
                                Expanded(
                                    flex: s.successful,
                                    child: Container(color: OL.green)),
                              if (s.pending > 0)
                                Expanded(
                                    flex: s.pending,
                                    child: Container(color: OL.amber)),
                              if (s.failed > 0)
                                Expanded(
                                    flex: s.failed,
                                    child: Container(color: OL.red)),
                              if (t - s.successful - s.pending - s.failed > 0)
                                Expanded(
                                    flex:
                                        t - s.successful - s.pending - s.failed,
                                    child: Container(color: OL.slate)),
                            ]),
                          ),
                        ),
                      ]);
                    }),
                  ],
                ),
              ),
            ),
          ),
        if (sorted.length > shown.length)
          Align(
            alignment: Alignment.centerLeft,
            child: Text(
                'Top ${shown.length} of ${sorted.length} services by volume',
                style: olText(11.5, color: OL.muted)),
          ),
      ],
    );
  }
}

class OLSegmentBar extends StatelessWidget {
  const OLSegmentBar({super.key, required this.segments, this.height = 12});
  final List<(String, int, Color)> segments;
  final double height;

  @override
  Widget build(BuildContext context) {
    final int total = segments.fold(0, (s, e) => s + e.$2);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Semantics(
          label: segments.map((e) => '${e.$1} ${fmtInt(e.$2)}').join(', '),
          child: ExcludeSemantics(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(height / 2),
              child: SizedBox(
                height: height,
                child: total == 0
                    ? Container(color: OL.bgDeep)
                    : Row(children: <Widget>[
                        for (final (String, int, Color) e in segments)
                          if (e.$2 > 0)
                            Expanded(flex: e.$2, child: Container(color: e.$3)),
                      ]),
              ),
            ),
          ),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 16,
          runSpacing: 6,
          children: <Widget>[
            for (final (String, int, Color) e in segments)
              ExcludeSemantics(
                  child: OLLegendDot(e.$3, '${e.$1}  ${fmtInt(e.$2)}')),
          ],
        ),
      ],
    );
  }
}

class OLStatusChip extends StatelessWidget {
  const OLStatusChip(this.label, this.color, {super.key});
  final String label;
  final Color color;
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: color.withValues(alpha: .14),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: color.withValues(alpha: .5)),
        ),
        child: Text(label,
            style:
                olText(11, weight: FontWeight.w700, color: color, spacing: .4)),
      );
}

Color statusColor(String status) {
  final String s = status.toUpperCase();
  if (const <String>{'SUCCESS', 'SUCCESSFUL', 'COMPLETED', 'AVAILABLE'}
      .contains(s)) {
    return OL.green;
  }
  if (const <String>{'FAILED', 'FAILURE', 'ERROR', 'CRITICAL', 'UNAVAILABLE'}
      .contains(s)) {
    return OL.red;
  }
  if (const <String>{'PENDING', 'PROCESSING', 'WARNING', 'DEGRADED'}
      .contains(s)) {
    return OL.amber;
  }
  return OL.slate;
}
