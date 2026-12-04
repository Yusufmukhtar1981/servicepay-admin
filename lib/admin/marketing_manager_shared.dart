import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';

import 'marketing_api.dart';

/// Official ServicePay brand tokens for the native Marketing Manager.
abstract final class MmColors {
  static const forest = Color(0xff003d30);
  static const forestDeep = Color(0xff00281f);
  static const green = Color(0xff36c99a);
  static const greenSoft = Color(0xffd7f4e9);
  static const paper = Color(0xfff2f7f4);
  static const card = Color(0xfffbfdfc);
  static const line = Color(0xffd5e5dd);
  static const ink = Color(0xff0f2a23);
  static const muted = Color(0xff587067);
  static const amber = Color(0xff9a6a00);
  static const amberSoft = Color(0xfffcf1d6);
  static const red = Color(0xffa3342b);
  static const redSoft = Color(0xfffbe4e1);
}

Map<String, dynamic> mmMap(dynamic v) =>
    v is Map ? Map<String, dynamic>.from(v) : <String, dynamic>{};
List<Map<String, dynamic>> mmMaps(dynamic v) => v is List
    ? v.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList()
    : <Map<String, dynamic>>[];
String mmText(dynamic v, [String fallback = '']) =>
    v == null || '$v'.trim().isEmpty ? fallback : '$v'.trim();
int mmInt(dynamic v) => int.tryParse('$v') ?? 0;
String mmId(Map<String, dynamic> r) => mmText(r['_id'] ?? r['id']);
String mmCreator(Map<String, dynamic> r) {
  final c = r['createdBy'];
  if (c is Map) return mmText(c['_id'] ?? c['id']);
  return mmText(c);
}

String mmPretty(String v) => v
    .toLowerCase()
    .split('_')
    .map((p) => p.isEmpty ? p : '${p[0].toUpperCase()}${p.substring(1)}')
    .join(' ');

String mmDate(dynamic v) {
  final d = DateTime.tryParse(mmText(v));
  if (d == null) return 'Not set';
  final l = d.toLocal();
  String two(int n) => n.toString().padLeft(2, '0');
  return '${l.year}-${two(l.month)}-${two(l.day)} ${two(l.hour)}:${two(l.minute)}';
}

/// 16-100 chars of [A-Za-z0-9_-].
String mmIdempotencyKey(String prefix) {
  final r = Random.secure();
  final suffix =
      List.generate(20, (_) => r.nextInt(36).toRadixString(36)).join();
  return '${prefix}_${DateTime.now().microsecondsSinceEpoch}_$suffix';
}

bool mmIsAuthFailure(Object e) =>
    (e is MarketingApiException && e.isAuthFailure) ||
    '$e'.contains('Admin session was not found');

/// A failure where the server may or may not have completed the work.
bool mmIsAmbiguous(Object e) =>
    e is TimeoutException ||
    (e is MarketingApiException && e.statusCode >= 500) ||
    e is! MarketingApiException;

String mmSafeError(Object e) {
  if (mmIsAuthFailure(e)) {
    return 'Your session no longer has access. Sign in again with an administrator account.';
  }
  if (e is TimeoutException) {
    return 'The request timed out. It may still have completed, so refresh before trying again.';
  }
  if (e is MarketingApiException) {
    if (e.statusCode == 409) {
      return 'This record changed since you opened it. Refresh and try again.';
    }
    if (e.statusCode >= 400 &&
        e.statusCode < 500 &&
        e.message.isNotEmpty &&
        e.message.length < 220) {
      return e.message;
    }
    return 'The marketing service is unavailable right now. Try again shortly.';
  }
  return 'The request could not be completed. Check your connection and try again.';
}

class MmPanel extends StatelessWidget {
  const MmPanel(
      {super.key, required this.child, this.padding = 16, this.color});
  final Widget child;
  final double padding;
  final Color? color;
  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        padding: EdgeInsets.all(padding),
        decoration: BoxDecoration(
          color: color ?? MmColors.card,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: MmColors.line),
        ),
        child: child,
      );
}

class MmHeading extends StatelessWidget {
  const MmHeading(this.title, this.subtitle, {super.key, this.trailing});
  final String title;
  final String subtitle;
  final Widget? trailing;
  @override
  Widget build(BuildContext context) {
    final text =
        Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(title,
          style: const TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w800,
              color: MmColors.ink,
              letterSpacing: -0.3)),
      const SizedBox(height: 4),
      Text(subtitle,
          style: const TextStyle(
              fontSize: 13, color: MmColors.muted, height: 1.4)),
    ]);
    if (trailing == null) return text;
    return Wrap(
      spacing: 12,
      runSpacing: 10,
      crossAxisAlignment: WrapCrossAlignment.end,
      alignment: WrapAlignment.spaceBetween,
      children: [
        ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560), child: text),
        trailing!
      ],
    );
  }
}

class MmStatus extends StatelessWidget {
  const MmStatus(this.status, {super.key});
  final String status;
  @override
  Widget build(BuildContext context) {
    final s = status.toUpperCase();
    final (bg, fg) = switch (s) {
      'APPROVED' || 'PUBLISHED' || 'CONSENTED' || 'CONNECTED' => (
          MmColors.greenSoft,
          MmColors.forest
        ),
      'SUBMITTED' || 'NEW' => (MmColors.amberSoft, MmColors.amber),
      'REJECTED' || 'REVOKED' || 'NOT_CONNECTED' => (
          MmColors.redSoft,
          MmColors.red
        ),
      _ => (const Color(0xffe6ece9), MmColors.muted),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration:
          BoxDecoration(color: bg, borderRadius: BorderRadius.circular(20)),
      child: Text(mmPretty(s.isEmpty ? 'UNKNOWN' : s),
          style: TextStyle(
              color: fg,
              fontSize: 11,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.3)),
    );
  }
}

class MmNotice extends StatelessWidget {
  const MmNotice(this.message, {super.key, this.error = false, this.action});
  final String message;
  final bool error;
  final Widget? action;
  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: error ? MmColors.redSoft : MmColors.greenSoft,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(error ? Icons.error_outline : Icons.info_outline,
                size: 18, color: error ? MmColors.red : MmColors.forest),
            const SizedBox(width: 8),
            Expanded(
                child: Text(message,
                    style: TextStyle(
                        color: error ? MmColors.red : MmColors.forest,
                        fontSize: 13,
                        height: 1.4))),
          ]),
          if (action != null) ...[const SizedBox(height: 8), action!],
        ]),
      );
}

class MmSkeleton extends StatelessWidget {
  const MmSkeleton({super.key, this.rows = 4});
  final int rows;
  @override
  Widget build(BuildContext context) => Column(children: [
        for (var i = 0; i < rows; i++)
          Container(
            height: 74,
            margin: const EdgeInsets.only(bottom: 10),
            decoration: BoxDecoration(
              color: const Color(0xffe3ede8),
              borderRadius: BorderRadius.circular(14),
            ),
          ),
      ]);
}

ButtonStyle mmPrimary() => FilledButton.styleFrom(
      backgroundColor: MmColors.forest,
      foregroundColor: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
    );
