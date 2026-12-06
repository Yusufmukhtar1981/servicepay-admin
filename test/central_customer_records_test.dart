import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:servicepay_app/admin/central_customer_records_api.dart';
import 'package:servicepay_app/admin/central_customer_records_screen.dart';
import 'package:servicepay_app/admin/admin_transaction_history_api.dart';
import 'package:servicepay_app/admin/admin_transaction_history_section.dart';
import 'package:servicepay_app/admin/admin_permissions.dart';
import 'package:servicepay_app/admin/official_records_requests_screen.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({
    'auth_token': 'local-fixture-token', 'user_role': 'HEAD_OFFICE',
  }));
  test('protected records calls attach existing session and preserve query scope', () async {
    final client = MockClient((request) async {
      expect(request.headers['Authorization'], 'Bearer local-fixture-token');
      expect(request.url.path, endsWith('/admin/central-records/customers/customer/sections/personal'));
      expect(request.url.queryParameters['page'], '2');
      return http.Response(jsonEncode({'success': true, 'data': {'items': [], 'totalPages': 1}}), 200);
    });
    final api = CentralCustomerRecordsApi(client: client);
    expect((await api.get('customers/customer/sections/personal', query: {'page': '2'}))['items'], isEmpty);
    api.dispose();
  });
  test('normal secure sign-in is required and an authorization error stays meaningful', () async {
    final api = CentralCustomerRecordsApi(client: MockClient((_) async => http.Response(
      jsonEncode({'message': 'An explicit export permission is required.'}), 403)));
    await expectLater(api.get('transactions/export.csv'), throwsA(predicate((e) => '$e'.contains('explicit export permission'))));
    final prefs = await SharedPreferences.getInstance(); await prefs.clear();
    await expectLater(api.get('transactions'), throwsA(predicate((e) => '$e'.contains('secure Admin login'))));
  });
  test('a response arriving after logout cannot release protected data', () async {
    final response = Completer<http.Response>(), started = Completer<void>();
    final api = CentralCustomerRecordsApi(client: MockClient((_) { started.complete(); return response.future; }));
    final pending = api.get('transactions');
    final expectation = expectLater(pending, throwsA(isA<Exception>()));
    await started.future;
    await (await SharedPreferences.getInstance()).clear();
    response.complete(http.Response(jsonEncode({'data': {'items': [{'private': 'local fixture'}]}}), 200));
    await expectation;
  });
  test('statement downloads reject a JSON success masquerading as a PDF', () async {
    final api = CentralCustomerRecordsApi(client: MockClient((_) async => http.Response(
      '{"success":true}', 200, headers: {'content-type': 'application/json'})));
    await expectLater(api.statement('customer', {'format': 'pdf'}),
      throwsA(predicate((e) => '$e'.contains('requested statement format'))));
  });
  test('shared history client supports the protected records path and direction filter', () async {
    final api = AdminTransactionHistoryApi(recordsPath: '/admin/central-records/transactions',
      tokenProvider: () async => 'local-fixture-token', client: MockClient((request) async {
        expect(request.url.path, endsWith('/admin/central-records/transactions'));
        expect(request.url.queryParameters['direction'], 'DEBIT');
        return http.Response(jsonEncode({'data': {'items': [], 'pagination': {'total': 0},
          'options': {}, 'summary': {'other': 2}}}), 200);
      }));
    final result = await api.list(const AdminTransactionHistoryQuery(direction: 'DEBIT'));
    expect(result.summary['other'], 2); api.close();
  });
  test('historical missing and sub-kobo amounts remain explicit', () {
    expect(historyMoney(null), 'Not available in historical record');
    expect(historyMoney(0.005), contains('0.005'));
    expect(historyMoney(0), contains('0.00'));
  });
  for (final explicit in [false, true]) {
    testWidgets('Head Office accesses official requests directly without an approval grant: $explicit', (tester) async {
      await AdminSessionStore.saveAccess(AdminAccess(role: 'HEAD_OFFICE', permissions: explicit
        ? {'official_records.view', 'official_records.manage', 'official_records.approve', 'official_records.export'} : {'*'}));
      final api = CentralCustomerRecordsApi(client: MockClient((_) async => http.Response(jsonEncode({
        'data': {'items': [{'_id': 'local-request', 'reference': 'LOCAL-REQUEST',
          'status': 'REGISTERED', 'customer': 'local-customer', 'authority': 'Local fixture authority',
          'authorityReference': 'LOCAL-ONLY', 'legalBasis': 'Local test fixture',
          'start': '2026-12-01', 'end': '2026-12-01', 'categories': ['DATA'],
          'informationTypes': ['TRANSACTIONS'], 'preservation': false}], 'totalPages': 1},
      }), 200)));
      await tester.pumpWidget(MaterialApp(home: OfficialRecordsRequestsScreen(recordsApi: api)));
      await tester.pumpAndSettle();
      expect(find.text('Register official request'), findsOneWidget);
      expect(find.text('Export scoped CSV'), findsOneWidget);
      expect(find.text('Close and release preservation'), findsOneWidget);
      expect(find.text('Approve scoped disclosure'), findsNothing);
      expect(find.text('Handling history'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }
  for (final width in [400.0, 1200.0]) {
    testWidgets('all customer tabs and statement controls are reachable at width $width', (tester) async {
      tester.view.physicalSize = Size(width, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize); addTearDown(tester.view.resetDevicePixelRatio);
      final api = CentralCustomerRecordsApi(client: MockClient((_) async => http.Response(
        jsonEncode({'data': {'items': [{'fullName': 'Local fixture customer'}], 'page': 1, 'totalPages': 1}}), 200)));
      await tester.pumpWidget(MaterialApp(home: CentralCustomerRecordsScreen(
        customerId: 'local-customer-fixture', recordsApi: api)));
      await tester.pumpAndSettle();
      for (final label in [
        'Personal Information', 'Account Information', 'KYC and Verification History',
        'Complete Transaction History', 'Wallet and Balance History', 'Deposits and Withdrawals',
        'Transfers', 'Referrals and Commissions', 'Complaints and Support History',
        'Account Security and Login Activity', 'Admin Actions and Adjustments', 'Statements and Downloads',
      ]) { expect(find.text(label), findsOneWidget); }
      await tester.ensureVisible(find.text('Statements and Downloads'));
      await tester.tap(find.text('Statements and Downloads')); await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Download CSV'));
      expect(find.text('Download PDF'), findsOneWidget);
      expect(find.text('Download CSV'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }
}
