import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

// ignore: avoid_relative_lib_imports
import '../lib/admin/marketing_api.dart';
// ignore: avoid_relative_lib_imports
import '../lib/admin/marketing_poster_designer.dart';
// ignore: avoid_relative_lib_imports
import '../lib/admin/marketing_poster_model.dart';
// ignore: avoid_relative_lib_imports
import '../lib/admin/marketing_manager_records.dart';

/// In-memory fake. No network requests are made.
class _FakeApi extends MarketingApi {
  final savedPosters = <Map<String, dynamic>>[];
  final createKeys = <String>[];
  final updates = <Map<String, dynamic>>[];
  final actions = <Map<String, dynamic>>[];
  final downloads = <String>[];
  final uploads = <String>[];
  Object? failCreateOnce;
  Object? failUpdate;
  Object? failAction;
  Object? failDownload;

  @override
  Future<Map<String, dynamic>> managerRecords(String kind,
      {String category = '',
      String status = '',
      int page = 1,
      int limit = 20}) async {
    final items = savedPosters
        .where((r) => status.isEmpty || r['status'] == status)
        .toList();
    return {'items': items, 'total': items.length};
  }

  @override
  Future<Map<String, dynamic>> managerCreateRecord(
      String kind, Map<String, dynamic> payload,
      {required String idempotencyKey}) async {
    createKeys.add(idempotencyKey);
    final f = failCreateOnce;
    if (f != null) {
      failCreateOnce = null;
      throw f;
    }
    final existing =
        savedPosters.where((r) => r['_key'] == idempotencyKey).toList();
    if (existing.isNotEmpty) return existing.first;
    final rec = {
      '_id': 'poster-${savedPosters.length + 1}',
      '_key': idempotencyKey,
      'status': 'DRAFT',
      'revision': 1,
      'createdBy': 'author-1',
      'title': payload['title'],
      'description': payload['description'],
      'data': payload['data'],
    };
    savedPosters.add(rec);
    return rec;
  }

  @override
  Future<Map<String, dynamic>> managerUpdateRecord(
      String kind, String id, Map<String, dynamic> payload) async {
    updates.add({'id': id, ...payload});
    if (failUpdate != null) throw failUpdate!;
    final rec = savedPosters.firstWhere((r) => r['_id'] == id);
    rec
      ..['title'] = payload['title']
      ..['description'] = payload['description']
      ..['data'] = payload['data']
      ..['revision'] = (rec['revision'] as int) + 1;
    return Map<String, dynamic>.from(rec);
  }

  @override
  Future<Map<String, dynamic>> managerAction(
      String kind, String id, Map<String, dynamic> payload) async {
    actions.add({'id': id, ...payload});
    if (failAction != null) throw failAction!;
    final rec = savedPosters.firstWhere((r) => r['_id'] == id);
    rec
      ..['status'] = payload['status']
      ..['revision'] = (rec['revision'] as int) + 1;
    return Map<String, dynamic>.from(rec);
  }

  @override
  Future<Map<String, dynamic>> uploadAsset(
      String filename, String mime, Uint8List bytes,
      {required String idempotencyKey}) async {
    uploads.add(idempotencyKey);
    return {'_id': 'asset-9'};
  }

  @override
  Future<http.Response> downloadAsset(String id) async {
    downloads.add(id);
    if (failDownload != null) throw failDownload!;
    return http.Response.bytes(_png, 200);
  }
}

// 1x1 transparent PNG.
final _png = Uint8List.fromList(const [
  0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00, 0x00, 0x00, 0x0D,
  0x49, 0x48, 0x44, 0x52, 0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
  0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4, 0x89, 0x00, 0x00, 0x00,
  0x0B, 0x49, 0x44, 0x41, 0x54, 0x78, 0x9C, 0x63, 0x60, 0x00, 0x02, 0x00,
  0x00, 0x05, 0x00, 0x01, 0x7A, 0x5E, 0xAB, 0x3F, 0x00, 0x00, 0x00, 0x00, 0x49,
  0x45, 0x4E, 0x44, 0xAE, 0x42, 0x60, 0x82,
]);

Future<void> _pump(WidgetTester tester, Widget child,
    {Size size = const Size(1400, 1000)}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(home: Scaffold(body: child)));
  await tester.pumpAndSettle();
}

Future<void> _tapText(WidgetTester tester, String text) async {
  final f = find.text(text).first;
  await tester.ensureVisible(f);
  await tester.pumpAndSettle();
  await tester.tap(f);
  await tester.pumpAndSettle();
}

void main() {
  test('model validates limits and builds flat optional payload', () {
    const d = PosterDesign(title: 'T', headline: 'H', assetId: 'a1');
    final p = d.payload();
    expect(p['data']['category'], 'poster');
    expect(p['data']['posterSize'], 'portrait');
    expect(p['data']['assetId'], 'a1');
    final removed = d.copyWith(clearAsset: true).payload(existing: {
      '_id': 'x',
      'revision': 4,
      'data': {'assetId': 'a1'}
    });
    expect(removed['revision'], 4);
    expect((removed['data'] as Map).containsKey('assetId'), isTrue);
    expect(removed['data']['assetId'], isNull);
    expect(d.copyWith(headline: 'x' * 181).validate(), isNotEmpty);
    expect(d.copyWith(message: 'x' * 901).validate(), isNotEmpty);
    expect(posterImageProblem(_png, 5000, 300), contains('4096'));
    expect(posterImageMime(Uint8List.fromList([1, 2, 3])), isNull);
    final legacy = PosterDesign.fromRecord({
      'title': 'Old',
      'data': {'category': 'poster', 'headline': 'Old H'}
    });
    expect(legacy.template, 'spotlight');
    expect(legacy.assetId, isNull);
  });

  testWidgets('create, retry without duplicate, edit, submit locks', (tester) async {
    final api = _FakeApi()
      ..failCreateOnce = TimeoutException('slow');
    await _pump(tester,
        MarketingPosterDesigner(api: api, onAuthFailure: () {}));
    expect(find.text('Poster Designer'), findsOneWidget);
    expect(find.text('Export PNG'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('poster-title')), 'Eid promo');
    await tester.pump();
    await _tapText(tester, 'Save draft');
    expect(find.textContaining('will not create a duplicate'), findsOneWidget);
    await _tapText(tester, 'Save draft');
    expect(api.createKeys.length, 2);
    expect(api.createKeys[0], api.createKeys[1]);
    expect(api.savedPosters.length, 1);
    expect(find.text('All changes saved'), findsOneWidget);

    // Unsaved change blocks submission.
    await tester.enterText(
        find.byKey(const Key('poster-headline')), 'Sallah data offers');
    await tester.pump();
    expect(find.text('Unsaved changes'), findsOneWidget);
    await _tapText(tester, 'Submit for review');
    expect(api.actions, isEmpty);
    expect(find.textContaining('Save your changes before submitting'),
        findsWidgets);

    await _tapText(tester, 'Hausa');
    await _tapText(tester, 'Save draft');
    expect(api.updates.single['revision'], 1);
    expect(api.updates.single['data']['language'], 'Hausa');

    await _tapText(tester, 'Submit for review');
    await tester.enterText(
        find.byKey(const Key('poster-submit-reason')), 'Ready for Eid');
    await tester.tap(find.text('Submit'));
    await tester.pumpAndSettle();
    expect(api.actions.single['status'], 'SUBMITTED');
    expect(api.actions.single['revision'], 2);
    expect(api.actions.single['reason'], 'Ready for Eid');
    expect(find.textContaining('locked'), findsWidgets);
  });

  testWidgets('reopen legacy poster downloads private asset; 409 and 403',
      (tester) async {
    var authFailures = 0;
    final api = _FakeApi()
      ..savedPosters.add({
        '_id': 'legacy-1',
        'title': 'Ramadan data bundle post',
        'description': 'Old message',
        'status': 'DRAFT',
        'revision': 3,
        'data': {'category': 'poster', 'headline': 'Old', 'assetId': 'asset-1'},
      });
    await _pump(tester,
        MarketingPosterDesigner(api: api, onAuthFailure: () => authFailures++));
    await _tapText(tester, 'Ramadan data bundle post');
    expect(api.downloads, ['asset-1']);
    expect(find.textContaining('Legacy poster opened'), findsOneWidget);

    api.failUpdate = const MarketingApiException(409, 'stale');
    await tester.enterText(find.byKey(const Key('poster-cta')), 'Buy now');
    await tester.pump();
    await _tapText(tester, 'Save draft');
    expect(api.updates.single['id'], 'legacy-1');
    expect(api.updates.single['revision'], 3);
    expect(find.text('Reload latest version'), findsOneWidget);

    api.failUpdate = const MarketingApiException(403, 'no');
    await _tapText(tester, 'Save draft');
    expect(authFailures, 1);
  });

  testWidgets('PNG export hands exact-size real bytes to the sink',
      (tester) async {
    final saved = <(String, Uint8List)>[];
    final api = _FakeApi();
    await _pump(
        tester,
        MarketingPosterDesigner(
            api: api,
            onAuthFailure: () {},
            jpgSupported: false,
            saveSink: (name, ext, bytes) async {
              saved.add((name, bytes));
              return PosterSaveResult.saved;
            }));
    await tester.ensureVisible(find.text('Export PNG'));
    await tester.pumpAndSettle();
    await tester.runAsync(() async {
      await tester.tap(find.text('Export PNG'));
      for (var i = 0; i < 40 && saved.isEmpty; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 50));
        await tester.pump();
      }
    });
    await tester.pumpAndSettle();
    expect(saved, hasLength(1));
    expect(saved.single.$1, endsWith('-draft.png'));
    final bytes = saved.single.$2;
    expect(bytes.sublist(0, 4), [0x89, 0x50, 0x4E, 0x47]);
    final size = await tester.runAsync(() async {
      final codec = await ui.instantiateImageCodec(bytes);
      final f = await codec.getNextFrame();
      return (f.image.width, f.image.height);
    });
    expect(size, (1080, 1350));
    expect(find.textContaining('PNG saved'), findsOneWidget);
    // JPG is honestly disabled where conversion is unsupported.
    final jpg = tester.widget<OutlinedButton>(
        find.ancestor(of: find.text('Export JPG'), matching: find.byWidgetPredicate((w) => w is OutlinedButton)));
    expect(jpg.onPressed, isNull);
  });

  testWidgets('cancelled export reports cancellation, not success',
      (tester) async {
    var calls = 0;
    await _pump(
        tester,
        MarketingPosterDesigner(
            api: _FakeApi(),
            onAuthFailure: () {},
            saveSink: (n, e, b) async {
              calls++;
              return PosterSaveResult.cancelled;
            }));
    await tester.ensureVisible(find.text('Export PNG'));
    await tester.pumpAndSettle();
    await tester.runAsync(() async {
      await tester.tap(find.text('Export PNG'));
      for (var i = 0; i < 40 && calls == 0; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 50));
        await tester.pump();
      }
    });
    await tester.pumpAndSettle();
    expect(calls, 1);
    expect(find.text('Export cancelled. Nothing was saved.'), findsOneWidget);
  });

  testWidgets('narrow 320 width with large font renders without overflow',
      (tester) async {
    tester.view.physicalSize = const Size(320, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
        home: MediaQuery(
            data: const MediaQueryData(
                size: Size(320, 900), textScaler: TextScaler.linear(1.6)),
            child: Scaffold(
                body: MarketingPosterDesigner(
                    api: _FakeApi(), onAuthFailure: () {})))));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('Save draft'), findsOneWidget);
  });

  testWidgets('Approval Center detail renders designer artwork, no SVG',
      (tester) async {
    final api = _FakeApi()
      ..savedPosters.add({
        '_id': 'p1',
        'title': 'Designed poster',
        'description': 'Msg',
        'status': 'SUBMITTED',
        'revision': 2,
        'createdBy': 'someone-else',
        'data': {
          'category': 'poster',
          'headline': 'Hello',
          'posterTemplate': 'split',
          'posterSize': 'story',
          'assetId': 'asset-7',
        },
      });
    await _pump(
        tester,
        MarketingRecordsModule(
            api: api,
            kind: 'content',
            status: 'SUBMITTED',
            allowCreate: false,
            title: 'Approval Center',
            subtitle: 'x',
            actorId: 'reviewer',
            onAuthFailure: () {}));
    await _tapText(tester, 'Designed poster');
    expect(find.textContaining('Split template'), findsOneWidget);
    expect(find.textContaining('1080 x 1920'), findsOneWidget);
    expect(api.downloads, ['asset-7']);
    expect(find.text('Export SVG layout'), findsNothing);
  });
}
