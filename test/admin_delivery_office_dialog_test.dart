import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:servicepay_app/admin/admin_delivery_center_api.dart';
import 'package:servicepay_app/admin/admin_delivery_office_dialog.dart';
import 'package:servicepay_app/admin/nigeria_states_lgas.dart';

class _FakeOfficeApi extends AdminDeliveryCenterApi {
  _FakeOfficeApi() : super(tokenLoader: () async => 'test-token');
  Map<String, dynamic>? lastPayload;

  @override
  Future<Map<String, dynamic>> createOffice(Map<String, dynamic> payload) async {
    lastPayload = payload;
    return <String, dynamic>{
      '_id': 'off_new_1',
      'officeId': 'SPOFF-KAN-9012',
      'officeCode': 'SPOFF-KAN-9012',
      ...payload,
      'status': 'ACTIVE',
    };
  }
}

void main() {
  test('Nigeria locations dataset covers all 36 states + FCT and LGAs', () {
    expect(nigeriaStatesList.length, 37);
    expect(nigeriaStatesAndLgas['Kano'], isNotEmpty);
    expect(nigeriaStatesAndLgas['Lagos'], isNotEmpty);
  });

  testWidgets('AdminDeliveryOfficeDialog creates an office without GPS and rejects invalid coordinates', (WidgetTester tester) async {
    final _FakeOfficeApi api = _FakeOfficeApi();
    String? successMsg;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AdminDeliveryOfficeDialog(
            api: api,
            onSuccessMessage: (m) => successMsg = m,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(find.widgetWithText(TextField, 'Office Name *'), 'Kano Main Hub');
    await tester.enterText(find.widgetWithText(TextField, 'Office Address *'), '22 Ibrahim Taiwo Road');
    await tester.enterText(find.widgetWithText(TextField, 'Office Contact Phone *'), '08030001234');

    // Select State via searchable picker
    await tester.tap(find.text('Tap to search State...'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'Kano');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Kano').last);
    await tester.pumpAndSettle();

    // Select LGA via searchable picker
    await tester.tap(find.text('Tap to search LGA...'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'Nassarawa');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Nassarawa').last);
    await tester.pumpAndSettle();

    // Test invalid GPS rejection
    await tester.enterText(find.widgetWithText(TextField, 'Latitude (optional)'), '999');
    await tester.enterText(find.widgetWithText(TextField, 'Longitude (optional)'), '8.5');
    await tester.tap(find.text('Create Office'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Latitude must be a valid number between -90 and 90'), findsOneWidget);
    expect(api.lastPayload, isNull);

    // Clear GPS (completely optional) and create office
    await tester.enterText(find.widgetWithText(TextField, 'Latitude (optional)'), '');
    await tester.enterText(find.widgetWithText(TextField, 'Longitude (optional)'), '');
    await tester.tap(find.text('Create Office'));
    await tester.pumpAndSettle();

    expect(api.lastPayload, isNotNull);
    expect(api.lastPayload!['name'], 'Kano Main Hub');
    expect(api.lastPayload!['state'], 'Kano');
    expect(api.lastPayload!['lga'], 'Nassarawa');
    expect(api.lastPayload!.containsKey('latitude'), isFalse);
    expect(successMsg, contains('SPOFF-KAN-9012'));
  });
}
