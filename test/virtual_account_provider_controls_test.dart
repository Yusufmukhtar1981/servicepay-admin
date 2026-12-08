import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:servicepay_app/admin/fintech_screen_registry.dart';
import 'package:servicepay_app/admin/provider_management_api.dart';
import 'package:servicepay_app/admin/provider_management_screen.dart';

void main() {
  testWidgets(
      'Admin Provider Management displays Virtual Account Providers, toggles enabled state, reorders priority, and runs health check',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      'auth_token': 'test-admin-jwt',
    });

    List<String> priorityOrder = <String>['SECUREWAVENG', 'FINCRA', 'PAYSTACK'];
    final Map<String, bool> enabledMap = <String, bool>{
      'SECUREWAVENG': true,
      'FINCRA': false,
      'PAYSTACK': false,
    };
    String healthStatus = 'UNCHECKED';
    int healthChecksCalled = 0;

    Map<String, dynamic> buildVaOverview() {
      final List<Map<String, dynamic>> providers = <Map<String, dynamic>>[];
      for (int i = 0; i < priorityOrder.length; i++) {
        final String id = priorityOrder[i];
        providers.add(<String, dynamic>{
          'provider': id,
          'displayName': id == 'SECUREWAVENG'
              ? 'SecureWaveNG'
              : id == 'FINCRA'
                  ? 'Fincra'
                  : 'Paystack',
          'priority': i + 1,
          'roleLabel': i == 0 ? 'Primary' : 'Backup $i',
          'enabled': enabledMap[id] ?? false,
          'readiness': <String, dynamic>{
            'credentialsConfigured': true,
            'webhookConfigured': true,
            'complianceApproved': id == 'SECUREWAVENG',
            'productionReady': id == 'SECUREWAVENG',
            'readinessReasons': id == 'SECUREWAVENG'
                ? const <String>[]
                : const <String>['Awaiting business-model approval.'],
          },
          'health': <String, dynamic>{
            'status': healthStatus,
            'ok': healthStatus == 'HEALTHY' ? true : null,
            'latencyMs': healthStatus == 'HEALTHY' ? 84 : null,
          },
        });
      }
      return <String, dynamic>{
        'success': true,
        'data': <String, dynamic>{
          'priorityOrder': priorityOrder,
          'providers': providers,
        },
      };
    }

    final MockClient client = MockClient((http.Request request) async {
      final String path = request.url.path;
      if (path.endsWith('/provider-management') && request.method == 'GET') {
        return http.Response(
          jsonEncode(<String, dynamic>{
            'success': true,
            'data': <String, dynamic>{'items': const <dynamic>[]},
          }),
          200,
        );
      }
      if (path.endsWith('/virtual-account-providers') &&
          request.method == 'GET') {
        return http.Response(jsonEncode(buildVaOverview()), 200);
      }
      if (path.endsWith('/virtual-account-providers') &&
          request.method == 'PATCH') {
        final Map<String, dynamic> body =
            jsonDecode(request.body) as Map<String, dynamic>;
        if (body['providers'] is Map) {
          (body['providers'] as Map).forEach((dynamic k, dynamic v) {
            if (v is Map && v['enabled'] is bool) {
              enabledMap[k.toString()] = v['enabled'] as bool;
            }
          });
        }
        if (body['priorityOrder'] is List) {
          priorityOrder = (body['priorityOrder'] as List)
              .map((dynamic e) => e.toString())
              .toList();
        }
        return http.Response(jsonEncode(buildVaOverview()), 200);
      }
      if (path.endsWith('/virtual-account-providers/health-check') &&
          request.method == 'POST') {
        healthChecksCalled++;
        healthStatus = 'HEALTHY';
        return http.Response(jsonEncode(buildVaOverview()), 200);
      }
      return http.Response('{"success":false}', 404);
    });

    final ProviderManagementApi api = ProviderManagementApi(
      client: client,
      baseUrl: 'https://api.example.test/api',
    );

    await tester.pumpWidget(
      MaterialApp(
        home: ProviderManagementScreen(api: api),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Virtual Account Providers'), findsOneWidget);
    expect(find.text('SecureWaveNG'), findsOneWidget);
    expect(find.text('Fincra'), findsOneWidget);
    expect(find.text('Paystack'), findsOneWidget);
    expect(find.text('#1 Primary'), findsOneWidget);
    expect(find.text('#2 Backup 1'), findsOneWidget);
    expect(find.text('#3 Backup 2'), findsOneWidget);

    // Enable Fincra
    await tester.tap(find.byKey(const Key('va_toggle_FINCRA')));
    await tester.pumpAndSettle();
    expect(enabledMap['FINCRA'], isTrue);

    // Move Fincra up to Primary (#1)
    await tester.tap(find.byKey(const Key('va_move_up_FINCRA')));
    await tester.pumpAndSettle();
    expect(priorityOrder, <String>['FINCRA', 'SECUREWAVENG', 'PAYSTACK']);

    // Run Health Check
    await tester.tap(find.byKey(const Key('va_health_check_button')));
    await tester.pumpAndSettle();
    expect(healthChecksCalled, 1);
    expect(find.text('HEALTHY'), findsNWidgets(3));
  });

  test(
      'Dashboard registry maps Provider Management and Payment Providers to ProviderManagementScreen',
      () {
    expect(
      fintechScreenForTitle('Provider Management'),
      isA<ProviderManagementScreen>(),
    );
    expect(
      fintechScreenForTitle('Payment Providers'),
      isA<ProviderManagementScreen>(),
    );
  });
}
