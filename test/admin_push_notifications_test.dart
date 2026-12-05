import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:servicepay_app/admin/admin_notifications_screen.dart';
import 'package:servicepay_app/admin/admin_push_api.dart';

const _base = 'https://test.local/push';

Map<String, dynamic> _campaign(String id, {String status = 'PENDING'}) => {
      'id': id,
      'title': 'Title $id',
      'message': 'Body',
      'audience': {'kind': 'ALL_CUSTOMERS'},
      'status': status,
      'recipientCount': 12,
      'createdAt': '2025-03-04T10:00:00Z',
      'senderName': 'Amaka Obi',
    };

class _Server {
  _Server({this.deliveryEnabled = true, this.canSend = true, this.canView = true});
  bool deliveryEnabled;
  bool canSend;
  bool canView;
  bool capsForbidden = false;
  bool timeoutNextCampaign = false;
  Completer<void>? previewBarrier;
  final List<Map<String, dynamic>> posts = [];
  final List<Uri> gets = [];

  MockClient client() => MockClient((req) async {
        expect(req.headers['Authorization'], 'Bearer tok');
        final path = req.url.path.replaceFirst('/push/', '');
        http.Response ok(Object b, [int s = 200]) =>
            http.Response(jsonEncode(b), s);
        if (req.method == 'GET') gets.add(req.url);
        if (path == 'capabilities') {
          if (capsForbidden) {
            return ok({'success': false, 'message': 'Forbidden'}, 403);
          }
          return ok({
            'success': true,
            'deliveryEnabled': deliveryEnabled,
            'canSend': canSend,
            'canView': canView,
            'scheduling': false,
          });
        }
        if (path == 'customers') {
          return ok({
            'success': true,
            'customers': [
              {'id': 'u1', 'fullName': 'Chidi Eze', 'email': 'c@x.ng', 'phone': '0803', 'status': 'ACTIVE'},
              {'id': 'u2', 'fullName': 'Halima Bello', 'email': 'h@x.ng', 'phone': '0805', 'status': 'ACTIVE'},
            ],
            'total': 2, 'page': 1, 'limit': 20,
          });
        }
        if (path == 'preview') {
          final b = jsonDecode(req.body) as Map;
          posts.add({'path': path, ...Map<String, dynamic>.from(b)});
          final aud = b['audience'] as Map;
          final ids = (aud['userIds'] as List?) ?? [];
          await previewBarrier?.future;
          return ok({'success': true, 'count': aud['kind'] == 'SELECTED_CUSTOMERS' ? ids.length : 347});
        }
        if (path == 'campaigns' && req.method == 'POST') {
          final b = jsonDecode(req.body) as Map;
          posts.add({'path': path, ...Map<String, dynamic>.from(b)});
          if (timeoutNextCampaign) {
            timeoutNextCampaign = false;
            throw TimeoutException('slow');
          }
          return ok({'success': true, 'campaign': _campaign('c9')}, 202);
        }
        if (path == 'campaigns') {
          return ok({'success': true, 'campaigns': [_campaign('c1', status: 'ACCEPTED')], 'total': 1, 'page': 1, 'limit': 20});
        }
        if (path == 'campaigns/c1') {
          return ok({
            'success': true,
            'campaign': _campaign('c1', status: 'ACCEPTED'),
            'statistics': {
              'notifications': [{'state': 'ACCEPTED', 'count': 10}, {'state': 'SKIPPED', 'count': 2}],
              'provider': [{'state': 'FAILED', 'count': 1}],
            },
            'recipients': [{'userId': 'u1', 'notificationId': 'n1', 'state': 'ACCEPTED'}],
          });
        }
        return ok({'success': false, 'message': 'Not found'}, 404);
      });
}

Future<_Server> _pump(WidgetTester tester, _Server s,
    {Size size = const Size(1400, 1800)}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final api = AdminPushApi(
      client: s.client(), tokenProvider: () async => 'tok', baseUrl: _base);
  await tester.pumpWidget(
      MaterialApp(home: AdminNotificationsScreen(api: api)));
  await tester.pumpAndSettle();
  return s;
}

Future<void> _fill(WidgetTester t) async {
  await t.enterText(find.byKey(const Key('push-title')), 'Service update');
  await t.enterText(find.byKey(const Key('push-message')), 'Maintenance tonight.');
  await t.pump();
}

ButtonStyleButton _sendButton(WidgetTester t) =>
    t.widget<ButtonStyleButton>(find.byKey(const Key('push-send')));

void main() {
  testWidgets('delivery disabled blocks sending with explanation', (t) async {
    await _pump(t, _Server(deliveryEnabled: false));
    expect(find.byKey(const Key('push-delivery-blocked')), findsOneWidget);
    await _fill(t);
    await t.tap(find.byKey(const Key('push-preview')));
    await t.pumpAndSettle();
    expect(find.text('Estimated recipients: 347'), findsOneWidget);
    expect(_sendButton(t).onPressed, isNull);
  });

  testWidgets('preview then explicit confirmation sends with stable key',
      (t) async {
    final s = await _pump(t, _Server());
    await _fill(t);
    expect(_sendButton(t).onPressed, isNull);
    await t.tap(find.byKey(const Key('push-preview')));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('push-visual-preview')), findsOneWidget);
    await t.tap(find.byKey(const Key('push-send')));
    await t.pumpAndSettle();
    expect(find.text('Confirm push campaign'), findsOneWidget);
    expect(s.posts.where((p) => p['path'] == 'campaigns'), isEmpty);
    await t.tap(find.byKey(const Key('push-confirm-send')));
    await t.pumpAndSettle();
    final sent = s.posts.where((p) => p['path'] == 'campaigns').toList();
    expect(sent, hasLength(1));
    expect(sent.single['confirmation'], true);
    expect((sent.single['idempotencyKey'] as String).length, 32);
    expect(find.byKey(const Key('push-compose-notice')), findsOneWidget);
    expect(find.textContaining('Delivery is not confirmed'), findsOneWidget);
  });

  testWidgets('timeout preserves key, locks edits, retry reuses same body',
      (t) async {
    final s = await _pump(t, _Server()..timeoutNextCampaign = true);
    await _fill(t);
    await t.tap(find.byKey(const Key('push-preview')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('push-send')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('push-confirm-send')));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('push-retry-same')), findsOneWidget);
    expect(t.widget<TextField>(find.byKey(const Key('push-title'))).enabled, isFalse);
    await t.tap(find.byKey(const Key('push-retry-same')));
    await t.pumpAndSettle();
    final sent = s.posts.where((p) => p['path'] == 'campaigns').toList();
    expect(sent, hasLength(2));
    expect(jsonEncode(sent[0]), jsonEncode(sent[1]));
  });

  testWidgets('selected customers audience sends checked ids', (t) async {
    final s = await _pump(t, _Server());
    await _fill(t);
    await t.tap(find.byKey(const Key('push-audience-SELECTED_CUSTOMERS')));
    await t.pumpAndSettle();
    expect(find.text('Halima Bello'), findsOneWidget);
    await t.tap(find.byKey(const Key('push-customer-u2')));
    await t.pump();
    await t.tap(find.byKey(const Key('push-preview')));
    await t.pumpAndSettle();
    expect(find.text('Estimated recipients: 1'), findsOneWidget);
    final p = s.posts.lastWhere((p) => p['path'] == 'preview');
    expect(p['audience'], {'kind': 'SELECTED_CUSTOMERS', 'userIds': ['u2']});
  });

  testWidgets('history shows campaign and detail statistics', (t) async {
    await _pump(t, _Server());
    expect(find.text('Title c1'), findsOneWidget);
    await t.tap(find.byKey(const Key('push-campaign-c1')));
    await t.pumpAndSettle();
    expect(find.text('ACCEPTED: 10'), findsOneWidget);
    expect(find.text('FAILED: 1'), findsOneWidget);
    expect(find.textContaining('not measurable'), findsWidgets);
  });

  testWidgets('backend 403 shows no data', (t) async {
    final s = await _pump(t, _Server()..capsForbidden = true);
    expect(find.text('Push notifications unavailable'), findsOneWidget);
    expect(find.byKey(const Key('push-title')), findsNothing);
    expect(s.gets.where((u) => u.path.endsWith('campaigns')), isEmpty);
  });

  testWidgets('canView false hides everything', (t) async {
    await _pump(t, _Server(canView: false, canSend: false));
    expect(find.byKey(const Key('push-title')), findsNothing);
    expect(find.text('Title c1'), findsNothing);
  });
  testWidgets('phone layout previews safely without enabling blocked sends', (t) async {
    await _pump(t, _Server(deliveryEnabled: false), size: const Size(390, 844));
    await _fill(t);
    await t.ensureVisible(find.byKey(const Key('push-preview')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('push-preview')));
    await t.pumpAndSettle();
    expect(find.text('Estimated recipients: 347'), findsOneWidget);
    expect(_sendButton(t).onPressed, isNull);
    expect(t.takeException(), isNull);
  });
  testWidgets('editing during preview cannot enable send with a stale preview', (t) async {
    final server = _Server()..previewBarrier = Completer<void>();
    await _pump(t, server);
    await _fill(t);
    await t.tap(find.byKey(const Key('push-preview')));
    await t.pump();
    await t.enterText(find.byKey(const Key('push-title')), 'Updated draft');
    server.previewBarrier!.complete();
    await t.pumpAndSettle();
    expect(_sendButton(t).onPressed, isNull);
    expect(find.textContaining('draft changed'), findsOneWidget);
  });
}
