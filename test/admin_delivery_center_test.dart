import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:servicepay_app/admin/admin_delivery_center_api.dart';
import 'package:servicepay_app/admin/admin_delivery_center_screen.dart';

class _FakeDeliveryCenterApi extends AdminDeliveryCenterApi {
  _FakeDeliveryCenterApi() : super(tokenLoader: () async => 'test-token');

  @override
  Future<Map<String, dynamic>> getDashboard({
    String period = 'monthly',
    String? startDate,
    String? endDate,
    String? officeId,
  }) async =>
      <String, dynamic>{
        'period': period,
        'managerProfile': <String, dynamic>{
          'managerId': 'SPDM-2026-AB12',
          'fullName': 'Amina Yusuf',
          'status': 'ACTIVE',
          'profilePhotoUrl': '',
        },
        'assignedOffice': <String, dynamic>{
          '_id': 'off1',
          'officeId': 'SPOFF-KAN-001',
          'name': 'Kano Central Delivery Office',
          'address': '15 Zoo Road',
          'state': 'KANO',
          'lga': 'Tarauni',
          'geoLocation': <String, dynamic>{'latitude': 11.9812, 'longitude': 8.5364, 'landmark': 'Zoo Road'},
          'contactPhone': '08030009999',
          'status': 'ACTIVE',
          'territory': <String, dynamic>{'states': <String>['KANO'], 'lgas': <String>['Tarauni']},
        },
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
  Future<Map<String, dynamic>> getOrders({
    String status = 'ALL',
    String source = 'ALL',
    String scope = 'ALL',
    String paymentStatus = 'ALL',
    String search = '',
    String period = 'monthly',
    String? startDate,
    String? endDate,
    int page = 1,
    int limit = 20,
    String? officeId,
  }) async =>
      <String, dynamic>{
        'items': <Map<String, dynamic>>[
          <String, dynamic>{
            '_id': 'ord1',
            'trackingNumber': 'SPD-20261220-TEST1',
            'orderSource': 'OFFLINE_WALK_IN',
            'deliveryScope': 'INTRASTATE',
            'status': 'IN_TRANSIT',
            'paymentStatus': 'PAID',
            'paymentMethod': 'POS',
            'senderName': 'Bala Ibrahim',
            'senderPhone': '08030001111',
            'pickupAddress': '12 Ahmadu Bello Way',
            'pickupState': 'KANO',
            'receiverName': 'Hauwa Garba',
            'receiverPhone': '08090002222',
            'deliveryAddress': '45 Zoo Road',
            'deliveryState': 'KANO',
            'packageName': 'Box',
            'deliveryFee': 3500,
          },
        ],
        'total': 1,
      };

  @override
  Future<List<Map<String, dynamic>>> getSupportTickets() async =>
      <Map<String, dynamic>>[];

  @override
  Future<Uint8List> getDocumentPdfBytes(
    String orderId, {
    required bool waybill,
    String format = 'a4',
  }) async =>
      Uint8List.fromList('%PDF-1.7\n%%EOF'.codeUnits);

  @override
  Future<String> getDocumentHtml(
    String orderId, {
    required bool waybill,
    String format = 'a4',
  }) async =>
      '<html><body>SERVICEPAY RECEIPT ($format)</body></html>';

  @override
  Future<List<Map<String, dynamic>>> getRiders({
    String period = 'monthly',
    String? officeId,
    String search = '',
  }) async => <Map<String, dynamic>>[];

  @override
  Future<List<Map<String, dynamic>>> getBranches() async => <Map<String, dynamic>>[];

  @override
  Future<List<Map<String, dynamic>>> getOffices() async => <Map<String, dynamic>>[];

  @override
  Future<Map<String, dynamic>> getOfficeComparison({String period = 'monthly'}) async =>
      <String, dynamic>{'offices': <dynamic>[]};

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
  testWidgets('AdminDeliveryCenterScreen renders Manager & Assigned Office Identity Card, KPIs, and Head Office Offices/Managers tabs', (WidgetTester tester) async {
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
    expect(find.text('Amina Yusuf'), findsOneWidget);
    expect(find.textContaining('SPDM-2026-AB12'), findsOneWidget);
    expect(find.textContaining('Kano Central Delivery Office (SPOFF-KAN-001)'), findsOneWidget);
    expect(find.textContaining('08030009999'), findsOneWidget);
    expect(find.text('Create Offline Delivery'), findsOneWidget);
    expect(find.text('Offices'), findsOneWidget);
    expect(find.text('Managers'), findsOneWidget);

    // Switch to Orders & Offline tab and open Receipt (PDF/Print/Share) dialog
    await tester.tap(find.text('Orders & Offline'));
    await tester.pumpAndSettle();
    expect(find.text('Receipt (PDF/Print/Share)'), findsOneWidget);
    await tester.tap(find.text('Receipt (PDF/Print/Share)'));
    await tester.pumpAndSettle();

    expect(find.text('A4 Paper'), findsOneWidget);
    expect(find.text('80mm Thermal'), findsOneWidget);
    expect(find.text('58mm Thermal'), findsOneWidget);
    expect(find.text('Download PDF'), findsOneWidget);
    expect(find.text('Share PDF'), findsOneWidget);
    expect(find.text('Print'), findsOneWidget);

    // Trigger Download, Share, and Print cleanly
    await tester.tap(find.text('80mm Thermal'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Download PDF'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Share PDF'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Print'));
    await tester.pumpAndSettle();
  });
}
