import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:servicepay_app/admin/marketing_api.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues(
      {'auth_token': 'Bearer isolated-admin-session'}));

  test('native manager uses existing session headers, never URL credentials',
      () async {
    final requests = <http.Request>[];
    final api = MarketingApi(client: MockClient((r) async {
      requests.add(r);
      return http.Response(
          jsonEncode({
            'success': true,
            'data': {'revision': 1}
          }),
          200);
    }));
    await api.managerWorkspace();
    await api.managerRecords('content',
        category: 'poster', status: 'SUBMITTED', page: 2);
    await api.managerCreateRecord(
        'lead',
        {
          'title': 'Fixture',
          'data': {'contact': 'synthetic', 'consent': false}
        },
        idempotencyKey: 'fixture_native_create_01');
    await api.managerAction('content', 'abc',
        {'revision': 3, 'status': 'APPROVED', 'reason': 'Reviewed fixture.'});
    await api.managerUpdateSettings(
        {'revision': 1, 'approvedFacts': 'Approved fixture', 'dailyLimit': 0});
    for (final r in requests) {
      expect(r.url.path, contains('/admin/marketing/manager/'));
      expect(r.headers['Authorization'], 'Bearer isolated-admin-session');
      expect(r.url.toString(), isNot(contains('isolated-admin-session')));
    }
    expect(requests[1].url.queryParameters['page'], '2');
    expect(requests[1].url.queryParameters['status'], 'SUBMITTED');
    expect(requests[2].headers['Idempotency-Key'], 'fixture_native_create_01');
    expect((jsonDecode(requests[3].body) as Map)['revision'], 3);
    expect(requests[4].method, 'PATCH');
    api.close();
  });

  test('native AI uses one dispatch and preserves key on server failure',
      () async {
    var calls = 0;
    final api = MarketingApi(client: MockClient((r) async {
      calls++;
      expect(r.headers['Idempotency-Key'], 'fixture_native_generate_01');
      return http.Response(
          jsonEncode({'success': false, 'message': 'Controlled failure'}), 502);
    }));
    await expectLater(
        api.managerGenerate({'prompt': 'Fixture prompt'},
            idempotencyKey: 'fixture_native_generate_01'),
        throwsA(isA<MarketingApiException>()
            .having((e) => e.statusCode, 'status', 502)));
    expect(calls, 1);
    api.close();
  });

  test(
      'owner override uses the existing authenticated session and separate endpoint once',
      () async {
    var calls = 0;
    final api = MarketingApi(client: MockClient((r) async {
      calls++;
      expect(r.method, 'POST');
      expect(r.url.path,
          endsWith('/manager/records/content/fixture-id/owner-override'));
      expect(r.headers['Authorization'], 'Bearer isolated-admin-session');
      expect(jsonDecode(r.body), {
        'revision': 2,
        'reason': 'Sole available administrator.',
        'confirmed': true,
        'noIndependentReviewer': true,
      });
      return http.Response(
          jsonEncode({
            'success': true,
            'data': {'status': 'APPROVED'}
          }),
          200);
    }));
    final result = await api.managerOwnerOverride('fixture-id', {
      'revision': 2,
      'reason': 'Sole available administrator.',
      'confirmed': true,
      'noIndependentReviewer': true,
    });
    expect(result['status'], 'APPROVED');
    expect(calls, 1);
    api.close();
  });

  test('session expiry is typed and missing sessions do not dispatch',
      () async {
    var calls = 0;
    final api = MarketingApi(client: MockClient((r) async {
      calls++;
      return http.Response(
          jsonEncode({'success': false, 'message': 'Session expired.'}), 401);
    }));
    await expectLater(
        api.managerWorkspace(),
        throwsA(isA<MarketingApiException>()
            .having((e) => e.isAuthFailure, 'auth failure', true)));
    expect(calls, 1);
    SharedPreferences.setMockInitialValues({});
    await expectLater(api.managerWorkspace(), throwsException);
    expect(calls, 1);
    api.close();
  });
}
