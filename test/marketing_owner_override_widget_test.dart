import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

// ignore: avoid_relative_lib_imports
import '../lib/admin/marketing_api.dart';
// ignore: avoid_relative_lib_imports
import '../lib/admin/marketing_manager_panels.dart';
// ignore: avoid_relative_lib_imports
import '../lib/admin/marketing_manager_records.dart';

class _OwnerApi extends MarketingApi {
  int approvals = 0;
  String status = 'SUBMITTED';
  Map<String, dynamic>? approval;
  String author = 'owner-fixture';
  final submissions = <Map<String, dynamic>>[];

  @override
  Future<Map<String, dynamic>> managerRecords(String kind,
          {String category = '',
          String status = '',
          int page = 1,
          int limit = 20}) async =>
      {
        'items': status.isEmpty || status == this.status
            ? [
                {
                  '_id': 'content-fixture',
                  'title': 'Disposable own draft',
                  'createdBy': author,
                  'status': this.status,
                  'revision': approval == null ? 2 : 3,
                  'data': {
                    'category': 'content',
                    if (approval != null) 'ownerOverride': approval
                  },
                }
              ]
            : [],
        'total': status.isEmpty || status == this.status ? 1 : 0,
      };

  @override
  Future<Map<String, dynamic>> managerOwnerOverride(
      String id, Map<String, dynamic> payload) async {
    expect(id, 'content-fixture');
    approvals++;
    submissions.add(payload);
    status = 'APPROVED';
    approval = {
      'actorId': 'owner-fixture',
      'timestamp': '2026-12-04T18:00:00Z',
      'submittedRevision': payload['revision'],
      'reason': payload['reason'],
    };
    return {'status': status};
  }
}

Future<void> _open(WidgetTester tester, _OwnerApi api,
    {bool authorized = true,
    bool approvalCenter = true,
    bool allowDirectOverride = false}) async {
  await tester.pumpWidget(MaterialApp(
    home: Scaffold(
      body: approvalCenter
          ? MarketingApprovalCenter(
              api: api,
              actorId: 'owner-fixture',
              canOwnerOverride: authorized,
              onAuthFailure: () => fail('Unexpected auth failure'))
          : MarketingRecordsModule(
              api: api,
              kind: 'content',
              title: 'Content Studio',
              subtitle: 'Disposable fixture',
              actorId: 'owner-fixture',
              canOwnerOverride: allowDirectOverride,
              onAuthFailure: () => fail('Unexpected auth failure')),
    ),
  ));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Disposable own draft'));
  await tester.pumpAndSettle();
}

void main() {
  for (final width in [320.0, 1440.0]) {
    testWidgets(
        'owner confirms a reason and sees the saved approval at width $width',
        (tester) async {
      tester.view.physicalSize = Size(width, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final api = _OwnerApi();
      addTearDown(api.close);
      await _open(tester, api);
      expect(find.text('Owner Override Approval'), findsOneWidget);
      await tester.tap(find.text('Owner Override Approval'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Confirm'));
      await tester.pumpAndSettle();
      expect(api.approvals, 0);
      expect(find.text('Confirm the owner override before approval.'),
          findsOneWidget);
      await tester.tap(find.byType(CheckboxListTile));
      await tester.tap(find.text('Confirm'));
      await tester.pumpAndSettle();
      expect(api.approvals, 0);
      expect(find.text('Add a short reason for the audit record.'),
          findsOneWidget);
      await tester.enterText(find.byType(TextField),
          'No independent administrator available; reviewed this revision.');
      await tester.tap(find.text('Confirm'));
      await tester.pumpAndSettle();
      expect(api.approvals, 1);
      expect(api.submissions.single['revision'], 2);
      expect(api.submissions.single['confirmed'], true);
      expect(api.submissions.single['noIndependentReviewer'], true);
      expect(api.status, 'APPROVED');
      expect(find.text('Nothing is waiting for review.'), findsOneWidget);
      expect(find.text('Owner Override Approved. Content remains unpublished.'),
          findsOneWidget);
      // The approved item correctly leaves the submitted-only queue. Its saved
      // status and audit details remain visible after navigation to Content.
      await _open(tester, api, approvalCenter: false);
      expect(find.text('Owner Override Approval'), findsNothing);
      expect(find.text('Owner: owner-fixture'), findsOneWidget);
      expect(find.text('Submitted revision: 2'), findsOneWidget);
      expect(
          find.text(
              'Reason: No independent administrator available; reviewed this revision.'),
          findsOneWidget);
      expect(find.text('Log as published'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets(
      'ungranted, unrelated and already reviewed content has no override button',
      (tester) async {
    for (final fixture in [
      (authorized: false, author: 'owner-fixture', status: 'SUBMITTED'),
      (authorized: true, author: 'other-author', status: 'SUBMITTED'),
      (authorized: true, author: 'owner-fixture', status: 'APPROVED'),
      (authorized: true, author: 'owner-fixture', status: 'DRAFT'),
    ]) {
      await tester.pumpWidget(const SizedBox());
      final api = _OwnerApi()
        ..author = fixture.author
        ..status = fixture.status;
      addTearDown(api.close);
      await _open(tester, api,
          authorized: fixture.authorized,
          approvalCenter: fixture.status == 'SUBMITTED',
          allowDirectOverride: fixture.authorized);
      expect(find.text('Owner Override Approval'), findsNothing);
      expect(api.approvals, 0);
    }
  });

  testWidgets('ordinary content screen retains no owner capability by default',
      (tester) async {
    final api = _OwnerApi();
    addTearDown(api.close);
    await _open(tester, api, approvalCenter: false);
    expect(find.text('Owner Override Approval'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
