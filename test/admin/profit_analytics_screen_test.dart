import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:servicepay_app/admin/profit_analytics_api.dart';
import 'package:servicepay_app/admin/profit_analytics_screen.dart';

http.Response _json(int status, Map<String, Object?> body) =>
    http.Response(jsonEncode(body), status);

void main() {
  testWidgets(
      'renders Profit Analytics KPIs, periods, service breakdown, customer drill-down, and exports',
      (WidgetTester tester) async {
    final List<String> requestedPaths = <String>[];
    String? downloadedFile;

    final MockClient client = MockClient((http.Request req) async {
      requestedPaths.add('${req.url.path}?${req.url.query}');
      if (req.url.path.endsWith('/overview')) {
        return _json(200, <String, Object?>{
          'success': true,
          'data': <String, Object?>{
            'period': req.url.queryParameters['period'] ?? 'this_month',
            'timezone': 'Africa/Lagos',
            'overview': <String, Object?>{
              'totalGrossRevenue': 15000.0,
              'verifiedGrossRevenue': 10000.0,
              'totalProviderCost': 9500.0,
              'totalNetProfit': 500.0,
              'totalSuccessfulTransactions': 15,
              'verifiedProfitTransactions': 10,
              'unverifiedProfitTransactions': 5,
              'averageProfitPerTransaction': 50.0,
              'failedTransactions': 2,
              'pendingTransactions': 1,
              'refundedTransactions': 3,
              'totalRefundedAmount': 1200.0,
            },
            'services': <Map<String, Object?>>[
              <String, Object?>{
                'serviceKey': 'DATA',
                'label': 'Data',
                'grossRevenue': 10000.0,
                'providerCost': 9500.0,
                'netProfit': 500.0,
                'transactionCount': 10,
                'verifiedCount': 10,
                'unverifiedCount': 0,
              },
              <String, Object?>{
                'serviceKey': 'AIRTIME',
                'label': 'Airtime',
                'grossRevenue': 5000.0,
                'providerCost': 0.0,
                'netProfit': 0.0,
                'transactionCount': 5,
                'verifiedCount': 0,
                'unverifiedCount': 5,
              },
            ],
            'trends': <String, Object?>{
              'daily': <Map<String, Object?>>[
                <String, Object?>{
                  'bucket': '2026-12-10',
                  'grossRevenue': 10000.0,
                  'providerCost': 9500.0,
                  'netProfit': 500.0,
                  'successfulTransactions': 10,
                },
              ],
              'weekly': const <Map<String, Object?>>[],
              'monthly': const <Map<String, Object?>>[],
              'yearly': const <Map<String, Object?>>[],
            },
          },
        });
      }
      if (req.url.path.endsWith('/customers')) {
        return _json(200, <String, Object?>{
          'success': true,
          'data': <String, Object?>{
            'items': <Map<String, Object?>>[
              <String, Object?>{
                'customerId': '65f1a2b3c4d5e6f7a8b9c0d1',
                'customerName': 'Amina Musa',
                'phone': '08012345678',
                'totalTransactions': 10,
                'verifiedTransactions': 10,
                'unverifiedTransactions': 0,
                'totalAmountPaid': 10000.0,
                'totalProviderCost': 9500.0,
                'totalProfitGenerated': 500.0,
              },
            ],
            'page': 1,
            'limit': 25,
            'total': 1,
            'pages': 1,
          },
        });
      }
      if (req.url.path.contains('/customers/65f1a2b3c4d5e6f7a8b9c0d1/transactions') ||
          req.url.path.endsWith('/transactions')) {
        return _json(200, <String, Object?>{
          'success': true,
          'data': <String, Object?>{
            'items': <Map<String, Object?>>[
              <String, Object?>{
                'transactionId': 'tx1',
                'reference': 'DATA-REF-1001',
                'customerId': '65f1a2b3c4d5e6f7a8b9c0d1',
                'customerName': 'Amina Musa',
                'phone': '08012345678',
                'serviceType': 'DATA',
                'amountPaid': 1000.0,
                'providerCost': 950.0,
                'netProfit': 50.0,
                'status': 'SUCCESSFUL',
                'profitStatus': 'VERIFIED',
                'profitLabel': 'Verified Profit',
                'createdAt': '2026-12-10T10:00:00.000Z',
              },
            ],
            'page': 1,
            'limit': 25,
            'total': 1,
            'pages': 1,
          },
        });
      }
      if (req.url.path.endsWith('/export')) {
        return http.Response.bytes(
          <int>[0x50, 0x4b, 0x03, 0x04, 0x14],
          200,
          headers: <String, String>{
            'content-disposition':
                'attachment; filename="ServicePay-Customer-Profit-2026-12-10.xlsx"',
          },
        );
      }
      return _json(404, <String, Object?>{'success': false});
    });

    final ProfitAnalyticsApi api = ProfitAnalyticsApi(
      client: client,
      tokenLoader: () async => 'test-admin-jwt',
      downloadAdapter: (bytes, filename, contentType) async {
        downloadedFile = filename;
      },
    );

    await tester.binding.setSurfaceSize(const Size(1280, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    addTearDown(client.close);

    await tester.pumpWidget(
      MaterialApp(home: ProfitAnalyticsScreen(api: api)),
    );
    await tester.pumpAndSettle();

    expect(find.text('ServicePay Profit Analytics'), findsOneWidget);
    expect(find.text('Total Net Profit'), findsOneWidget);
    expect(find.text('₦500.00'), findsWidgets);
    expect(find.text('Data'), findsOneWidget);
    expect(find.text('Airtime'), findsOneWidget);

    // Switch reporting period to Today
    await tester.tap(find.byKey(const Key('profit_period_today')));
    await tester.pumpAndSettle();
    expect(
      requestedPaths.any((p) => p.contains('/overview') && p.contains('period=today')),
      isTrue,
    );

    // Open Customer Profit tab and click customer to open individual profit history
    await tester.tap(find.text('Customer Profit (1)'));
    await tester.pumpAndSettle();
    expect(find.text('Amina Musa'), findsOneWidget);

    await tester.tap(find.text('Amina Musa'));
    await tester.pumpAndSettle();
    expect(find.text('DATA • DATA-REF-1001'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.close));
    await tester.pumpAndSettle();

    // Trigger Excel export
    await tester.tap(find.byKey(const Key('profit_export_menu_button')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Customer Profit Report (Excel .xlsx)'));
    await tester.pumpAndSettle();
    expect(downloadedFile, 'ServicePay-Customer-Profit-2026-12-10.xlsx');
    expect(tester.takeException(), isNull);
  });
}
