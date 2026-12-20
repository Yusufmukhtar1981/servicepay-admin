import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:servicepay_app/admin/admin_data_providers_api.dart';
import 'package:servicepay_app/admin/admin_data_providers_screen.dart';
import 'package:servicepay_app/admin/fintech_screen_registry.dart';
import 'package:servicepay_app/admin/main_navigation.dart';

void main() {
  test('Data Providers sidebar navigation is strictly HEAD_OFFICE only', () {
    expect(canAccessProviderManagementNavigation(role: 'HEAD_OFFICE'), isTrue);
    expect(canAccessProviderManagementNavigation(role: 'head_office'), isTrue);
    expect(canAccessProviderManagementNavigation(role: 'BRANCH_MANAGER'), isFalse);
    expect(canAccessProviderManagementNavigation(role: 'SUPPORT'), isFalse);
    expect(canAccessProviderManagementNavigation(role: 'CUSTOMER'), isFalse);
  });

  test('Fintech Control Center registry routes Data Providers to AdminDataProvidersScreen', () {
    final screen = fintechScreenForTitle('Data Providers');
    expect(screen, isA<AdminDataProvidersScreen>());
  });

  testWidgets('Admin Data Providers renders Telecom Abode & VTUGATE cards, LIVE/SANDBOX balances, unavailable/stale handling, and Refresh Balance',
      (tester) async {
    bool syncCalled = false;
    bool testConnCalled = false;
    bool refreshBalanceCalled = false;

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
                  'walletBalance': 82384.10,
                  'liveBalance': 82384.10,
                  'balanceStatus': 'AVAILABLE',
                  'balanceStale': false,
                  'balanceUpdatedAt': '2026-12-20T19:00:00.000Z',
                  'lowBalanceThreshold': 10000,
                  'isLowBalance': false,
                  'metrics': <String, dynamic>{'successRate': 99.1, 'avgProcessingTimeMs': 1800},
                },
                <String, dynamic>{
                  'provider': 'VTUGATE',
                  'displayName': 'VTUGATE',
                  'role': 'BACKUP',
                  'enabled': false,
                  'mode': 'SANDBOX',
                  'connected': true,
                  'walletBalance': 5907.50,
                  'liveBalance': null,
                  'liveBalanceStatus': 'UNAVAILABLE',
                  'liveBalanceStale': false,
                  'sandboxBalance': 5907.50,
                  'sandboxBalanceStatus': 'AVAILABLE',
                  'sandboxBalanceStale': false,
                  'sandboxBalanceUpdatedAt': '2026-12-20T19:00:00.000Z',
                  'lowBalanceThreshold': 10000,
                  'isLowBalance': false,
                  'availablePlansCount': 591,
                  'unavailablePlansCount': 0,
                  'kycStatus': 'approved',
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
      if (path.endsWith('/admin/data-providers/refresh-balance')) {
        refreshBalanceCalled = true;
        return http.Response(
          jsonEncode(<String, dynamic>{'success': true, 'message': 'Provider balance refresh completed.'}),
          200,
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
                  'priceDifference': -18,
                  'expectedProfit': 63,
                  'effectiveProvider': 'VTUGATE',
                  'providerOverride': 'CHEAPEST',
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
    expect(find.text('₦82,384.10'), findsOneWidget);
    expect(find.text('₦5,907.50'), findsOneWidget);
    expect(find.text('Balance unavailable'), findsOneWidget);
    expect(find.textContaining('VTUGATE Live Customer Routing is DISABLED'), findsOneWidget);

    await tester.ensureVisible(find.byKey(const Key('refresh_balance_btn_TELECOM_ABODE')));
    await tester.tap(find.byKey(const Key('refresh_balance_btn_TELECOM_ABODE')));
    await tester.pumpAndSettle();
    expect(refreshBalanceCalled, isTrue);

    await tester.tap(find.byKey(const Key('data_providers_sync_now_btn')));
    await tester.pumpAndSettle();
    expect(syncCalled, isTrue);

    await tester.ensureVisible(find.byKey(const Key('test_connection_btn_VTUGATE')));
    await tester.tap(find.byKey(const Key('test_connection_btn_VTUGATE')));
    await tester.pumpAndSettle();
    expect(testConnCalled, isTrue);

    // Switch to Plans & Pricing tab and verify 4-option per-plan routing, bulk controls & Reset
    await tester.tap(find.text('Plans & Pricing'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('select_all_plans_checkbox')), findsOneWidget);
    expect(find.byKey(const Key('bulk_provider_dropdown')), findsOneWidget);
    expect(find.byKey(const Key('bulk_apply_routing_btn')), findsOneWidget);
    expect(find.byKey(const Key('reset_all_routing_btn')), findsOneWidget);
    expect(find.text('VTUGATE cheaper by ₦18'), findsOneWidget);
    expect(find.text('Active: VTUGATE'), findsOneWidget);
  });
}
