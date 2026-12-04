import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import 'marketing_poster_model.dart';

class _Palette {
  const _Palette(this.bg, this.bg2, this.ink, this.sub, this.accent,
      this.ctaBg, this.ctaInk, this.panel, this.panelInk);
  final Color bg, bg2, ink, sub, accent, ctaBg, ctaInk, panel, panelInk;
}

_Palette _palette(String background) => switch (background) {
      'bright' => const _Palette(
          Color(0xff36c99a),
          Color(0xff22b585),
          Color(0xff00281f),
          Color(0xff0b4a3a),
          Color(0xff003d30),
          Color(0xff003d30),
          Color(0xffffffff),
          Color(0xfff2f7f4),
          Color(0xff0f2a23)),
      'deep' => const _Palette(
          Color(0xff00281f),
          Color(0xff00513f),
          Color(0xfff4fbf8),
          Color(0xffa9d6c5),
          Color(0xffa6f08c),
          Color(0xffa6f08c),
          Color(0xff00281f),
          Color(0xff36c99a),
          Color(0xff00281f)),
      _ => const _Palette(
          Color(0xff003d30),
          Color(0xff005c46),
          Color(0xfff4fbf8),
          Color(0xffbfe3d5),
          Color(0xff36c99a),
          Color(0xff36c99a),
          Color(0xff00281f),
          Color(0xfff2f7f4),
          Color(0xff0f2a23)),
    };

/// Exact-size (1080 wide) native poster artwork. Rendered identically in the
/// editor, the Approval Center and PNG/JPG export. Text scaling from the
/// device is deliberately ignored so exports are deterministic; legibility
/// is protected by text limits and scale-down autofit instead of clipping.
class MarketingPosterArtwork extends StatelessWidget {
  const MarketingPosterArtwork({
    super.key,
    required this.design,
    this.image,
    this.watermark = true,
  });

  final PosterDesign design;
  final Uint8List? image;
  final bool watermark;

  @override
  Widget build(BuildContext context) {
    final (w, h) = design.pixels;
    final p = _palette(design.background);
    final hasImage = image != null && image!.isNotEmpty;
    final pos = design.imagePosition;
    final mq = MediaQuery.maybeOf(context) ?? const MediaQueryData();
    Widget content = _content(p, w.toDouble(), h.toDouble(),
        hasImage && pos == 'background');
    if (hasImage && pos == 'top') {
      content = Column(children: [
        SizedBox(
            height: h * (design.size == 'square' ? 0.34 : 0.38),
            width: double.infinity,
            child: _img()),
        Expanded(child: content),
      ]);
    } else if (hasImage && pos == 'right') {
      content = Row(children: [
        Expanded(flex: 11, child: content),
        Expanded(flex: 9, child: SizedBox.expand(child: _img())),
      ]);
    }
    return MediaQuery(
      data: mq.copyWith(textScaler: TextScaler.noScaling),
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: SizedBox(
          width: w.toDouble(),
          height: h.toDouble(),
          child: ClipRect(
            child: Stack(fit: StackFit.expand, children: [
              DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [p.bg, p.bg2]),
                ),
              ),
              if (hasImage && pos == 'background') ...[
                _img(),
                ColoredBox(color: p.bg.withValues(alpha: 0.78)),
              ],
              Positioned(
                right: -w * 0.18,
                bottom: -w * 0.22,
                child: _ring(w * 0.7, p.accent.withValues(alpha: 0.16)),
              ),
              Positioned(
                left: -w * 0.12,
                top: h * 0.42,
                child: _ring(w * 0.28, p.accent.withValues(alpha: 0.10)),
              ),
              content,
              if (watermark) _watermark(w.toDouble(), h.toDouble()),
            ]),
          ),
        ),
      ),
    );
  }

  Widget _ring(double size, Color c) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
            shape: BoxShape.circle, border: Border.all(color: c, width: 56)),
      );

  Widget _img() => Image.memory(image!,
      fit: BoxFit.cover,
      gaplessPlayback: true,
      errorBuilder: (_, __, ___) => const ColoredBox(
          color: Color(0xff0b4a3a),
          child: Center(
              child: Text('Image unavailable',
                  style: TextStyle(color: Colors.white, fontSize: 32)))));

  Widget _logo(_Palette p) {
    if (design.logo == 'hidden') return const SizedBox.shrink();
    final row = Row(mainAxisSize: MainAxisSize.min, children: [
      Container(
        width: 92,
        height: 92,
        padding: const EdgeInsets.all(6),
        decoration: BoxDecoration(
            color: const Color(0xfff4fbf8),
            borderRadius: BorderRadius.circular(24)),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(18),
          child: Image.asset('assets/image/servicepay_logo.png',
              fit: BoxFit.cover,
              errorBuilder: (_, __, ___) => const SizedBox.shrink()),
        ),
      ),
      const SizedBox(width: 20),
      Text('ServicePay',
          style: TextStyle(
              color: p.ink,
              fontSize: 44,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.5)),
    ]);
    return Align(
      alignment: switch (design.logo) {
        'center' => Alignment.center,
        'right' => Alignment.centerRight,
        _ => Alignment.centerLeft,
      },
      child: row,
    );
  }

  double _headlineSize(double h) {
    final n = design.headline.trim().length;
    var base = h >= 1800 ? 112.0 : (h >= 1300 ? 100.0 : 90.0);
    if (n > 110) {
      base *= 0.66;
    } else if (n > 60) {
      base *= 0.8;
    }
    return base;
  }

  double _messageSize() {
    final n = design.message.trim().length;
    if (n > 500) return 30;
    if (n > 240) return 34;
    return 40;
  }

  String get _eyebrow =>
      design.hausa ? 'KAMFEN SERVICEPAY' : 'SERVICEPAY CAMPAIGN';
  String get _contactLabel => design.hausa ? 'Tuntube mu' : 'Contact';

  Widget _cta(_Palette p, {Color? bg, Color? ink}) => design.cta.trim().isEmpty
      ? const SizedBox.shrink()
      : Container(
          padding: const EdgeInsets.symmetric(horizontal: 44, vertical: 24),
          decoration: BoxDecoration(
              color: bg ?? p.ctaBg, borderRadius: BorderRadius.circular(80)),
          child: Text(design.cta.trim(),
              textAlign: TextAlign.center,
              style: TextStyle(
                  color: ink ?? p.ctaInk,
                  fontSize: 40,
                  fontWeight: FontWeight.w800,
                  height: 1.15)),
        );

  Widget _contact(Color color, TextAlign align) => design.contact.trim().isEmpty
      ? const SizedBox.shrink()
      : Text('$_contactLabel: ${design.contact.trim()}',
          textAlign: align,
          style: TextStyle(
              color: color,
              fontSize: 32,
              fontWeight: FontWeight.w600,
              height: 1.3));

  /// Scale-down autofit: the block shrinks as a whole rather than clipping.
  Widget _fit(Widget column, Alignment align) => LayoutBuilder(
        builder: (context, c) => FittedBox(
          fit: BoxFit.scaleDown,
          alignment: align,
          child: SizedBox(width: c.maxWidth, child: column),
        ),
      );

  Widget _content(_Palette p, double w, double h, bool overImage) {
    final pad = w * 0.078;
    final headline = design.headline.trim().isEmpty
        ? (design.hausa ? 'Babban take' : 'Your headline')
        : design.headline.trim();
    final hs = _headlineSize(h);
    final message = design.message.trim();
    switch (design.template) {
      case 'split':
        return Column(children: [
          Expanded(
            flex: 11,
            child: Padding(
              padding: EdgeInsets.fromLTRB(pad, pad, pad, pad * 0.6),
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _logo(p),
                    SizedBox(height: pad * 0.6),
                    Expanded(
                      child: _fit(
                          Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(_eyebrow,
                                    style: TextStyle(
                                        color: p.accent,
                                        fontSize: 28,
                                        letterSpacing: 6,
                                        fontWeight: FontWeight.w800)),
                                const SizedBox(height: 18),
                                Text(headline,
                                    style: TextStyle(
                                        color: p.ink,
                                        fontSize: hs,
                                        height: 1.04,
                                        letterSpacing: -1.5,
                                        fontWeight: FontWeight.w900)),
                              ]),
                          Alignment.bottomLeft),
                    ),
                  ]),
            ),
          ),
          Expanded(
            flex: 9,
            child: Container(
              width: double.infinity,
              margin: EdgeInsets.fromLTRB(pad * 0.5, 0, pad * 0.5, pad * 0.5),
              padding: EdgeInsets.all(pad * 0.75),
              decoration: BoxDecoration(
                  color: p.panel, borderRadius: BorderRadius.circular(44)),
              child: _fit(
                  Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (message.isNotEmpty) ...[
                          Text(message,
                              style: TextStyle(
                                  color: p.panelInk,
                                  fontSize: _messageSize(),
                                  height: 1.4)),
                          const SizedBox(height: 32),
                        ],
                        _cta(p,
                            bg: const Color(0xff003d30),
                            ink: const Color(0xfff4fbf8)),
                        const SizedBox(height: 24),
                        _contact(const Color(0xff1d5a49), TextAlign.left),
                      ]),
                  Alignment.topLeft),
            ),
          ),
        ]);
      case 'editorial':
        return Padding(
          padding: EdgeInsets.all(pad),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            _logo(p),
            SizedBox(height: pad * 0.7),
            Expanded(
              child: _fit(
                  Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(width: 140, height: 12, color: p.accent),
                        const SizedBox(height: 36),
                        Text(_eyebrow,
                            style: TextStyle(
                                color: p.sub,
                                fontSize: 28,
                                letterSpacing: 6,
                                fontWeight: FontWeight.w700)),
                        const SizedBox(height: 20),
                        Text(headline,
                            style: TextStyle(
                                color: p.ink,
                                fontFamily: 'serif',
                                fontSize: hs * 1.02,
                                height: 1.06,
                                fontWeight: FontWeight.w700)),
                        if (message.isNotEmpty) ...[
                          const SizedBox(height: 36),
                          Container(
                            padding: const EdgeInsets.only(left: 28),
                            decoration: BoxDecoration(
                                border: Border(
                                    left: BorderSide(
                                        color: p.accent, width: 6))),
                            child: Text(message,
                                style: TextStyle(
                                    color: p.sub,
                                    fontSize: _messageSize(),
                                    height: 1.45)),
                          ),
                        ],
                        const SizedBox(height: 44),
                        _cta(p),
                        const SizedBox(height: 26),
                        _contact(p.sub, TextAlign.left),
                      ]),
                  Alignment.bottomLeft),
            ),
          ]),
        );
      default:
        return Padding(
          padding: EdgeInsets.all(pad),
          child: Column(children: [
            _logo(p),
            SizedBox(height: pad * 0.5),
            Expanded(
              child: _fit(
                  Column(mainAxisSize: MainAxisSize.min, children: [
                    Text(_eyebrow,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                            color: p.accent,
                            fontSize: 28,
                            letterSpacing: 6,
                            fontWeight: FontWeight.w800)),
                    const SizedBox(height: 24),
                    Text(headline,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                            color: p.ink,
                            fontSize: hs,
                            height: 1.04,
                            letterSpacing: -1.5,
                            fontWeight: FontWeight.w900)),
                    if (message.isNotEmpty) ...[
                      const SizedBox(height: 36),
                      Text(message,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                              color: overImage ? p.ink : p.sub,
                              fontSize: _messageSize(),
                              height: 1.42)),
                    ],
                    const SizedBox(height: 48),
                    _cta(p),
                    const SizedBox(height: 26),
                    _contact(p.sub, TextAlign.center),
                  ]),
                  Alignment.center),
            ),
          ]),
        );
    }
  }

  Widget _watermark(double w, double h) => IgnorePointer(
        child: Stack(fit: StackFit.expand, children: [
          Center(
            child: Transform.rotate(
              angle: -0.5,
              child: Text('DRAFT',
                  style: TextStyle(
                      color: const Color(0xffffffff).withValues(alpha: 0.16),
                      fontSize: w * 0.26,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 18)),
            ),
          ),
          Align(
            alignment: Alignment.bottomCenter,
            child: Container(
              width: double.infinity,
              color: const Color(0xff9a6a00).withValues(alpha: 0.92),
              padding: const EdgeInsets.symmetric(vertical: 14),
              child: const Text('DRAFT - NOT APPROVED FOR PUBLICATION',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                      color: Color(0xfffffaf0),
                      fontSize: 26,
                      letterSpacing: 3,
                      fontWeight: FontWeight.w800)),
            ),
          ),
        ]),
      );
}

/// Scales full-size artwork into any box for on-screen preview while the
/// RepaintBoundary keeps the exact pixel size for export.
class MarketingPosterFrame extends StatelessWidget {
  const MarketingPosterFrame({
    super.key,
    required this.design,
    this.image,
    this.watermark = true,
    this.boundaryKey,
  });
  final PosterDesign design;
  final Uint8List? image;
  final bool watermark;
  final GlobalKey? boundaryKey;

  @override
  Widget build(BuildContext context) {
    final (w, h) = design.pixels;
    return AspectRatio(
      aspectRatio: w / h,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(6),
          boxShadow: const [
            BoxShadow(
                color: Color(0x33003d30), blurRadius: 24, offset: Offset(0, 10))
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: FittedBox(
            fit: BoxFit.contain,
            child: RepaintBoundary(
              key: boundaryKey,
              child: MarketingPosterArtwork(
                  design: design, image: image, watermark: watermark),
            ),
          ),
        ),
      ),
    );
  }
}

/// Captures the exact-size PNG for the poster wrapped by [boundaryKey].
Future<Uint8List> capturePosterPng(GlobalKey boundaryKey, PosterDesign design) async {
  final ctx = boundaryKey.currentContext;
  final ro = ctx?.findRenderObject();
  if (ro is! RenderRepaintBoundary) {
    throw StateError('Poster preview is not ready to export yet.');
  }
  final (w, h) = design.pixels;
  final logical = ro.size;
  final ratio = w / logical.width;
  final ui.Image img = await ro.toImage(pixelRatio: ratio);
  try {
    if (img.width != w || img.height != h) {
      throw StateError(
          'Rendered poster was ${img.width} x ${img.height}, expected $w x $h.');
    }
    final data = await img.toByteData(format: ui.ImageByteFormat.png);
    if (data == null) throw StateError('Poster could not be encoded.');
    return data.buffer.asUint8List();
  } finally {
    img.dispose();
  }
}
