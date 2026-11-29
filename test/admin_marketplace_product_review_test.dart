import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:servicepay_app/admin/marketplace_review/product_image_gallery.dart';
import 'package:servicepay_app/admin/marketplace_review/product_review_api.dart';
import 'package:servicepay_app/admin/marketplace_review/product_review_screen.dart';

// Test fixtures only. Image URLs never resolve in widget tests, so network
// images render their broken state, which is what these tests inspect.
const _cdn = 'https://res.cloudinary.com/servicepay/image/upload/v1/p';

Map<String, dynamic> _product({
  String status = 'PENDING',
  int revision = 3,
  Object? review,
  bool withBusiness = true,
  bool legacyOnly = false,
  bool noImages = false,
}) =>
    {
      '_id': 'p77',
      'title': 'Ankara Tote Bag',
      'description': 'Hand-stitched tote, 40cm wide.',
      'category': 'Fashion',
      'price': 12500,
      'stock': 14,
      'status': status,
      'reviewRevision': revision,
      'review': review,
      if (!noImages && legacyOnly) 'imageUrl': '$_cdn/legacy.jpg',
      if (!noImages && !legacyOnly) ...{
        'imageUrl': '$_cdn/a.jpg',
        'imageUrls': ['$_cdn/a.jpg', '$_cdn/b.jpg', '$_cdn/c.jpg'],
        'imageDetails': [
          {
            'url': '$_cdn/a.jpg',
            'publicId': 'p/a',
            'width': 1600,
            'height': 1200,
            'bytes': 412300,
            'format': 'jpg'
          },
        ],
      },
      if (withBusiness)
        'business': {
          'storeName': 'Yaba Threads',
          'businessName': 'Yaba Threads Ltd',
          'phone': '08031234567',
          'state': 'Lagos',
          'lga': 'Yaba',
          'status': 'ACTIVE',
        },
    };

class _Backend {
  _Backend(this.product);
  Map<String, dynamic> product;
  int gets = 0;
  final patches = <Map<String, dynamic>>[];
  int patchStatus = 200;

  ProductReviewApi api() => ProductReviewApi(
        baseUrl: 'http://preview/api',
        tokenReader: () async => 'tok',
        client: MockClient((req) async {
          if (req.method == 'GET') {
            gets++;
            expect(req.url.path, '/api/admin/marketplace/products/p77');
            return http.Response(
                jsonEncode({'success': true, 'product': product}), 200);
          }
          expect(req.url.path, '/api/admin/marketplace/products/p77/status');
          patches.add(jsonDecode(req.body) as Map<String, dynamic>);
          if (patchStatus == 409) {
            return http.Response(
                jsonEncode({'success': false, 'message': 'Stale revision'}),
                409);
          }
          if (patchStatus != 200) {
            return http.Response(
                jsonEncode({'success': false, 'message': 'Reviewer lacks grant'}),
                patchStatus);
          }
          return http.Response(
              jsonEncode({'success': true, 'message': 'Decision recorded'}),
              200);
        }),
      );
}

Future<void> _pump(WidgetTester tester, _Backend backend,
    {Size size = const Size(390, 844), bool requireReason = false}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(
    home: AdminProductReviewScreen(
      productId: 'p77',
      api: backend.api(),
      requireReason: requireReason,
    ),
  ));
  await tester.pumpAndSettle();
}

Future<void> _act(WidgetTester tester, String key, String reason) async {
  await tester.ensureVisible(find.byKey(Key(key)));
  await tester.tap(find.byKey(Key(key)));
  await tester.pumpAndSettle();
  await tester.enterText(find.byKey(const Key('review-reason')), reason);
  await tester.tap(find.byKey(const Key('review-confirm')));
  await tester.pumpAndSettle();
}

void main() {
  group('image helpers', () {
    test('merges details, urls and legacy imageUrl without duplicates', () {
      final images = collectReviewImages(_product());
      expect(images.map((i) => i.url).toList(),
          ['$_cdn/a.jpg', '$_cdn/b.jpg', '$_cdn/c.jpg']);
      expect(images.first.width, 1600);
      expect(images[1].hasOriginalDimensions, isFalse);
    });

    test('legacy primary without metadata stays first; details never reorder',
        () {
      final images = collectReviewImages({
        'imageUrl': '$_cdn/legacy.jpg',
        'imageUrls': ['$_cdn/legacy.jpg', '$_cdn/new1.jpg', '$_cdn/new2.jpg'],
        'imageDetails': [
          {'url': '$_cdn/new2.jpg', 'width': 800, 'height': 600},
          {'url': '$_cdn/new1.jpg', 'width': 1024, 'height': 768},
        ],
      });
      expect(images.map((i) => i.url).toList(),
          ['$_cdn/legacy.jpg', '$_cdn/new1.jpg', '$_cdn/new2.jpg']);
      expect(images[0].hasOriginalDimensions, isFalse);
      expect(images[1].width, 1024);
      expect(images[2].width, 800);
    });

    test('legacy single imageUrl is still shown', () {
      final images = collectReviewImages(_product(legacyOnly: true));
      expect(images.single.url, '$_cdn/legacy.jpg');
    });

    test('cloudinary preview is bounded, other hosts untouched', () {
      expect(cloudinaryPreviewUrl('$_cdn/a.jpg', 200),
          'https://res.cloudinary.com/servicepay/image/upload/c_limit,w_200,q_auto,f_auto/v1/p/a.jpg');
      expect(cloudinaryPreviewUrl('https://cdn.example/x.jpg', 200),
          'https://cdn.example/x.jpg');
      const signed = 'https://res.cloudinary.com/servicepay/image/upload/s--fixture--/v1/photo.jpg';
      expect(cloudinaryPreviewUrl(signed, 200), signed);
    });

    test('reason validation', () {
      expect(validateReviewReason('short', required: true), isNotNull);
      expect(validateReviewReason('  ten chars ok  ', required: true), isNull);
      expect(validateReviewReason('', required: false), isNull);
      expect(validateReviewReason('x' * 501, required: false), isNotNull);
    });
  });

  testWidgets('detail is fetched from the API and shows gallery, metadata, '
      'business and manual notice at 390px', (tester) async {
    final backend = _Backend(_product());
    await _pump(tester, backend);
    expect(backend.gets, 1);
    expect(tester.takeException(), isNull);
    expect(find.text('Ankara Tote Bag'), findsOneWidget);
    expect(find.byKey(const Key('review-manual-notice')), findsOneWidget);
    expect(find.textContaining('does not automatically check'), findsOneWidget);
    // The detail list is lazy; scroll the vertical list to reach the strip.
    final list = find.byType(Scrollable).first;
    await tester.scrollUntilVisible(
        find.byKey(const Key('review-gallery-strip')), 150,
        scrollable: list);
    expect(find.textContaining('Original 1600 x 1200 px'), findsOneWidget);
    expect(find.text('3 photos submitted'), findsOneWidget);
    expect(find.byKey(const Key('review-gallery-strip')), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Yaba Threads Ltd'), 200,
        scrollable: list);
    expect(find.text('Yaba Threads Ltd'), findsOneWidget);
    // Missing business fields are labelled honestly.
    expect(find.text('Not provided'), findsWidgets);
  });

  testWidgets('selecting a thumbnail without dimensions says so',
      (tester) async {
    await _pump(tester, _Backend(_product()), size: const Size(1280, 900));
    await tester.ensureVisible(find.byKey(const Key('review-thumb-1')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('review-thumb-1')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Original dimensions not recorded'),
        findsOneWidget);
    expect(find.text('Photo 2'), findsOneWidget);
  });

  testWidgets('broken image shows retry; enlarge opens InteractiveViewer',
      (tester) async {
    await _pump(tester, _Backend(_product()), size: const Size(1280, 900));
    expect(find.byKey(const Key('review-image-broken')), findsWidgets);
    await tester.tap(find.byKey(const Key('review-image-retry')).first);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('review-image-broken')), findsWidgets);
    await tester.tap(find.byKey(const Key('review-main-image')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('review-image-viewer')), findsOneWidget);
    expect(find.byType(InteractiveViewer), findsOneWidget);
    expect(find.text('Photo 1 of 3, original file'), findsOneWidget);
    await tester.tap(find.byKey(const Key('review-viewer-close')));
    await tester.pumpAndSettle();
    expect(find.byType(InteractiveViewer), findsNothing);
  });

  testWidgets('missing photos and missing business are explicit',
      (tester) async {
    await _pump(tester,
        _Backend(_product(noImages: true, withBusiness: false)),
        size: const Size(1280, 1400));
    expect(find.byKey(const Key('review-gallery-empty')), findsOneWidget);
    expect(find.byKey(const Key('review-business-missing')), findsOneWidget);
  });

  testWidgets('legacy product renders its single image', (tester) async {
    await _pump(tester, _Backend(_product(legacyOnly: true)));
    expect(find.byKey(const Key('review-main-image')), findsOneWidget);
    expect(find.byKey(const Key('review-gallery-strip')), findsNothing);
  });

  testWidgets('approve sends decision with status and revision; reason optional',
      (tester) async {
    final backend = _Backend(_product());
    await _pump(tester, backend, size: const Size(1280, 900));
    await tester.tap(find.byKey(const Key('review-approve')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('review-confirm')));
    await tester.pumpAndSettle();
    expect(backend.patches.single, {
      'decision': 'APPROVE_PRODUCT',
      'expectedStatus': 'PENDING',
      'expectedRevision': 3,
    });
    expect(backend.gets, 2, reason: 'detail reloads after confirmation');
    expect(find.text('Decision recorded'), findsOneWidget);
  });

  for (final c in const [
    ('review-reject', 'REJECT_PRODUCT'),
    ('review-request-image', 'REQUEST_BETTER_IMAGE'),
    ('review-request-info', 'REQUEST_PRODUCT_INFORMATION'),
  ]) {
    testWidgets('${c.$2} requires a 10-500 char reason', (tester) async {
      final backend = _Backend(_product());
      await _pump(tester, backend, size: const Size(1280, 900));
      await _act(tester, c.$1, '  too short ');
      // "too short" trims to 9 chars and is rejected client-side.
      expect(find.text('Enter at least 10 characters.'), findsOneWidget);
      expect(backend.patches, isEmpty);
      await tester.enterText(find.byKey(const Key('review-reason')),
          '  Main photo is blurred; show the label.  ');
      await tester.tap(find.byKey(const Key('review-confirm')));
      await tester.pumpAndSettle();
      expect(backend.patches.single['decision'], c.$2);
      expect(backend.patches.single['reason'],
          'Main photo is blurred; show the label.');
      expect(backend.patches.single['expectedRevision'], 3);
    });
  }

  testWidgets('suspend remains available and requireReason applies to all',
      (tester) async {
    final backend = _Backend(_product(status: 'ACTIVE'));
    await _pump(tester, backend,
        size: const Size(1280, 900), requireReason: true);
    expect(
        tester
            .widget<FilledButton>(find.byKey(const Key('review-approve')))
            .onPressed,
        isNull);
    await _act(tester, 'review-suspend', 'short');
    expect(find.text('Enter at least 10 characters.'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('review-reason')),
        'Counterfeit branding reported by buyers.');
    await tester.tap(find.byKey(const Key('review-confirm')));
    await tester.pumpAndSettle();
    expect(backend.patches.single['decision'], 'SUSPEND_PRODUCT');
    expect(backend.patches.single['expectedStatus'], 'ACTIVE');
  });

  testWidgets('409 reloads detail, locks actions until re-inspection, no replay',
      (tester) async {
    final backend = _Backend(_product())..patchStatus = 409;
    await _pump(tester, backend, size: const Size(1280, 900));
    backend.product = _product(revision: 4);
    await tester.tap(find.byKey(const Key('review-approve')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('review-confirm')));
    await tester.pumpAndSettle();
    expect(backend.patches.length, 1);
    expect(backend.gets, 2);
    expect(find.byKey(const Key('review-conflict-banner')), findsOneWidget);
    expect(find.text('Revision 4'), findsOneWidget);
    expect(
        tester
            .widget<FilledButton>(find.byKey(const Key('review-approve')))
            .onPressed,
        isNull);
    await tester.tap(find.byKey(const Key('review-reinspected')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('review-conflict-banner')), findsNothing);
    await tester.tap(find.byKey(const Key('review-approve')));
    await tester.pumpAndSettle();
    expect(find.byType(ReviewDecisionDialog), findsOneWidget);
  });

  testWidgets('server error is surfaced and status is not changed locally',
      (tester) async {
    final backend = _Backend(_product())..patchStatus = 403;
    await _pump(tester, backend, size: const Size(1280, 900));
    await tester.tap(find.byKey(const Key('review-approve')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('review-confirm')));
    await tester.pumpAndSettle();
    expect(find.text('Reviewer lacks grant'), findsOneWidget);
    // Scope to the product status pill; business.status may also be ACTIVE.
    final pill = find.byType(StatusPill);
    expect(pill, findsOneWidget);
    expect(tester.widget<StatusPill>(pill).status, 'PENDING');
  });

  testWidgets('resubmitted product shows previous decision as older revision',
      (tester) async {
    await _pump(
        tester,
        _Backend(_product(review: {
          'decision': 'REQUEST_BETTER_IMAGE',
          'reason': 'Photo too dark to see stitching.',
          'reviewerId': 'staff-9',
          'reviewedAt': '2025-03-02T10:00:00Z',
          'reviewedRevision': 2,
        })),
        size: const Size(1280, 1600));
    expect(find.byKey(const Key('review-resubmitted')), findsOneWidget);
    expect(find.text('Photo too dark to see stitching.'), findsOneWidget);
  });

  testWidgets('load failure offers retry', (tester) async {
    var calls = 0;
    final api = ProductReviewApi(
      baseUrl: 'http://preview/api',
      tokenReader: () async => null,
      client: MockClient((_) async {
        calls++;
        return calls == 1
            ? http.Response(jsonEncode({'message': 'Upstream timeout'}), 503)
            : http.Response(jsonEncode({'product': _product()}), 200);
      }),
    );
    await tester.pumpWidget(MaterialApp(
        home: AdminProductReviewScreen(productId: 'p77', api: api)));
    await tester.pumpAndSettle();
    expect(find.text('Upstream timeout'), findsOneWidget);
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(find.text('Ankara Tote Bag'), findsOneWidget);
    expect(find.byType(ProductImageGallery), findsOneWidget);
  });
}
