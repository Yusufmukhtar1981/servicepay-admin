import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:servicepay_app/admin/admin_rider_management_screen.dart';

void main() {
  for (final Size size in <Size>[const Size(320, 700), const Size(768, 1024), const Size(1366, 800)]) {
    testWidgets('rider list, profile actions and settings fit ${size.width.toInt()}px', (WidgetTester tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final List<String> calls = <String>[];
      final RiderManagementApi api = RiderManagementApi(
        tokenLoader: () async => 'token',
        client: MockClient((http.Request request) async {
          calls.add('${request.method} ${request.url.path}');
          final Map<String, dynamic> rider = <String, dynamic>{
            '_id': 'r1', 'fullName': 'Musa Independent Rider With A Long Name', 'riderId': 'SPI-1', 'riderType': 'INDEPENDENT_RIDER',
            'status': 'ACTIVE', 'riderVerificationStatus': 'PENDING', 'availabilityStatus': 'OFFLINE', 'officeName': '', 'managerName': '',
            'officeState': 'Kano', 'officeLga': 'Fagge',
          };
          Object data;
          if (request.url.path.endsWith('/riders')) {
            data = <String, dynamic>{'riders': <Object>[rider], 'total': 1, 'counts': <String, int>{'all': 1, 'pending': 1}, 'offices': <Object>[]};
          } else if (request.url.path.endsWith('/settings')) {
            data = <String, dynamic>{'settings': <String, dynamic>{'version': 0, 'offlineMinFee': 500, 'offlineMaxFee': 100000}, 'standard': <String, dynamic>{'price': 1500}};
          } else {
            data = <String, dynamic>{'rider': rider, 'documents': <Object>[], 'assignmentHistory': <Object>[], 'deliveries': <Object>[], 'remittances': <Object>[], 'performance': <String, dynamic>{}};
          }
          return http.Response(jsonEncode(<String, dynamic>{'success': true, 'data': data}), 200);
        }),
      );
      await tester.pumpWidget(MaterialApp(home: AdminRiderManagementScreen(api: api)));
      await tester.pumpAndSettle();
      expect(find.textContaining('Pending Approvals (1)'), findsOneWidget);
      await tester.ensureVisible(find.textContaining('Musa Independent'));
      await tester.tap(find.textContaining('Musa Independent'));
      await tester.pumpAndSettle();
      for (final String label in <String>['Assign to Delivery Office', 'Approve Independent', 'Reject', 'Suspend Rider']) {
        expect(find.text(label), findsOneWidget);
      }
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.tap(find.text('Settings'));
      await tester.pumpAndSettle();
      expect(find.textContaining('₦1500'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
