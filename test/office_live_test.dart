import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:servicepay_app/admin/office_live/office_live_api.dart';
import 'package:servicepay_app/admin/office_live/office_live_screen.dart';
import 'package:servicepay_app/admin/login_screen.dart';
import 'package:servicepay_app/admin/main_navigation.dart';
import 'package:servicepay_app/admin/admin_permissions.dart';
import 'package:shared_preferences/shared_preferences.dart';

Map<String, dynamic> point(String l, int t) => <String, dynamic>{
      'label': l,
      'transactions': t,
      'volume': t * 1250.5,
      'successful': t,
      'failed': 0,
      'pending': 0,
    };

Map<String, dynamic> envelope({bool empty = false}) => <String, dynamic>{
      'success': true,
      'data': <String, dynamic>{
        'asOf': '2025-03-04T09:15:00Z',
        'timezone': 'Africa/Lagos',
        'refreshAfterSeconds': 25,
        'commissionQueue': <String, dynamic>{
          'available': true,
          'status': 'WAITING',
          'pending': 3,
          'processing': 1,
          'completed': 45,
          'failed': 0,
          'reversalPending': 0,
          'companyVerificationPending': 2,
          'windowStart': '2025-03-01T00:00:00Z',
          'lastProcessedAt': '2025-03-04T09:14:00Z',
          'recentErrors': <dynamic>[],
        },
        'coverage': <String, dynamic>{
          'start': '2025-03-03T23:00:00Z',
          'end': '2025-03-04T09:15:00Z',
          'transactionBasis': 'createdAt',
        },
        'kpis': <String, dynamic>{
          'todayTransactions': empty ? 0 : 1873,
          'volume': empty ? 0 : 48213907.25,
          'successfulVolume': empty ? 0 : 46110022.5,
          'successful': empty ? 0 : 1790,
          'failed': empty ? 0 : 41,
          'pending': empty ? 0 : 33,
          'refunded': empty ? 0 : 6,
          'other': empty ? 0 : 3,
          'successRate': empty ? null : 95.57,
          'registeredCustomers': 120344,
          'activeCustomers30d': 18211,
          'newCustomersToday': 0,
        },
        'revenue': <String, dynamic>{
          'knownAmount': empty ? null : 611234.4,
          'complete': false,
          'knownTransactions': 1500,
          'confirmedTransactions': 1500,
          'unverifiedTransactions': 290,
          'asOf': '2025-03-04T09:15:00Z',
        },
        'trends': <String, dynamic>{
          'hourly': empty
              ? <dynamic>[]
              : List<dynamic>.generate(24, (i) => point('${i}h', i * 3)),
          'daily': <dynamic>[],
          'weekly': <dynamic>[],
          'monthly': <dynamic>[],
        },
        'services': empty
            ? <dynamic>[]
            : <dynamic>[
                <String, dynamic>{
                  'serviceType': 'AIRTIME',
                  'count': 900,
                  'volume': 9000000,
                  'successful': 880,
                  'failed': 10,
                  'pending': 10,
                  'refunded': 0,
                  'other': 0,
                }
              ],
        'virtualAccounts': <String, dynamic>{
          'assigned': 100,
          'pending': 4,
          'failed': 1,
          'notCreated': 7,
          'other': 0,
        },
        'staff': empty
            ? <dynamic>[]
            : <dynamic>[
                <String, dynamic>{
                  'label': 'Amaka Obi',
                  'role': 'MARKETING_OFFICER',
                  'transactions': 120,
                  'volume': 450000,
                  'registrations': 9,
                  'targets': <dynamic>[
                    <String, dynamic>{
                      'metric': 'newCustomers',
                      'target': 15,
                      'actual': 9
                    },
                  ],
                },
                <String, dynamic>{
                  'label': 'Tunde Bello',
                  'role': 'STAFF',
                  'transactions': 40,
                  'volume': 90000,
                  'registrations': 2,
                  'targets': <dynamic>[],
                },
              ],
        'recent': <dynamic>[],
        'health': <String, dynamic>{
          'api': 'AVAILABLE',
          'database': 'AVAILABLE',
          'databaseQueryMs': 12,
          'providers': <dynamic>[
            <String, dynamic>{
              'name': 'VTPASS',
              'status': 'NOT_PROBED',
              'lastActivityAt': null,
              'successful': 3,
              'failed': 0,
              'pending': 0,
            }
          ],
          'recordedServerErrors15m': 0,
          'openCriticalAlerts': 0,
        },
        'alerts': <dynamic>[],
      },
    };

OfficeLiveApi apiWith(MockClient client) => OfficeLiveApi(
      client: client,
      baseUrl: 'https://x.test/api',
      store: OfficeLiveSessionStore(),
    );

Future<void> pumpScreen(WidgetTester tester, OfficeLiveApi api,
    {Size size = const Size(1366, 900), bool scoped = false}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(
    home: OfficeLiveScreen(
      api: api,
      scoped: scoped,
      onSignIn: () {},
      onBackToAdmin: () {},
    ),
  ));
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{
        'auth_token': 'admin-jwt',
      }));

  testWidgets(
      'direct office URL returns to Office Live after ordinary Admin sign-in',
      (tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await tester.pumpWidget(const MaterialApp(home: OfficeLiveEntry()));
    await tester.pumpAndSettle();
    final login =
        tester.widget<AdminLoginScreen>(find.byType(AdminLoginScreen));
    expect(login.afterSignIn, isNotNull);
    expect(login.afterSignIn!(tester.element(find.byType(AdminLoginScreen))),
        isA<OfficeLiveEntry>());
    await tester.pumpWidget(const SizedBox.shrink());
  });
  test(
      'office menu is Head Office only and does not change ordinary staff destinations',
      () {
    expect(
        AdminMainNavigation.visibleDestinationLabels(
            const AdminAccess(role: 'HEAD_OFFICE', permissions: <String>{})),
        contains('Office Live Display'));
    expect(
        AdminMainNavigation.visibleDestinationLabels(
            const AdminAccess(role: 'STAFF', permissions: <String>{'*'})),
        isNot(contains('Office Live Display')));
  });

  group('API', () {
    test(
        'commission monitoring parses jobs without treating them as paid money',
        () {
      final OfficeLiveCommissionQueue q =
          OfficeLiveSnapshot.fromEnvelope(envelope()).commissionQueue;
      expect(q.available, isTrue);
      expect(q.pending, 3);
      expect(q.processing, 1);
      expect(q.completed, 45);
      expect(q.failed, 0);
      expect(q.companyVerificationPending, 2);
      expect(q.windowStart, isNotNull);
      final Map<String, dynamic> older = envelope();
      (older['data'] as Map<String, dynamic>).remove('commissionQueue');
      expect(OfficeLiveSnapshot.fromEnvelope(older).commissionQueue.available,
          isFalse);
    });
    test(
        'unknown target progress stays unavailable and provider configuration is not connectivity',
        () {
      final OfficeLiveTarget target = OfficeLiveTarget(<String, dynamic>{
        'metric': 'transactions',
        'target': 100,
        'actual': null,
      });
      expect(target.actual, isNull);
      final OfficeLiveProvider provider = OfficeLiveProvider(<String, dynamic>{
        'name': 'TELECOM_ABODE',
        'status': 'NOT_PROBED',
        'configuredServices': <Map<String, dynamic>>[
          <String, dynamic>{'service': 'DATA', 'enabled': true, 'primary': true}
        ],
      });
      expect(provider.status, 'NOT_PROBED');
      expect(provider.configuredServices.single, 'DATA: enabled (primary)');
    });
    test('parses contract shape and keeps naira amounts unscaled', () {
      final OfficeLiveSnapshot s = OfficeLiveSnapshot.fromEnvelope(envelope());
      expect(s.kpis.volume, 48213907.25);
      expect(s.revenue.complete, isFalse);
      expect(s.trends['hourly'], hasLength(24));
      expect(s.staff.first.targets.single.metric, 'newCustomers');
      expect(s.health.providers.single.status, 'NOT_PROBED');
    });

    test('rejects malformed envelopes', () {
      expect(() => OfficeLiveSnapshot.fromEnvelope(<String, dynamic>{}),
          throwsFormatException);
    });

    test('uses bearer token, not URL', () async {
      late http.Request seen;
      final OfficeLiveApi api = apiWith(MockClient((r) async {
        seen = r;
        return http.Response(jsonEncode(envelope()), 200);
      }));
      await api.fetchSnapshot();
      expect(
          seen.url.toString(), 'https://x.test/api/admin/office-live/snapshot');
      expect(seen.headers['Authorization'], 'Bearer admin-jwt');
    });

    test('display session persists then signs out admin', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        'auth_token': 'admin-jwt',
        'accessToken': 'x',
        'user_role': 'HEAD_OFFICE',
        'user_email': 'a@b.c',
      });
      final OfficeLiveApi api = apiWith(MockClient((r) async {
        expect(r.method, 'POST');
        return http.Response(
            jsonEncode(<String, dynamic>{
              'success': true,
              'data': <String, dynamic>{
                'token': 'scoped-jwt',
                'expiresAt': DateTime.now()
                    .toUtc()
                    .add(const Duration(hours: 8))
                    .toIso8601String(),
              }
            }),
            200);
      }));
      await api.startDisplaySession();
      final SharedPreferences p = await SharedPreferences.getInstance();
      expect(p.getString(officeLiveDisplayTokenKey), 'scoped-jwt');
      expect(p.getString('auth_token'), isNull);
      expect(p.getString('accessToken'), isNull);
      expect(p.getString('user_role'), isNull);
      final OfficeLiveCredential? c = await api.store.load();
      expect(c?.scoped, isTrue);
    });

    test('failed mint keeps admin signed in', () async {
      final OfficeLiveApi api =
          apiWith(MockClient((_) async => http.Response('{}', 500)));
      await expectLater(
          api.startDisplaySession(), throwsA(isA<OfficeLiveException>()));
      final SharedPreferences p = await SharedPreferences.getInstance();
      expect(p.getString('auth_token'), 'admin-jwt');
      expect(p.getString(officeLiveDisplayTokenKey), isNull);
    });

    test('expired display token is discarded', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        officeLiveDisplayTokenKey: 'old',
        officeLiveDisplayExpiresAtKey: '2000-01-01T00:00:00Z',
      });
      expect(await OfficeLiveSessionStore().load(), isNull);
    });
  });

  group('Screen', () {
    testWidgets('loading then populated', (tester) async {
      await pumpScreen(
          tester,
          apiWith(MockClient(
              (_) async => http.Response(jsonEncode(envelope()), 200))));
      expect(find.byKey(const ValueKey<String>('office-live-loading')),
          findsOneWidget);
      await tester.pump();
      await tester.pump();
      expect(find.text('1,873'), findsOneWidget);
      expect(find.text('Amaka Obi'), findsOneWidget);
      expect(find.text('Daily targets: Not configured'), findsOneWidget);
      expect(find.text('UNVERIFIED'), findsOneWidget);
      expect(find.textContaining('Verified known subtotal'), findsOneWidget);
      expect(find.text('Back to Admin'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('empty states are explicit', (tester) async {
      await pumpScreen(
          tester,
          apiWith(MockClient((_) async =>
              http.Response(jsonEncode(envelope(empty: true)), 200))));
      await tester.pump();
      await tester.pump();
      expect(find.text('No staff attribution was recorded today.'),
          findsOneWidget);
      expect(find.text('Not available'), findsWidgets);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('401 clears data; 503 keeps stale and recovers',
        (tester) async {
      int calls = 0;
      final List<int> codes = <int>[200, 503, 200, 401];
      await pumpScreen(tester, apiWith(MockClient((_) async {
        final int c = codes[calls++];
        return http.Response(c == 200 ? jsonEncode(envelope()) : '{}', c);
      })));
      await tester.pump();
      await tester.pump();
      expect(find.text('1,873'), findsOneWidget);
      await tester.pump(const Duration(seconds: 25));
      await tester.pump();
      expect(find.byKey(const ValueKey<String>('office-live-stale')),
          findsOneWidget);
      expect(find.text('1,873'), findsOneWidget);
      await tester.pump(const Duration(seconds: 25));
      await tester.pump();
      expect(find.byKey(const ValueKey<String>('office-live-stale')),
          findsNothing);
      await tester.pump(const Duration(seconds: 25));
      await tester.pump();
      expect(find.byKey(const ValueKey<String>('office-live-expired')),
          findsOneWidget);
      expect(find.text('1,873'), findsNothing);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('scoped mode removes admin links', (tester) async {
      await pumpScreen(
          tester,
          apiWith(MockClient(
              (_) async => http.Response(jsonEncode(envelope()), 200))),
          scoped: true);
      await tester.pump();
      await tester.pump();
      expect(find.text('Back to Admin'), findsNothing);
      expect(find.text('Start office display'), findsNothing);
      expect(find.text('End display'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });

    for (final Size size in const <Size>[
      Size(390, 844),
      Size(1366, 768),
      Size(1920, 1080),
    ]) {
      testWidgets('renders without overflow at ${size.width}', (tester) async {
        await pumpScreen(
            tester,
            apiWith(MockClient(
                (_) async => http.Response(jsonEncode(envelope()), 200))),
            size: size);
        await tester.pump();
        await tester.pump();
        expect(tester.takeException(), isNull);
        expect(find.text('Office Live'), findsOneWidget);
        await tester.pumpWidget(const SizedBox());
      });
    }
  });
}
