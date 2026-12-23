import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:servicepay_app/admin/admin_sdde_api.dart';
import 'package:servicepay_app/admin/admin_sdde_real_lab.dart';

void main() {
  final lab = <String, dynamic>{
    'emergencyStop': false,
    'networkEnabled': <String, bool>{'MTN': true},
    'approvedRecipients': <dynamic>[],
    'devices': <dynamic>[],
    'inventory': <dynamic>[],
    'transfers': <dynamic>[
      <String, dynamic>{
        '_id': 't1', 'reference': 'RTL-TEST', 'status': 'AWAITING_VERIFICATION', 'quantityMb': 100,
        'network': 'MTN', 'recipientPhone': '08030001111', 'deviceCode': 'DEV-A', 'networkResponse': 'Gifted',
        'history': <dynamic>[],
      },
    ],
  };
  AdminSddeApi api() => AdminSddeApi(
        baseUrl: 'https://test.invalid',
        tokenLoader: () async => 't',
        client: MockClient((_) async => http.Response(jsonEncode(<String, dynamic>{'data': lab}), 200)),
      );

  testWidgets('lab shows verification actions and keeps create disabled without setup', (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 2400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: SddeRealLabTab(api: api()))));
    await tester.pumpAndSettle();
    final create = find.ancestor(of: find.text('Create Test Transfer'), matching: find.byWidgetPredicate((w) => w is ElevatedButton));
    expect(tester.widget<ElevatedButton>(create).onPressed, isNull);
    await tester.tap(find.text('RTL-TEST • AWAITING_VERIFICATION'));
    await tester.pumpAndSettle();
    expect(find.text('Confirm success'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('inventory section renders on a phone width', (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 1200));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: SddeRealLabTab(api: api(), inventorySection: true))));
    await tester.pumpAndSettle();
    expect(find.text('Record real test bundle'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
