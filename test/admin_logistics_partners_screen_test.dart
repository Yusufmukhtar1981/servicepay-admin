import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:servicepay_app/admin/admin_logistics_partners_api.dart';
import 'package:servicepay_app/admin/admin_logistics_partners_screen.dart';

class _FakeLpnApi extends AdminLogisticsPartnersApi {
  _FakeLpnApi() : super(tokenLoader: () async => 'test-token');

  @override
  Future<Map<String, dynamic>> getOverview({
    String? q,
    String? status,
    String? state,
    String? lga,
    String? from,
    String? to,
  }) async => <String, dynamic>{
        'settings': <String, dynamic>{
          'publicOnboardingEnabled': false,
          'interstateNetworkEnabled': false,
          'defaultBillingModel': 'PAY_PER_DELIVERY',
          'defaultPlatformFeeNgn': 50,
          'defaultFreeTrialDays': 30,
        },
        'kpis': <String, dynamic>{
          'totalRegisteredPartners': 2,
          'activePartners': 2,
          'pendingApplications': 0,
          'suspendedPartners': 0,
          'partnersOnFreeTrial': 1,
          'totalPartnerBranches': 3,
          'totalPartnerRiders': 8,
          'totalPartnerEmployees': 12,
          'totalPartnerCustomers': 45,
          'totalDeliveryOrders': 90,
          'completedDeliveries': 84,
          'failedDeliveries': 2,
          'totalPlatformRevenue': 4200,
          'serviceCreditPurchases': 10000,
          'outstandingPlatformFees': 0,
        },
        'partners': <Map<String, dynamic>>[
          <String, dynamic>{
            'partnerId': 'SP-LPN-ALPHA',
            'companyName': 'Alpha Swift Couriers',
            'status': 'ACTIVE',
            'state': 'Kano',
            'lga': 'Nassarawa',
            'ownerFullName': 'Musa Bello',
            'ownerPhone': '08031110000',
            'serviceCreditBalance': 950,
            'outstandingPlatformFees': 0,
          },
        ],
      };

  @override
  Future<Map<String, dynamic>> getRankings({String period = 'monthly'}) async => <String, dynamic>{'rankings': const <dynamic>[]};
  @override
  Future<List<Map<String, dynamic>>> getComplaints() async => <Map<String, dynamic>>[];
  @override
  Future<List<Map<String, dynamic>>> getAuditLogs() async => <Map<String, dynamic>>[];
}

void main() {
  testWidgets('AdminLogisticsPartnersScreen renders KPIs, partner directory, and tabs', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1440, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    await tester.pumpWidget(MaterialApp(home: AdminLogisticsPartnersScreen(api: _FakeLpnApi())));
    await tester.pumpAndSettle();

    expect(find.text('ServicePay Logistics Partners Control Center'), findsOneWidget);
    expect(find.text('Create Partner'), findsOneWidget);
    expect(find.text('Performance Rankings'), findsOneWidget);
    expect(find.text('Settings & Billing'), findsOneWidget);
    expect(find.textContaining('Alpha Swift Couriers'), findsOneWidget);
  });
}
