import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:servicepay_app/admin/properties_management_api.dart';
import 'package:servicepay_app/admin/properties_management_screen.dart';

http.Response _json(int status, Map<String, Object?> body) =>
    http.Response(jsonEncode(body), status);

void main() {
  testWidgets(
      'PropertiesManagementScreen loads overview, approves listings, verifies agents, and saves pricing',
      (WidgetTester tester) async {
    final List<String> calls = <String>[];

    final MockClient client = MockClient((http.Request req) async {
      calls.add('${req.method} ${req.url.path}');
      if (req.url.path.endsWith('/overview')) {
        return _json(200, <String, Object?>{
          'success': true,
          'data': <String, Object?>{
            'overview': <String, Object?>{
              'totalProperties': 4,
              'availableProperties': 2,
              'pendingApproval': 1,
              'rejectedProperties': 0,
              'rentedProperties': 1,
              'soldProperties': 0,
            },
            'analytics': <String, Object?>{
              'totalPropertyViews': 185,
              'totalCustomerInquiries': 12,
              'listingRevenue': 25000,
              'monthlyRevenue': 15000,
              'mostViewedProperties': const <Map<String, Object?>>[],
              'mostActiveAgents': const <Map<String, Object?>>[],
            },
            'pricing': <String, Object?>{
              'paidListingsEnabled': false,
              'basicListingFee': 0,
              'featuredListingFee': 5000,
            },
          },
        });
      }
      if (req.url.path.endsWith('/listings') && req.method == 'GET') {
        return _json(200, <String, Object?>{
          'success': true,
          'data': <String, Object?>{
            'items': <Map<String, Object?>>[
              <String, Object?>{
                'id': 'p1',
                'propertyCode': 'SPP-260001',
                'title': '4 Bed Duplex Maitama',
                'description': 'Luxury 4 bedroom duplex with 24/7 power and swimming pool.',
                'category': 'BUY_HOUSE',
                'transactionType': 'SALE',
                'city': 'Abuja',
                'state': 'FCT',
                'address': '14 Nile Street, Maitama',
                'price': 28000000,
                'paymentTerms': 'NEGOTIABLE',
                'bedrooms': 4,
                'bathrooms': 5,
                'furnishingStatus': 'FURNISHED',
                'features': <String>['24/7 Power', 'Borehole'],
                'images': <Map<String, Object?>>[
                  <String, Object?>{'url': 'https://res.cloudinary.com/demo/image/upload/v1/main.jpg'},
                  <String, Object?>{'url': 'https://res.cloudinary.com/demo/image/upload/v1/living.jpg'},
                ],
                'agent': <String, Object?>{
                  'fullName': 'Agent Musa',
                  'accountType': 'AGENT',
                  'agentCode': 'SPA-260001',
                  'phone': '08031234567',
                },
                'status': 'PENDING_APPROVAL',
                'viewsCount': 12,
                'reportsCount': 0,
              },
            ],
          },
        });
      }
      if (req.url.path.endsWith('/listings/p1/APPROVE')) {
        return _json(200, <String, Object?>{'success': true, 'data': <String, Object?>{'id': 'p1'}});
      }
      if (req.url.path.endsWith('/agents')) {
        return _json(200, <String, Object?>{'success': true, 'data': <String, Object?>{'items': const <Object>[]}});
      }
      if (req.url.path.endsWith('/reports')) {
        return _json(200, <String, Object?>{'success': true, 'data': <String, Object?>{'items': const <Object>[]}});
      }
      if (req.url.path.endsWith('/plans-payments')) {
        return _json(200, <String, Object?>{
          'success': true,
          'data': <String, Object?>{
            'summary': <String, Object?>{
              'totalRevenue': 6500,
              'basicListingRevenue': 500,
              'basicListingCount': 1,
              'featuredListingRevenue': 1000,
              'featuredListingCount': 1,
              'premiumSubscriptionRevenue': 5000,
              'premiumSubscriptionCount': 1,
              'activeSubscriptionsCount': 1,
              'expiringSoonSubscriptionsCount': 0,
              'expiredSubscriptionsCount': 0,
            },
            'payments': <Map<String, Object?>>[
              <String, Object?>{
                'id': 'pay1',
                'reference': 'SPPROP-001',
                'paymentType': 'AGENT_SUBSCRIPTION',
                'accountType': 'AGENT',
                'amount': 5000,
                'status': 'SUCCESSFUL',
                'createdAt': '2026-12-12T00:00:00Z',
                'expiresAt': '2027-01-11T00:00:00Z',
                'agent': <String, Object?>{'fullName': 'Agent Musa'},
              },
            ],
            'subscriptions': <Map<String, Object?>>[
              <String, Object?>{
                'agentId': 'a1',
                'agentCode': 'SPA-260001',
                'fullName': 'Agent Musa',
                'accountType': 'AGENT',
                'status': 'ACTIVE',
                'startedAt': '2026-12-12T00:00:00Z',
                'expiresAt': '2027-01-11T00:00:00Z',
                'remainingDays': 30,
              },
            ],
            'pricingAuditLogs': const <Object>[],
          },
        });
      }
      if (req.url.path.endsWith('/pricing') && req.method == 'PUT') {
        return _json(200, <String, Object?>{'success': true, 'data': <String, Object?>{'paidListingsEnabled': false}});
      }
      return _json(404, <String, Object?>{'success': false});
    });

    final PropertiesManagementApi api = PropertiesManagementApi(
      client: client,
      tokenLoader: () async => 'test-admin-jwt',
    );

    await tester.binding.setSurfaceSize(const Size(1280, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    addTearDown(client.close);

    await tester.pumpWidget(MaterialApp(home: PropertiesManagementScreen(api: api)));
    await tester.pumpAndSettle();

    expect(find.text('Properties Management'), findsOneWidget);
    expect(find.text('₦25,000'), findsOneWidget);

    await tester.tap(find.text('Listings (1)'));
    await tester.pumpAndSettle();
    expect(find.text('4 Bed Duplex Maitama (SPP-260001)'), findsOneWidget);
    expect(find.textContaining('₦28,000,000'), findsOneWidget);
    expect(find.byKey(const Key('admin_listing_p1_thumb_0')), findsOneWidget);
    expect(find.byKey(const Key('admin_listing_p1_thumb_1')), findsOneWidget);

    // Open Property Review modal and inspect photos, formatted price, and full-screen gallery
    await tester.tap(find.byKey(const Key('admin_prop_review_p1')));
    await tester.pumpAndSettle();
    expect(find.text('Property Review — SPP-260001'), findsOneWidget);
    expect(find.text('₦28,000,000'), findsOneWidget);
    expect(find.text('Main Photo (1 / 2)'), findsOneWidget);
    expect(find.byKey(const Key('admin_review_thumb_1')), findsOneWidget);
    await tester.tap(find.byKey(const Key('admin_review_thumb_1')));
    await tester.pumpAndSettle();
    expect(find.text('Photo 2 / 2'), findsOneWidget);

    // Open full-screen image viewer and close it
    await tester.tap(find.byKey(const Key('admin_review_fullscreen_btn')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('admin_fullscreen_gallery_close')), findsOneWidget);
    await tester.tap(find.byKey(const Key('admin_fullscreen_gallery_close')));
    await tester.pumpAndSettle();

    // Approve directly from Review modal
    await tester.tap(find.byKey(const Key('admin_review_approve_p1')));
    await tester.pumpAndSettle();
    expect(calls.any((c) => c.contains('POST') && c.contains('/listings/p1/APPROVE')), isTrue);

    await tester.tap(find.text('Plans & Payments'));
    await tester.pumpAndSettle();
    expect(find.text('₦6,500'), findsOneWidget);
    expect(find.textContaining('SPPROP-001'), findsOneWidget);
    final Finder saveBtn = find.byKey(const Key('admin_prop_save_pricing_btn'));
    await tester.ensureVisible(saveBtn);
    await tester.pumpAndSettle();
    await tester.tap(saveBtn);
    await tester.pumpAndSettle();
    expect(calls.any((c) => c.contains('PUT') && c.contains('/pricing')), isTrue);
    expect(tester.takeException(), isNull);
  });
}
