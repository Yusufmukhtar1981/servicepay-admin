import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:servicepay_app/admin/cash_gift_management_api.dart';
import 'package:servicepay_app/admin/cash_gift_management_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets(
      'Admin CashGiftManagementScreen reads auth_token from SharedPreferences and sends Bearer header on every request',
      (tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      'auth_token': 'head-office-jwt-123',
      'user_role': 'HEAD_OFFICE',
    });

    bool enabledState = true;
    bool toggleCalled = false;
    final List<String> seenAuthHeaders = <String>[];

    final mockClient = MockClient((req) async {
      seenAuthHeaders.add(req.headers['Authorization'] ?? '');
      final path = req.url.path;
      if (path.endsWith('/admin/cash-gifts/overview')) {
        return http.Response(
          jsonEncode(<String, dynamic>{
            'success': true,
            'data': <String, dynamic>{
              'config': <String, dynamic>{'enabled': enabledState},
              'summary': <String, dynamic>{
                'totalGiftVolume': 25000,
                'successfulCount': 4,
                'failedCount': 1,
                'reversedCount': 1,
              },
              'analytics': <String, dynamic>{
                'byOccasion': <Map<String, dynamic>>[
                  <String, dynamic>{
                    'occasion': 'Birthday',
                    'count': 3,
                    'volume': 20000,
                  },
                ],
              },
            },
          }),
          200,
        );
      }
      if (path.endsWith('/admin/cash-gifts/config') && req.method == 'PATCH') {
        toggleCalled = true;
        final body = jsonDecode(req.body) as Map<String, dynamic>;
        enabledState = body['enabled'] == true;
        return http.Response(
          jsonEncode(<String, dynamic>{
            'success': true,
            'data': <String, dynamic>{
              'config': <String, dynamic>{'enabled': enabledState},
            },
          }),
          200,
        );
      }
      if (path.endsWith('/admin/cash-gifts/audit')) {
        return http.Response(
          jsonEncode(<String, dynamic>{
            'success': true,
            'data': <String, dynamic>{
              'logs': <Map<String, dynamic>>[
                <String, dynamic>{
                  'action': 'CONFIG_UPDATED',
                  'summary': 'Cash Gift enabled',
                },
              ],
            },
          }),
          200,
        );
      }
      return http.Response(
        jsonEncode(<String, dynamic>{
          'success': true,
          'data': <String, dynamic>{
            'gifts': <Map<String, dynamic>>[
              <String, dynamic>{
                'reference': 'SPG-ADM-001',
                'senderName': 'Amina Yusuf',
                'senderPhone': '08011112222',
                'recipientName': 'Ibrahim Musa',
                'recipientPhone': '08033334444',
                'amount': 5000,
                'occasion': 'Birthday',
                'status': 'SUCCESS',
              },
            ],
          },
        }),
        200,
      );
    });

    final api = CashGiftAdminApi(
      client: mockClient,
      baseUrl: 'https://api.test/api',
    );
    await tester
        .pumpWidget(MaterialApp(home: CashGiftManagementScreen(api: api)));
    await tester.pumpAndSettle();

    expect(find.text('Cash Gift Management'), findsOneWidget);
    expect(find.text('₦25,000'), findsOneWidget);
    expect(find.textContaining('Birthday: 3'), findsOneWidget);
    expect(find.textContaining('SPG-ADM-001'), findsOneWidget);
    expect(seenAuthHeaders, isNotEmpty);
    expect(
      seenAuthHeaders.every((h) => h == 'Bearer head-office-jwt-123'),
      isTrue,
    );

    await tester.tap(find.byKey(const Key('admin_cash_gift_toggle')));
    await tester.pumpAndSettle();
    expect(toggleCalled, isTrue);
    expect(enabledState, isFalse);
  });

  testWidgets(
      'Admin CashGiftManagementScreen shows Session Expired and Sign In Again on 401 instead of Exception: Unauthorized',
      (tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      'auth_token': 'expired-jwt',
    });

    final mockClient = MockClient((_) async {
      return http.Response(
        jsonEncode(<String, dynamic>{
          'success': false,
          'message': 'Unauthorized',
        }),
        401,
      );
    });

    final api = CashGiftAdminApi(
      client: mockClient,
      baseUrl: 'https://api.test/api',
    );
    await tester
        .pumpWidget(MaterialApp(home: CashGiftManagementScreen(api: api)));
    await tester.pumpAndSettle();

    expect(find.text('Session Expired'), findsOneWidget);
    expect(find.byKey(const Key('cash_gift_sign_in_again_btn')), findsOneWidget);
    expect(find.textContaining('Exception: Unauthorized'), findsNothing);
  });

  testWidgets(
      'Admin CashGiftManagementScreen shows clean permission message on 403',
      (tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      'auth_token': 'branch-jwt',
    });

    final mockClient = MockClient((_) async {
      return http.Response(
        jsonEncode(<String, dynamic>{
          'success': false,
          'code': 'HEAD_OFFICE_ONLY',
          'message':
              'Cash Gift Management is restricted to Head Office administrators.',
        }),
        403,
      );
    });

    final api = CashGiftAdminApi(
      client: mockClient,
      baseUrl: 'https://api.test/api',
    );
    await tester
        .pumpWidget(MaterialApp(home: CashGiftManagementScreen(api: api)));
    await tester.pumpAndSettle();

    expect(
      find.text(
          'Cash Gift Management is restricted to Head Office administrators.'),
      findsOneWidget,
    );
    expect(find.textContaining('Exception:'), findsNothing);
    expect(find.byKey(const Key('cash_gift_sign_in_again_btn')), findsNothing);
  });
}
