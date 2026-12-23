import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:servicepay_app/admin/admin_sdde_api.dart';
import 'package:servicepay_app/admin/admin_sdde_screen.dart';

class _FakeSddeApi extends AdminSddeApi {
  _FakeSddeApi() : super(tokenLoader: () async => 'test-token');

  @override
  Future<Map<String, dynamic>> getOverview({String mode = 'SANDBOX'}) async => <String, dynamic>{
        'mode': mode,
        'settings': <String, dynamic>{
          'mode': 'SANDBOX',
          'emergencyKillSwitch': false,
          'networkRouting': <String, dynamic>{
            'MTN': <String, dynamic>{'primaryProvider': 'TELECOM_ABODE', 'secondaryProvider': 'VTUGATE', 'strategy': 'PRIMARY_SECONDARY'},
          },
        },
        'kpis': <String, dynamic>{
          'totalAvailableInventoryGb': 120.5,
          'totalDataSoldTodayGb': 4.0,
          'totalDataSoldMonthGb': 28.0,
          'totalInventoryPurchaseCost': 30000,
          'totalSalesRevenue': 8400,
          'grossProfit': 1400,
          'successfulTransactions': 12,
          'pendingTransactions': 1,
          'failedTransactions': 0,
          'refundedTransactions': 0,
          'transactionSuccessRate': 92.3,
          'averageProcessingTimeMs': 210,
          'connectedDevicesCount': 0,
          'totalDevicesCount': 1,
          'lowInventoryAlertsCount': 0,
        },
        'providerAvailability': <String, dynamic>{
          'TELECOM_ABODE': <String, dynamic>{'status': 'HEALTHY'},
          'VTUGATE': <String, dynamic>{'status': 'HEALTHY'},
          'SERVICEPAY_DIRECT_DATA': <String, dynamic>{'status': 'UNCONFIGURED'},
        },
        'lowInventoryAlerts': const <dynamic>[],
      };

  @override
  Future<List<Map<String, dynamic>>> getInventory({String mode = 'SANDBOX'}) async => <Map<String, dynamic>>[];
  @override
  Future<List<Map<String, dynamic>>> getSimDevices({String mode = 'SANDBOX'}) async => <Map<String, dynamic>>[];
  @override
  Future<List<Map<String, dynamic>>> getPricing({String mode = 'SANDBOX'}) async => <Map<String, dynamic>>[];
  @override
  Future<Map<String, dynamic>> getProfitReport({String mode = 'SANDBOX', String period = 'monthly'}) async => <String, dynamic>{'totals': <String, dynamic>{}};
  @override
  Future<List<Map<String, dynamic>>> getTransactions({String mode = 'SANDBOX', String? status}) async => <Map<String, dynamic>>[];
  @override
  Future<List<Map<String, dynamic>>> getResellers() async => <Map<String, dynamic>>[];
  @override
  Future<List<Map<String, dynamic>>> getAuditLogs() async => <Map<String, dynamic>>[];
}

void main() {
  testWidgets('AdminSddeScreen renders Sandbox Mode, KPIs, tabs, and Kill Switch cleanly', (WidgetTester tester) async {
    await tester.pumpWidget(MaterialApp(home: AdminSddeScreen(api: _FakeSddeApi())));
    await tester.pumpAndSettle();

    expect(find.text('ServicePay Direct Data Engine (SDDE)'), findsOneWidget);
    expect(find.text('SANDBOX'), findsOneWidget);
    expect(find.text('Command Center'), findsOneWidget);
    await tester.tap(find.text('Overview'));
    await tester.pumpAndSettle();
    expect(find.text('120.5 GB'), findsOneWidget);
    expect(find.text('Kill Switch'), findsOneWidget);
    expect(find.text('Inventory'), findsOneWidget);
    expect(find.text('SIM Hosting'), findsOneWidget);
    expect(find.text('Smart Routing'), findsOneWidget);
  });
}
