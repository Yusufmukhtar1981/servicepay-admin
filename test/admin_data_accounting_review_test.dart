import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:servicepay_app/admin/admin_data_accounting_review_api.dart';
import 'package:servicepay_app/admin/admin_data_accounting_review_screen.dart';

Map<String, dynamic> job(int i, {bool eligible = false}) => <String, dynamic>{
      'jobId': 'job-$i',
      'purchaseCreatedAt': '2025-01-01T10:00:00Z',
      'purchaseStatus': 'SUCCESSFUL',
      'accountingStatus': 'UNRESOLVED',
      'classification': i == 0 ? 'SUPPLIER_EVIDENCE_MISSING' : 'FULLY_VERIFIED_RECONCILED',
      'flags': <String>['NO_SUPPLIER_DEBIT'],
      'amountCharged': 500,
      'recordedSupplierCost': 480,
      'providerReportedAmount': 500,
      'verifiedSupplierCost': null,
      'commissionsCredited': 0,
      'eligibleCommission': null,
      'evidenceDigest': 'digest-$i',
      'missingEvidence': <String>['SUPPLIER_DEBIT_PROOF'],
      'recommendation': 'HOLD',
      'approvalEligible': eligible,
      'correctionProposal': null,
      'provider': <String, dynamic>{'reference': 'TA-$i', 'lookupMatched': true, 'supplierDebitVerified': false, 'supplierDebit': null},
      'ledger': <dynamic>[
        <String, dynamic>{'id': 'l1', 'direction': 'DEBIT', 'status': 'POSTED', 'amount': 500, 'reference': 'REF-$i', 'openingBalance': 1000, 'closingBalance': 500}
      ],
      'commissions': <dynamic>[],
      'beneficiaries': <dynamic>[
        <String, dynamic>{'role': 'AGENT', 'id': null, 'name': 'Chidi Okafor', 'currentRole': 'AGENT', 'currentStatus': 'ACTIVE', 'captured': true}
      ],
      'historicalRule': <String, dynamic>{'capturedAt': 'x', 'updatedAt': 'y', 'updatedAfterPurchase': false, 'ruleDigest': 'rd-1'},
      'integrity': <String, dynamic>{'singlePostedDebit': true, 'recordConflicts': false, 'ledgerBalanced': true},
    };

void main() {
  final List<http.Request> requests = <http.Request>[];

  MockClient client({bool eligible = false}) => MockClient((http.Request r) async {
        requests.add(r);
        final String p = r.url.path;
        expect(r.headers['Authorization'], 'Bearer test-token');
        if (r.method == 'POST') {
          final Map<String, dynamic> b = jsonDecode(r.body) as Map<String, dynamic>;
          return http.Response(
              jsonEncode(<String, dynamic>{
                'success': true,
                'financialWrites': 0,
                'executed': false,
                'review': <String, dynamic>{
                  'id': 'rv-1', 'actorId': 'a1', 'actorRole': 'HEAD_OFFICE', 'actorName': 'Amaka Eze',
                  'createdAt': '2025-02-02T09:00:00Z', 'decision': b['decision'], 'note': b['note'],
                  'evidenceDigest': b['evidenceDigest'], 'proposal': null, 'evidenceSnapshot': job(0), 'execution': 'NOT_EXECUTED'
                },
              }),
              200);
        }
        if (p.endsWith('/data-accounting-review')) {
          return http.Response(
              jsonEncode(<String, dynamic>{
                'success': true, 'asOf': '2025-02-01', 'cohortSize': 31, 'canReview': true,
                'financialExecutionEnabled': false,
                'totals': <String, dynamic>{'jobs': 31, 'verifiedSupplierCosts': null, 'customerCharged': 15500},
                'jobs': List<dynamic>.generate(31, (int i) => job(i, eligible: eligible)),
              }),
              200);
        }
        return http.Response(
            jsonEncode(<String, dynamic>{
              'success': true, 'job': job(0, eligible: eligible), 'reviews': <dynamic>[],
              'nextReviewCursor': null, 'canReview': true
            }),
            200);
      });

  Future<void> pump(WidgetTester t, {bool eligible = false}) async {
    t.view.physicalSize = const Size(1200, 2400);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    requests.clear();
    final AdminDataAccountingReviewApi api = AdminDataAccountingReviewApi(
        client: client(eligible: eligible), tokenLoader: () async => 'test-token');
    await t.pumpWidget(MaterialApp(theme: ThemeData(splashFactory: InkRipple.splashFactory), home: AdminDataAccountingReviewScreen(api: api)));
    await t.pumpAndSettle();
  }

  testWidgets('lists all 31 jobs and shows unknown amounts as unverified', (WidgetTester t) async {
    await pump(t);
    expect(find.textContaining('31 of 31 jobs'), findsOneWidget);
    expect(find.text('Unverified'), findsWidgets);
    expect(find.text('\u20A60.00'), findsNothing);
    await t.scrollUntilVisible(find.byKey(const ValueKey<String>('job-job-30')), 300);
    expect(find.byKey(const ValueKey<String>('job-job-30')), findsOneWidget);
  });

  testWidgets('detail blocks approval when not eligible', (WidgetTester t) async {
    await pump(t);
    await t.tap(find.byKey(const ValueKey<String>('job-job-0')));
    await t.pumpAndSettle();
    expect(requests.last.url.path, endsWith('/data-accounting-review/job-0'));
    expect(find.textContaining('Chidi Okafor'), findsOneWidget);
    final ChoiceChip approve = t.widget(find.byKey(const ValueKey<String>('decision-APPROVE_VERIFIED_CORRECTION')));
    expect(approve.onSelected, isNull);
    expect(find.textContaining('does NOT execute corrections'), findsWidgets);
  });

  testWidgets('decision request envelope and visible audit success', (WidgetTester t) async {
    await pump(t, eligible: true);
    await t.tap(find.byKey(const ValueKey<String>('job-job-0')));
    await t.pumpAndSettle();
    final Finder hold = find.byKey(const ValueKey<String>('decision-HOLD_SUPPLIER_EVIDENCE'));
    await t.ensureVisible(hold);
    await t.tap(hold);
    await t.enterText(find.byKey(const ValueKey<String>('decision-note')), 'Awaiting supplier statement');
    final Finder submit = find.byKey(const ValueKey<String>('submit-decision'));
    await t.ensureVisible(submit);
    await t.tap(submit);
    await t.pumpAndSettle();
    final http.Request post = requests.firstWhere((r) => r.method == 'POST');
    expect(post.url.path, endsWith('/job-0/decisions'));
    expect(post.headers['Idempotency-Key'], isNotEmpty);
    expect(jsonDecode(post.body), <String, dynamic>{
      'decision': 'HOLD_SUPPLIER_EVIDENCE',
      'note': 'Awaiting supplier statement',
      'evidenceDigest': 'digest-0',
    });
    expect(find.textContaining('Audit record saved'), findsOneWidget);
    expect(find.textContaining('NOT_EXECUTED'), findsWidgets);
    final Finder tile = find.byKey(const ValueKey<String>('review-rv-1'));
    await t.ensureVisible(tile);
    await t.tap(find.descendant(of: tile, matching: find.text('Hold: supplier evidence')));
    await t.pumpAndSettle();
    expect(find.text('Evidence at decision time'), findsOneWidget);
    expect(find.text('Snapshot digest'.toUpperCase()), findsOneWidget);
  });
}
