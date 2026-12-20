import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:servicepay_app/admin/admin_data_providers_api.dart';
import 'package:servicepay_app/admin/admin_data_providers_screen.dart';
import 'package:servicepay_app/admin/fintech_screen_registry.dart';

void main() {
  test('Fintech Control Center registry routes Data Providers to AdminDataProvidersScreen', () {
    final screen = fintechScreenForTitle('Data Providers');
    expect(screen, isA<AdminDataProvidersScreen>());
  });

  testWidgets('Admin Data Providers renders Telecom Abode & VTUGATE cards, triggers Sync Now and Test Connection',
      (tester) async {
    bool syncCalled = false;
    bool testConnCalled = false;

    final mockClient = MockClient((req) async {
      final path = req.url.path;
      if (path.endsWith('/admin/data-providers/overview')) {
        return http.Response(
          jsonEncode(<String, dynamic>{
            'success': true,
            'data': <String, dynamic>{
              'config': <String, dynamic>{
                'primaryProvider': 'TELECOM_ABODE',
                'backupProvider': 'VTUGATE',
                'telecomAbodeEnabled': true,
                'vtugateEnabled': false,
                'autoFailoverEnabled': false,
                'vtugateMode': 'SANDBOX',
              },
              'vtugateLiveRoutingActive': false,
              'alerts': <dynamic>[],
              'rateLimit': <String, dynamic>{'usedInWindow': 2, 'maxPerMinute': 55},
              'providers': <Map<String, dynamic>>[
                <String, dynamic>{
                  'provider': 'TELECOM_ABODE',
                  'displayName': 'Telecom Abode',
                  'role': 'PRIMARY',
                  'enabled': true,
                  'mode': 'LIVE',
                  'connected': true,
                  'walletBalance': 45000,
                  'metrics': <String, dynamic>{'successRate': 99.1, 'avgProcessingTimeMs': 1800},
                },
                <String, dynamic>{
                  'provider': 'VTUGATE',
                  'displayName': 'VTUGATE',
                  'role': 'BACKUP',
                  'enabled': false,
                  'mode': 'SANDBOX',
                  'connected': true,
                  'walletBalance': 0,
                  'availablePlansCount': 591,
                  'unavailablePlansCount': 0,
                  'kycStatus': 'pending',
                  'metrics': <String, dynamic>{'successRate': null, 'avgProcessingTimeMs': null},
                },
              ],
              'auditLogs': <dynamic>[],
            },
          }),
          200,
          headers: const <String, String>{'content-type': 'application/json; charset=utf-8'},
        );
      }
      if (path.endsWith('/admin/data-providers/plans')) {
        return http.Response(
          jsonEncode(<String, dynamic>{
            'success': true,
            'data': <String, dynamic>{
              'summary': <String, dynamic>{'abodePlansCount': 1, 'matchedCount': 1},
              'plans': <Map<String, dynamic>>[
                <String, dynamic>{
                  'planCode': 'DATA-MTN-1GB',
                  'network': 'MTN',
                  'name': '1GB Monthly - 30',
                  'abodeCostPrice': 505,
                  'customerSellingPrice': 550,
                  'merchantSellingPrice': 530,
                  'abodeProfit': 45,
                  'vtugateMatched': true,
                  'vtugatePlan': <String, dynamic>{'costPrice': 487},
                  'vtugateProfit': 63,
                  'providerOverride': 'AUTO',
                },
              ],
            },
          }),
          200,
          headers: const <String, String>{'content-type': 'application/json; charset=utf-8'},
        );
      }
      if (path.endsWith('/admin/data-providers/transactions')) {
        return http.Response(
          jsonEncode(<String, dynamic>{'success': true, 'data': <String, dynamic>{'items': <dynamic>[]}}),
          200,
        );
      }
      if (path.endsWith('/admin/data-providers/sync')) {
        syncCalled = true;
        return http.Response(
          jsonEncode(<String, dynamic>{'success': true, 'message': 'Synchronized 591 VTUGATE data plans.'}),
          200,
        );
      }
      if (path.endsWith('/admin/data-providers/test-connection')) {
        testConnCalled = true;
        return http.Response(
          jsonEncode(<String, dynamic>{
            'success': true,
            'data': <String, dynamic>{'connected': true, 'mode': 'SANDBOX', 'balance': 0},
          }),
          200,
        );
      }
      return http.Response('{"success":true}', 200);
    });

    final api = AdminDataProvidersApi(
      client: mockClient,
      baseUrl: 'https://api.test/api',
      tokenLoader: () async => 'admin-token',
    );
    await tester.pumpWidget(MaterialApp(home: AdminDataProvidersScreen(api: api)));
    await tester.pumpAndSettle();

    expect(find.text('Data Providers'), findsOneWidget);
    expect(find.text('Telecom Abode'), findsOneWidget);
    expect(find.text('VTUGATE'), findsOneWidget);
    expect(find.textContaining('VTUGATE Live Customer Routing is DISABLED'), findsOneWidget);

    await tester.tap(find.byKey(const Key('data_providers_sync_now_btn')));
    await tester.pumpAndSettle();
    expect(syncCalled, isTrue);

    await tester.ensureVisible(find.byKey(const Key('test_connection_btn_VTUGATE')));
    await tester.tap(find.byKey(const Key('test_connection_btn_VTUGATE')));
    await tester.pumpAndSettle();
    expect(testConnCalled, isTrue);
  });
}
