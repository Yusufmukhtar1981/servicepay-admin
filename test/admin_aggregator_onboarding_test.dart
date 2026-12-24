import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:servicepay_app/admin/admin_aggregator_onboarding_screen.dart';

void main() {
  testWidgets('loads the report and changes the period', (tester) async {
    final periods = <String?>[];
    final client = MockClient((request) async {
      periods.add(request.url.queryParameters['period']);
      return http.Response(
          jsonEncode({
            'success': true,
            'total': 1,
            'totals': {'aggregators': 1, 'newCustomers': 2},
            'aggregators': [
              {
                'fullName': 'Agg One',
                'status': 'ACTIVE',
                'territoryIssues': ['No active State Manager']
              }
            ]
          }),
          200);
    });
    await tester.pumpWidget(MaterialApp(
        home: AdminAggregatorOnboardingScreen(
            client: client, tokenLoader: () async => 't')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Daily'));
    await tester.pumpAndSettle();
    expect(periods, ['MONTHLY', 'DAILY']);
    await tester.scrollUntilVisible(find.textContaining('Agg One'), 200,
        scrollable: find.byType(Scrollable).first);
    expect(find.textContaining('Fix territory'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
