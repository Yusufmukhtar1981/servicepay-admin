import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

// ignore: avoid_relative_lib_imports
import '../lib/admin/marketing_hub_screen.dart';
// ignore: avoid_relative_lib_imports
import '../lib/admin/main_navigation.dart';
// ignore: avoid_relative_lib_imports
import '../lib/admin/admin_permissions.dart';
// ignore: avoid_relative_lib_imports
import '../lib/admin/marketing_api.dart';

class FakeMarketingApi extends MarketingApi {
  Object? recordsError;
  Object? generateError;
  final generateKeys = <String>[];
  final created = <String, Map<String, dynamic>>{};
  final createKeys = <String>[];
  int recordsCalls = 0;
  bool closed = false;

  @override
  Future<Map<String, dynamic>> schema() async => {
        'permissions': ['marketing.view'],
        'limits': {},
        'kinds': {},
      };

  @override
  Future<Map<String, dynamic>> overview(Map<String, String> query) async => {};

  @override
  Future<Map<String, dynamic>> records(String kind,
          {int page = 1,
          int limit = 20,
          String search = '',
          String status = '',
          Map<String, String> filters = const {}}) async =>
      {'items': [], 'total': 0};

  @override
  Future<Map<String, dynamic>> activity({int page = 1, int limit = 30}) async =>
      {'items': [], 'total': 0};

  @override
  Future<Map<String, dynamic>> performanceContext() async =>
      {'headOffice': true, 'manager': true, 'superAdmin': false};

  @override
  Future<Map<String, dynamic>> performanceDepartment(
          {String period = 'MONTHLY',
          String? from,
          String? to,
          int page = 1,
          int limit = 20,
          String search = ''}) async =>
      {};

  Map<String, dynamic> get workspace => {
        'actorId': 'admin-1',
        'modules': [],
        'settings': {
          'approvedFacts': 'ServicePay sells airtime and data.',
          'dailyLimit': 10,
          'revision': 1
        },
        'ai': {
          'configured': true,
          'enabled': true,
          'usedToday': 2,
          'dailyLimit': 10
        },
        'integrations': [
          {
            'name': 'Instagram',
            'status': 'NOT_CONNECTED',
            'detail': 'Manual posting only'
          }
        ],
        'summary': {
          'content': 3,
          'pendingReviews': 1,
          'leads': 4,
          'referralPlans': 0
        },
        'limitations': ['No automatic publishing.'],
      };

  @override
  Future<Map<String, dynamic>> managerWorkspace() async => workspace;

  @override
  Future<Map<String, dynamic>> managerRecords(String kind,
      {String category = '',
      String status = '',
      int page = 1,
      int limit = 20}) async {
    recordsCalls++;
    if (recordsError != null) throw recordsError!;
    return {
      'items': [
        {
          '_id': 'r1',
          'title': kind == 'lead' ? 'Amina Bello' : 'Ramadan data bundle post',
          'status': kind == 'lead' ? 'CONSENTED' : 'DRAFT',
          'revision': 2,
          'createdBy': 'admin-1',
          'data': {'category': category.isEmpty ? 'content' : category},
        }
      ],
      'total': 1,
      'page': page,
      'limit': limit,
    };
  }

  @override
  Future<Map<String, dynamic>> managerCreateRecord(
      String kind, Map<String, dynamic> payload,
      {required String idempotencyKey}) async {
    created[kind] = payload;
    createKeys.add(idempotencyKey);
    return {'_id': 'new', ...payload, 'status': 'DRAFT', 'revision': 1};
  }

  @override
  Future<Map<String, dynamic>> managerGenerate(Map<String, dynamic> payload,
      {required String idempotencyKey}) async {
    generateKeys.add(idempotencyKey);
    if (generateError != null) {
      final e = generateError!;
      generateError = null;
      throw e;
    }
    return {
      '_id': 'g1',
      'title': 'Generated draft',
      'status': 'DRAFT',
      'description': 'Pay bills fast.',
      'data': {'headline': 'Bills in seconds'}
    };
  }

  @override
  void close() => closed = true;
}

Future<void> _pump(WidgetTester tester, FakeMarketingApi api,
    {String role = 'HEAD_OFFICE'}) async {
  await tester.pumpWidget(MaterialApp(
    home: Scaffold(body: MarketingHubScreen(role: role, api: api)),
  ));
  await tester.pumpAndSettle();
}

Future<void> _open(WidgetTester tester, String label) async {
  final finder = find.text(label).first;
  await tester.ensureVisible(finder);
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
  for (final width in [320.0, 1440.0]) {
    testWidgets('every marketing destination opens at ${width.toInt()}px',
        (tester) async {
      tester.view.physicalSize = Size(width, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final api = FakeMarketingApi();
      await _pump(tester, api);
      final originalErrorHandler = FlutterError.onError;
      addTearDown(() => FlutterError.onError = originalErrorHandler);
      final layoutFailures = <String>[];
      FlutterError.onError = (details) {
        FlutterError.dumpErrorToConsole(details, forceReport: true);
        originalErrorHandler?.call(details);
      };
      for (final module in marketingHubModules) {
        await _open(tester, module.$2);
        if (tester.takeException() != null) {
          layoutFailures.add(module.$2);
        }
      }
      FlutterError.onError = originalErrorHandler;
      expect(layoutFailures, isEmpty);
      expect(api.generateKeys, isEmpty);
      expect(api.created, isEmpty);
      // Dispose the performance refresh timer before leaving the test.
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }

  test('destination is limited to Head Office administrators', () {
    final labels = AdminMainNavigation.visibleDestinationLabels(
      const AdminAccess(role: 'HEAD_OFFICE', permissions: <String>{}),
    );
    expect(labels.where((s) => s == 'Marketing & AI Manager'), hasLength(1));
    for (final role in ['STAFF', 'CUSTOMER', 'MARKETING_OFFICER', 'SVP']) {
      expect(canAccessMarketingHubNavigation(role), isFalse);
    }
  });

  testWidgets('staff role is denied and never calls the API', (tester) async {
    final api = FakeMarketingApi();
    await _pump(tester, api, role: 'STAFF');
    expect(find.text('Administrator access required.'), findsOneWidget);
    expect(api.recordsCalls, 0);
  });

  testWidgets('native menu exposes all modules and switches between them',
      (tester) async {
    final api = FakeMarketingApi();
    await _pump(tester, api);
    expect(find.text('Drafts move only when a person approves them.'),
        findsOneWidget);
    for (final m in marketingHubModules) {
      expect(find.text(m.$2), findsWidgets);
    }
    await _open(tester, 'WhatsApp Leads');
    expect(find.text('Amina Bello'), findsOneWidget);
    await _open(tester, 'Poster Designer');
    expect(find.text('Ramadan data bundle post'), findsOneWidget);
  });

  testWidgets('creates a content draft and a consented lead', (tester) async {
    final api = FakeMarketingApi();
    await _pump(tester, api);
    await _open(tester, 'Content Studio');
    await tester.tap(find.text('New draft'));
    await tester.pumpAndSettle();
    await tester.enterText(
        find.widgetWithText(TextField, 'Title'), 'Eid promo');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(api.created['content']?['title'], 'Eid promo');
    expect((api.created['content']?['data'] as Map)['category'], 'content');
    expect(api.createKeys.single.length, inInclusiveRange(16, 100));

    await _open(tester, 'WhatsApp Leads');
    await tester.tap(find.text('New lead'));
    await tester.pumpAndSettle();
    await tester.enterText(
        find.widgetWithText(TextField, 'Lead name'), 'Musa Ibrahim');
    await tester.enterText(
        find.widgetWithText(TextField, 'WhatsApp number'), '+2348030000000');
    await tester.tap(find.byType(Switch));
    await tester.pump();
    await tester.enterText(find.widgetWithText(TextField, 'Consent evidence'),
        'Signed form at Kano event');
    await tester.ensureVisible(find.text('Save'));
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    final data = api.created['lead']?['data'] as Map;
    expect(data['consent'], isTrue);
    expect(data['contact'], '+2348030000000');
  });

  testWidgets('generation timeout keeps the same key and does not retry',
      (tester) async {
    tester.view.physicalSize = const Size(1000, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final api = FakeMarketingApi()..generateError = TimeoutException('slow');
    await _pump(tester, api);
    await _open(tester, 'AI Marketing Manager');
    await tester.enterText(
        find.widgetWithText(TextField, 'What should be drafted?'),
        'Electricity bill post for Kaduna');
    await tester.tap(find.text('Generate draft'));
    await tester.pumpAndSettle();
    expect(api.generateKeys, hasLength(1));
    expect(find.text('Retry same request'), findsOneWidget);
    await tester.ensureVisible(find.text('Retry same request'));
    await tester.tap(find.text('Retry same request'));
    await tester.pumpAndSettle();
    expect(api.generateKeys, hasLength(2));
    expect(api.generateKeys[0], api.generateKeys[1]);
    expect(find.text('Generated draft'), findsOneWidget);
  });

  testWidgets('320px layout has no overflow', (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final api = FakeMarketingApi();
    await _pump(tester, api);
    expect(tester.takeException(), isNull);
    await _open(tester, 'Content Studio');
    expect(tester.takeException(), isNull);
    expect(find.text('Swipe to see all marketing tools'), findsOneWidget);
    await _open(tester, 'Settings');
    expect(find.text('Approved product facts'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('auth failure clears records', (tester) async {
    final api = FakeMarketingApi();
    await _pump(tester, api);
    await _open(tester, 'Content Studio');
    expect(find.text('Ramadan data bundle post'), findsOneWidget);
    api.recordsError = const MarketingApiException(401, 'expired');
    await tester.tap(find.byTooltip('Refresh'));
    await tester.pumpAndSettle();
    expect(find.text('Ramadan data bundle post'), findsNothing);
    expect(find.text('Access to the marketing workspace was refused.'),
        findsOneWidget);
  });
}
