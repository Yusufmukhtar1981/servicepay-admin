import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:servicepay_app/admin/properties_management_api.dart';
import 'package:servicepay_app/admin/properties_management_screen.dart';

http.Response _json(int status, Map<String, Object?> body) =>
    http.Response(jsonEncode(body), status);

void main() {
  testWidgets(
      'PropertiesManagementScreen loads overview, approves listings, verifies agents, and saves pricing',
      (WidgetTester tester) async {
    final List<String> calls = <String>[];

    final MockClient client = MockClient((http.Request req) async {
      calls.add('${req.method} ${req.url.path}');
      if (req.url.path.endsWith('/overview')) {
        return _json(200, <String, Object?>{
          'success': true,
          'data': <String, Object?>{
            'overview': <String, Object?>{
              'totalProperties': 4,
              'availableProperties': 2,
              'pendingApproval': 1,
              'rejectedProperties': 0,
              'rentedProperties': 1,
              'soldProperties': 0,
            },
            'analytics': <String, Object?>{
              'totalPropertyViews': 185,
              'totalCustomerInquiries': 12,
              'listingRevenue': 25000,
              'monthlyRevenue': 15000,
              'mostViewedProperties': const <Map<String, Object?>>[],
              'mostActiveAgents': const <Map<String, Object?>>[],
            },
            'pricing': <String, Object?>{
              'paidListingsEnabled': false,
              'basicListingFee': 0,
              'featuredListingFee': 5000,
            },
          },
        });
      }
      if (req.url.path.endsWith('/listings') && req.method == 'GET') {
        return _json(200, <String, Object?>{
          'success': true,
          'data': <String, Object?>{
            'items': <Map<String, Object?>>[
              <String, Object?>{
                'id': 'p1',
                'propertyCode': 'SPP-260001',
                'title': '4 Bed Duplex Maitama',
                'city': 'Abuja',
                'state': 'FCT',
                'price': 8500000,
                'status': 'PENDING_APPROVAL',
                'viewsCount': 12,
                'reportsCount': 0,
              },
            ],
          },
        });
      }
      if (req.url.path.endsWith('/listings/p1/APPROVE')) {
        return _json(200, <String, Object?>{'success': true, 'data': <String, Object?>{'id': 'p1'}});
      }
      if (req.url.path.endsWith('/agents')) {
        return _json(200, <String, Object?>{'success': true, 'data': <String, Object?>{'items': const <Object>[]}});
      }
      if (req.url.path.endsWith('/reports')) {
        return _json(200, <String, Object?>{'success': true, 'data': <String, Object?>{'items': const <Object>[]}});
      }
      if (req.url.path.endsWith('/pricing') && req.method == 'PUT') {
        return _json(200, <String, Object?>{'success': true, 'data': <String, Object?>{'paidListingsEnabled': false}});
      }
      return _json(404, <String, Object?>{'success': false});
    });

    final PropertiesManagementApi api = PropertiesManagementApi(
      client: client,
      tokenLoader: () async => 'test-admin-jwt',
    );

    await tester.binding.setSurfaceSize(const Size(1280, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    addTearDown(client.close);

    await tester.pumpWidget(MaterialApp(home: PropertiesManagementScreen(api: api)));
    await tester.pumpAndSettle();

    expect(find.text('Properties Management'), findsOneWidget);
    expect(find.text('₦25,000'), findsOneWidget);

    await tester.tap(find.text('Listings (1)'));
    await tester.pumpAndSettle();
    expect(find.text('4 Bed Duplex Maitama (SPP-260001)'), findsOneWidget);

    await tester.tap(find.byKey(const Key('admin_prop_approve_p1')));
    await tester.pumpAndSettle();
    expect(calls.any((c) => c.contains('POST') && c.contains('/listings/p1/APPROVE')), isTrue);

    await tester.tap(find.text('Pricing'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('admin_prop_save_pricing_btn')));
    await tester.pumpAndSettle();
    expect(calls.any((c) => c.contains('PUT') && c.contains('/pricing')), isTrue);
    expect(tester.takeException(), isNull);
  });
}
