import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:servicepay_app/admin/admin_transaction_history_api.dart';
import 'package:servicepay_app/admin/admin_transaction_history_section.dart';
import 'package:servicepay_app/admin/users_screen.dart';

Map<String, dynamic> _summary(String id,
        {String dir = 'CREDIT',
        Object? amount = 1500.5,
        Object? before = 100,
        Object? after = 1600.5,
        Map<String, dynamic>? actor,
        String? reason}) =>
    <String, dynamic>{
      'id': id,
      'recordSource': 'LEDGER',
      'reference': 'REF-$id',
      'customer': <String, dynamic>{
        'id': 'cus1',
        'name': 'Ada Obi',
        'phoneMasked': '0803****21',
        'emailMasked': 'a***@mail.ng'
      },
      'serviceType': 'ADMIN_ADJUSTMENT',
      'status': 'POSTED',
      'statusRaw': 'posted',
      'direction': dir,
      'amount': amount,
      'fee': null,
      'totalAmount': '',
      'balanceBefore': before,
      'balanceAfter': after,
      'createdAt': '2025-03-04T10:11:12.000Z',
      'source': 'ADMIN_ADJUSTMENT',
      'provider': null,
      'providerReference': null,
      'reason': reason,
      'description': null,
      'actor': actor,
    };

Map<String, dynamic> _list(List<Map<String, dynamic>> items,
        {int page = 1, int totalPages = 2}) =>
    <String, dynamic>{
      'success': true,
      'data': <String, dynamic>{
        'items': items,
        'pagination': <String, dynamic>{
          'page': page,
          'limit': 20,
          'total': 25,
          'totalPages': totalPages
        },
        'options': <String, dynamic>{
          'types': <String>['ADMIN_ADJUSTMENT', 'LEGACY_THING'],
          'providers': <String>['VTPASS'],
          'sources': <String>['ADMIN_ADJUSTMENT', 'feature-payment'],
          'statuses': <String>['POSTED', 'SUCCESSFUL'],
        },
      },
    };

AdminTransactionHistoryApi _api(
        Future<http.Response> Function(http.Request r) handler) =>
    AdminTransactionHistoryApi(
      client: MockClient(handler),
      baseUrl: 'https://staging.example/api',
      tokenProvider: () async => 'tok',
    );

Future<void> _pump(WidgetTester tester, Widget child,
    {Size size = const Size(1200, 1800)}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: SingleChildScrollView(child: child))));
  await tester.pumpAndSettle();
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  test('query drops empties and detail id is encoded', () async {
    final List<Uri> seen = <Uri>[];
    final AdminTransactionHistoryApi api = _api((http.Request r) async {
      seen.add(r.url);
      expect(r.headers['Authorization'], 'Bearer tok');
      return http.Response(
          jsonEncode(<String, dynamic>{
            'success': true,
            'data': _summary('transfer:abc/1')
          }),
          200);
    });
    await api.detail('transfer:abc/1');
    expect(seen.single.toString(),
        'https://staging.example/api/admin/transaction-history/transfer%3Aabc%2F1');
    expect(
        const AdminTransactionHistoryQuery(customerId: 'c1', minAmount: ' ')
            .toParams(),
        <String, String>{
          'customerId': 'c1',
          'sortBy': 'createdAt',
          'sortOrder': 'desc',
          'page': '1',
          'limit': '20'
        });
  });

  testWidgets('filters and pagination send server-option values',
      (WidgetTester tester) async {
    final List<Uri> seen = <Uri>[];
    final AdminTransactionHistoryApi api = _api((http.Request r) async {
      seen.add(r.url);
      final int page = int.parse(r.url.queryParameters['page'] ?? '1');
      return http.Response(
          jsonEncode(_list(<Map<String, dynamic>>[_summary('ledger:$page')],
              page: page)),
          200);
    });
    await _pump(tester,
        AdminTransactionHistorySection(customerId: 'cus1', api: api));
    expect(seen.last.queryParameters['customerId'], 'cus1');
    expect(find.text('Page 1 of 2'), findsOneWidget);

    await tester.tap(find.byKey(const Key('history-next')));
    await tester.pumpAndSettle();
    expect(seen.last.queryParameters['page'], '2');
    expect(find.text('Page 2 of 2'), findsOneWidget);

    await tester.tap(find.byKey(const Key('history-filter-Type')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Legacy Thing').last);
    await tester.pumpAndSettle();
    expect(seen.last.queryParameters['serviceType'], 'LEGACY_THING');
    expect(seen.last.queryParameters['page'], '1');

    await tester.enterText(find.byKey(const Key('history-min')), '50');
    await tester.enterText(find.byKey(const Key('history-max')), '900');
    await tester.enterText(find.byKey(const Key('history-search')), 'REF-9');
    await tester.tap(find.byKey(const Key('history-apply')));
    await tester.pumpAndSettle();
    expect(seen.last.queryParameters['minAmount'], '50');
    expect(seen.last.queryParameters['maxAmount'], '900');
    expect(seen.last.queryParameters['search'], 'REF-9');
  });

  testWidgets('credit and debit details show actor, reason and balances',
      (WidgetTester tester) async {
    final AdminTransactionHistoryApi api = _api((http.Request r) async {
      if (r.url.path.endsWith('/admin/transaction-history')) {
        return http.Response(
            jsonEncode(_list(<Map<String, dynamic>>[
              _summary('ledger:c',
                  actor: <String, dynamic>{'id': 'adm7', 'name': 'Bisi HO'},
                  reason: 'Goodwill credit'),
              _summary('ledger:d',
                  dir: 'DEBIT',
                  before: 2000,
                  after: 1500,
                  amount: 500,
                  actor: <String, dynamic>{'id': 'adm8', 'name': 'Tunde HO'},
                  reason: 'Duplicate correction'),
            ], totalPages: 1)),
            200);
      }
      final String id = Uri.decodeComponent(r.url.pathSegments.last);
      final Map<String, dynamic> s = id == 'ledger:c'
          ? _summary(id,
              actor: <String, dynamic>{'id': 'adm7', 'name': 'Bisi HO'},
              reason: 'Goodwill credit')
          : _summary(id,
              dir: 'DEBIT',
              before: 2000,
              after: 1500,
              amount: 500,
              actor: <String, dynamic>{'id': 'adm8', 'name': 'Tunde HO'},
              reason: 'Duplicate correction');
      return http.Response(
          jsonEncode(<String, dynamic>{
            'success': true,
            'data': <String, dynamic>{
              ...s,
              'details': <dynamic>[
                <String, dynamic>{'label': 'Adjustment reference', 'value': 'ADJ-1'}
              ],
              'ledgerEvents': <dynamic>[],
              'related': <dynamic>[],
              'notes': <String>['Recorded by wallet ledger.'],
            }
          }),
          200);
    });
    await _pump(tester, AdminTransactionHistorySection(api: api));

    await tester.tap(find.byKey(const Key('history-row-ledger:c')));
    await tester.pumpAndSettle();
    expect(find.text('Bisi HO (ID adm7)'), findsOneWidget);
    expect(find.text('Goodwill credit'), findsWidgets);
    expect(find.text('NGN 100.00'), findsOneWidget);
    expect(find.text('NGN 1,600.50'), findsWidgets);
    expect(find.text('ADJ-1'), findsOneWidget);
    // Null fee and empty total are unknown, never zero.
    expect(find.text('NGN 0.00'), findsNothing);
    expect(find.text('Unknown'), findsWidgets);
    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('history-row-ledger:d')));
    await tester.pumpAndSettle();
    expect(find.text('Tunde HO (ID adm8)'), findsOneWidget);
    expect(find.text('NGN 2,000.00'), findsOneWidget);
    expect(find.text('NGN 1,500.00'), findsWidgets);
    expect(find.text('DEBIT'), findsWidgets);
  });

  testWidgets('null amounts and balances render explicitly',
      (WidgetTester tester) async {
    final AdminTransactionHistoryApi api = _api((_) async => http.Response(
        jsonEncode(_list(<Map<String, dynamic>>[
          _summary('tx:n', dir: 'UNKNOWN', amount: null, before: null, after: '')
        ], totalPages: 1)),
        200));
    await _pump(tester, AdminTransactionHistorySection(api: api),
        size: const Size(320, 2400));
    expect(find.text('Amount unknown'), findsOneWidget);
    expect(find.text('Balance after: Not recorded'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('401/403 clears stale rows', (WidgetTester tester) async {
    int status = 200;
    final AdminTransactionHistoryApi api = _api((_) async => status == 200
        ? http.Response(
            jsonEncode(_list(<Map<String, dynamic>>[_summary('tx:1')])), 200)
        : http.Response('{"message":"Forbidden"}', status));
    await _pump(tester, AdminTransactionHistorySection(api: api));
    expect(find.byKey(const Key('history-row-tx:1')), findsOneWidget);
    for (final int code in <int>[403, 401]) {
      status = code;
      await tester.tap(find.byTooltip('Refresh history'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('history-row-tx:1')), findsNothing);
      expect(find.text('Access unavailable'), findsOneWidget);
      status = 200;
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('history-row-tx:1')), findsOneWidget);
    }
  });

  testWidgets('export downloads CSV with BOM, handles error and cancel',
      (WidgetTester tester) async {
    Completer<http.Response>? pending;
    int exportStatus = 200;
    final List<String> saved = <String>[];
    final AdminTransactionHistoryApi api = _api((http.Request r) async {
      if (r.url.path.endsWith('export.csv')) {
        expect(r.url.queryParameters.containsKey('page'), isFalse);
        if (pending != null) return pending.future;
        if (exportStatus != 200) {
          return http.Response('{"message":"Export failed upstream"}', 500);
        }
        return http.Response.bytes(utf8.encode('\uFEFFid,amount\ntx:1,\n'), 200,
            headers: <String, String>{
              'content-type': 'text/csv; charset=utf-8',
              'content-disposition': 'attachment; filename="history.csv"'
            });
      }
      return http.Response(
          jsonEncode(_list(<Map<String, dynamic>>[_summary('tx:1')])), 200);
    });
    await _pump(
        tester,
        AdminTransactionHistorySection(
            api: api,
            downloader: (String csv, String name) => saved.add('$name|$csv')));

    await tester.tap(find.byKey(const Key('history-export')));
    await tester.pumpAndSettle();
    expect(saved.single, 'history.csv|\uFEFFid,amount\ntx:1,\n');

    exportStatus = 500;
    await tester.tap(find.byKey(const Key('history-export')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Export failed'), findsOneWidget);
    expect(saved.length, 1);

    pending = Completer<http.Response>();
    await tester.tap(find.byKey(const Key('history-export')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('history-export-cancel')));
    await tester.pump();
    pending.complete(http.Response('a,b', 200,
        headers: <String, String>{'content-type': 'text/csv'}));
    await tester.pumpAndSettle();
    expect(find.textContaining('Export cancelled'), findsOneWidget);
    expect(saved.length, 1);
  });

  test('profile Transactions visibility is not gated by edit rights', () {
    // Scoped transactions.view is NOT elevated to global financial history.
    expect(
        customerTransactionsVisible(
            role: 'SUPPORT', permissions: <String>{'transactions.view'}),
        isFalse);
    expect(customerTransactionsVisible(role: 'HEAD_OFFICE', permissions: <String>{}),
        isTrue);
    expect(
        customerTransactionsVisible(
            role: 'HEAD_OFFICE',
            permissions: <String>{'transactions.view'}),
        isTrue);
    expect(canViewFullTransactionHistory(null), isFalse);
    expect(
        customerTransactionsVisible(
            role: 'SUPPORT', permissions: <String>{'users.view'}),
        isFalse);
  });
}
