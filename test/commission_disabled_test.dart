import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:servicepay_app/admin/commission/profit_sharing_settings_screen.dart';

import 'admin_profit_sharing_settings_test.dart' as fixtures;

void main() {
  testWidgets('global pause keeps privileged profit settings read-only',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1100, 2200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final List<String> methods = <String>[];
    final MockClient client = MockClient((http.Request request) async {
      methods.add(request.method);
      final Map<String, dynamic> body = request.url.path.endsWith('/company')
          ? fixtures.companySettings(canManage: true)
          : request.url.path.endsWith('/engine')
              ? fixtures.engine()
              : fixtures.settings(canManage: true);
      return http.Response(jsonEncode(body), 200);
    });
    await tester.pumpWidget(MaterialApp(
      home: ProfitSharingSettingsScreen(
        readOnly: true,
        client: client,
        tokenProvider: () async => 'synthetic-local-widget-fixture',
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.textContaining('Saved rules and history are read-only'),
        findsOneWidget);
    final Iterable<TextField> fields =
        tester.widgetList<TextField>(find.byType(TextField));
    expect(fields, isNotEmpty);
    expect(fields.every((TextField field) => field.enabled == false), isTrue);
    expect(methods, isNotEmpty);
    expect(methods.every((String method) => method == 'GET'), isTrue);
  });
}
