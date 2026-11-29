import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:servicepay_app/admin/securewave_deposits_screen.dart';

Map<String, dynamic> result({String status = 'FAILED'}) => {
  'success': true,
  'deposits': [{
    'id': 'fixture-event', 'customerName': 'Fixture Customer', 'amount': 500,
    'currency': 'NGN', 'status': status, 'walletCreditedAmount': 0,
    'virtualAccountNumber': '0123456789', 'reference': 'fixture-reference',
    'providerReference': 'fixture-bank-reference', 'providerStatus': 'success',
    'receivedAt': '2026-11-29T12:00:00Z', 'processedAt': null,
    'processingMessage': 'Stored signed receipt verification required.',
  }],
  'pagination': {'total': 1, 'pages': 1},
};
void main() {
  test('API uses authenticated existing Admin base and accepts no manual amount or account on recovery', () async {
    late http.Request captured;
    final api = SecurewaveDepositsApi(tokenReader: () async => 'fixture-admin-token',
      client: MockClient((request) async {
        captured = request;
        return http.Response(jsonEncode({'success': true, 'message': 'Recovered'}), 200);
      }));
    await api.request(reconcileId: 'fixture-event', reason: 'Fixture recovery reason');
    expect(captured.url.path, endsWith('/admin/securewave-deposits/fixture-event/reconcile'));
    expect(captured.headers['Authorization'], 'Bearer fixture-admin-token');
    expect(jsonDecode(captured.body), {'confirm': true, 'reason': 'Fixture recovery reason'});
  });
  test('API surfaces a blocked unsigned historical receipt without claiming a credit', () async {
    final api = SecurewaveDepositsApi(tokenReader: () async => 'fixture',
      client: MockClient((_) async => http.Response(jsonEncode({
        'success': false, 'message': 'Original signed provider receipt unavailable.',
      }), 409)));
    expect(() => api.request(reconcileId: 'fixture', reason: 'Fixture reason'),
      throwsA(predicate((error) => error.toString().contains('receipt unavailable'))));
  });
  testWidgets('mobile view renders recipient, amount, refs, dates and recovery without overflow', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final api = SecurewaveDepositsApi(tokenReader: () async => 'fixture',
      client: MockClient((_) async => http.Response(jsonEncode(result()), 200)));
    await tester.pumpWidget(MaterialApp(home: SecurewaveDepositsScreen(api: api)));
    await tester.pumpAndSettle();
    expect(find.text('Fixture Customer'), findsOneWidget);
    expect(find.textContaining('fixture-bank-reference'), findsOneWidget);
    expect(find.textContaining('0123456789'), findsOneWidget);
    expect(find.text('Verify original receipt and recover'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
  testWidgets('processed deposits do not expose another credit action', (tester) async {
    final api = SecurewaveDepositsApi(tokenReader: () async => 'fixture',
      client: MockClient((_) async => http.Response(jsonEncode(result(status: 'PROCESSED')), 200)));
    await tester.pumpWidget(MaterialApp(home: SecurewaveDepositsScreen(api: api)));
    await tester.pumpAndSettle();
    expect(find.text('Verify original receipt and recover'), findsNothing);
  });
}
