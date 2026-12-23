import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:servicepay_app/admin/admin_sdde_api.dart';
import 'package:servicepay_app/admin/admin_sdde_command.dart';

void main() {
  testWidgets('command center shows discrepancy, shadow advice and date filters on a phone', (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 4000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final asked = <String>[];
    final api = AdminSddeApi(
      baseUrl: 'https://test.invalid',
      tokenLoader: () async => 't',
      client: MockClient((request) async {
        asked.add(request.url.toString());
        final data = request.url.path.endsWith('analytics')
            ? <String, dynamic>{
                'from': '2026-12-24', 'to': '2026-12-24',
                'controllers': <String, int>{'total': 1, 'online': 1, 'offline': 0},
                'alerts': <dynamic>[<String, String>{'severity': 'HIGH', 'message': 'Needs attention'}],
                'discrepancies': <dynamic>[<String, dynamic>{'network': 'MTN', 'differenceMb': -140, 'expectedMb': 10140, 'observedMb': 10000}],
              }
            : <String, dynamic>{'recommended': null, 'candidates': <dynamic>[], 'rules': <String, dynamic>{}};
        return http.Response(jsonEncode(<String, dynamic>{'data': data}), 200);
      }),
    );
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: SddeCommandTab(api: api))));
    await tester.pumpAndSettle();
    expect(find.text('MTN: -140 MB pending investigation'), findsOneWidget);
    expect(find.textContaining('shadow mode'), findsOneWidget);
    await tester.tap(find.text('Weekly'));
    await tester.pumpAndSettle();
    expect(asked.where((u) => u.contains('analytics')).length, greaterThan(1));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });
}
