import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:servicepay_app/admin/admin_delivery_center_api.dart';
import 'package:servicepay_app/admin/admin_delivery_center_riders_widgets.dart';

void main() {
  testWidgets('Head Office Riders tab renders Create, Link, Verify, and Transfer Office controls', (WidgetTester tester) async {
    final AdminDeliveryCenterApi api = AdminDeliveryCenterApi(tokenLoader: () async => 'test-token');
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AdminDeliveryCenterRidersTab(
            api: api,
            isHeadOffice: true,
            assignedOffice: null,
            period: 'monthly',
            offices: const <Map<String, dynamic>>[
              <String, dynamic>{'_id': 'off1', 'officeCode': 'SPOFF-KN-1', 'name': 'Kano Central', 'state': 'KANO'},
              <String, dynamic>{'_id': 'off2', 'officeCode': 'SPOFF-KD-2', 'name': 'Kaduna South', 'state': 'KADUNA'},
            ],
            riders: const <Map<String, dynamic>>[
              <String, dynamic>{
                '_id': 'rid1',
                'riderId': 'SPR-100001-AA',
                'fullName': 'Musa Sani',
                'phone': '08031112222',
                'status': 'ACTIVE',
                'riderVerificationStatus': 'PENDING',
                'vehicleType': 'MOTORCYCLE',
                'plateNumber': 'KN-101-AA',
                'ninMasked': '123****8901',
                'deliveryOffice': <String, dynamic>{'_id': 'off1', 'officeCode': 'SPOFF-KN-1', 'name': 'Kano Central'},
                'performance': <String, dynamic>{'delivered': 12, 'totalAssigned': 14, 'completionRate': 85.7},
                'earnings': <String, dynamic>{'totalEarned': 24000, 'outstandingBalance': 5000},
                'gps': <String, dynamic>{'status': 'UNAVAILABLE'},
              },
            ],
            onPeriodChanged: (_) {},
            onRefresh: () async {},
            onMessage: (_, {bool error = false}) {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('+ Create New Rider'), findsOneWidget);
    expect(find.text('Link Existing Account'), findsOneWidget);
    expect(find.text('Verify'), findsOneWidget);
    expect(find.text('Transfer Office'), findsOneWidget);
    expect(find.textContaining('SPR-100001-AA'), findsOneWidget);
    expect(find.textContaining('123****8901'), findsOneWidget);
  });
}
