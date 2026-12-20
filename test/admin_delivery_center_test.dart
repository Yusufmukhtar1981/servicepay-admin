import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:servicepay_app/admin/admin_delivery_center_api.dart';
import 'package:servicepay_app/admin/admin_delivery_center_screen.dart';

class _FakeDeliveryCenterApi extends AdminDeliveryCenterApi {
  _FakeDeliveryCenterApi() : super(tokenLoader: () async => 'test-token');

  @override
  Future<Map<String, dynamic>> getDashboard({String period = 'monthly', String? startDate, String? endDate}) async =>
      <String, dynamic>{
        'period': period,
        'kpis': <String, dynamic>{
          'totalDeliveries': 14,
          'onlineOrders': 9,
          'offlineOrders': 5,
          'activeRiders': 4,
          'inactiveRiders': 1,
          'totalRevenue': 35000,
          'collectedPayments': 30000,
          'outstandingPayments': 5000,
          'riderEarnings': 12000,
          'companyEarnings': 18000,
          'totalExpenses': 4000,
          'netProfit': 14000,
          'statusCounts': <String, dynamic>{'PENDING': 2, 'DELIVERED': 10, 'RETURNED': 1, 'FAILED': 1},
          'byPaymentMethod': <String, dynamic>{'CASH': 10000, 'POS': 8000, 'BANK_TRANSFER': 7000, 'WALLET': 5000},
        },
        'alerts': <dynamic>[],
        'chartSeries': <dynamic>[],
      };

  @override
  Future<Map<String, dynamic>> getOrders({String status = 'ALL', String source = 'ALL', String scope = 'ALL', String paymentStatus = 'ALL', String search = '', String period = 'monthly'}) async =>
      <String, dynamic>{'items': <dynamic>[], 'total': 0};

  @override
  Future<List<Map<String, dynamic>>> getRiders() async => <Map<String, dynamic>>[];

  @override
  Future<List<Map<String, dynamic>>> getBranches() async => <Map<String, dynamic>>[];

  @override
  Future<List<Map<String, dynamic>>> getExpenses({String period = 'monthly'}) async => <Map<String, dynamic>>[];

  @override
  Future<List<Map<String, dynamic>>> getReconciliations() async => <Map<String, dynamic>>[];

  @override
  Future<Map<String, dynamic>> getAnalytics({String period = 'monthly'}) async =>
      <String, dynamic>{'totalOrders': 14, 'completionRate': 71.4, 'averageDeliveryMinutes': 42, 'byState': <String, dynamic>{}, 'riderRankings': <dynamic>[]};

  @override
  Future<List<Map<String, dynamic>>> getComplaints() async => <Map<String, dynamic>>[];

  @override
  Future<Map<String, dynamic>> getPricingOverview() async =>
      <String, dynamic>{'commissionControl': <String, dynamic>{'enabled': false}, 'pricingModelsSupported': <String>['STANDARD', 'EXPRESS']};

  @override
  Future<List<Map<String, dynamic>>> getAuditLogs() async => <Map<String, dynamic>>[];

  @override
  Future<List<Map<String, dynamic>>> getDeliveryManagers() async => <Map<String, dynamic>>[];
}

void main() {
  testWidgets('AdminDeliveryCenterScreen renders KPIs, Offline Delivery CTA, and Head Office Managers tab', (WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: AdminDeliveryCenterScreen(
          api: _FakeDeliveryCenterApi(),
          isHeadOffice: true,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('ServicePay Delivery Management Center'), findsOneWidget);
    expect(find.text('Create Offline Delivery'), findsOneWidget);
    expect(find.text('14'), findsOneWidget);
    expect(find.text('Managers'), findsOneWidget);
  });
}
