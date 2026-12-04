import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

// ignore: avoid_relative_lib_imports
import '../lib/admin/marketing_api.dart';
// ignore: avoid_relative_lib_imports
import '../lib/admin/marketing_manager_records.dart';

class _DownloadPicker extends FilePicker {
  int calls = 0;
  String? savedName;
  Uint8List? savedBytes;
  bool fail = false;
  bool cancel = false;

  @override
  Future<String?> saveFile({
    String? dialogTitle,
    String? fileName,
    String? initialDirectory,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
    Uint8List? bytes,
    bool lockParentWindow = false,
  }) async {
    calls++;
    savedName = fileName;
    savedBytes = bytes;
    expect(type, FileType.custom);
    expect(allowedExtensions, ['svg']);
    if (fail) throw StateError('Disposable test save failure');
    return cancel ? null : '/disposable-fixture/servicepay-poster.svg';
  }
}

class _PosterApi extends MarketingApi {
  _PosterApi({this.status = 'DRAFT', this.category = 'poster'});
  final String status;
  final String category;

  @override
  Future<Map<String, dynamic>> managerRecords(String kind,
          {String category = '',
          String status = '',
          int page = 1,
          int limit = 20}) async =>
      {
        'items': [
          {
            '_id': 'disposable-poster',
            'title': 'Disposable poster fixture',
            'description': 'Approved facts & a safe <message>.',
            'status': this.status,
            'revision': 1,
            'createdBy': 'fixture-author',
            'data': {
              'category': this.category,
              'headline': 'Barka da zuwa',
              'cta': 'Open ServicePay',
            },
          }
        ],
        'total': 1,
        'page': 1,
        'limit': 20,
      };
}

Future<void> _openPoster(
    WidgetTester tester, _PosterApi api, _DownloadPicker picker) async {
  FilePicker.platform = picker;
  addTearDown(api.close);
  await tester.pumpWidget(MaterialApp(
    home: Scaffold(
      body: MarketingRecordsModule(
        api: api,
        kind: 'content',
        category: api.category,
        title: 'Poster Designer',
        subtitle: 'Disposable isolated fixture only.',
        actorId: 'fixture-author',
        onAuthFailure: () => fail('Unexpected authentication failure'),
      ),
    ),
  ));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Disposable poster fixture'));
  await tester.pumpAndSettle();
}

void main() {
  for (final approved in [false, true]) {
    testWidgets(
        'poster export button hands ${approved ? 'approved' : 'draft'} SVG bytes to the save dialog',
        (tester) async {
      final picker = _DownloadPicker();
      await _openPoster(
          tester, _PosterApi(status: approved ? 'APPROVED' : 'DRAFT'), picker);
      await tester.tap(find.text('Export SVG layout'));
      await tester.pumpAndSettle();
      expect(picker.calls, 1);
      expect(picker.savedName, 'servicepay-poster.svg');
      expect(picker.savedBytes, isNotEmpty);
      final svg = utf8.decode(picker.savedBytes!);
      expect(svg, contains('<svg xmlns="http://www.w3.org/2000/svg"'));
      expect(svg, contains('Barka da zuwa'));
      expect(svg, contains('&amp;'));
      expect(svg, contains('&lt;message&gt;'));
      expect(
          svg,
          contains(approved
              ? 'Approved content · Manual publication only'
              : 'DRAFT · NOT APPROVED FOR PUBLICATION'));
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('poster download failure displays a safe error without retrying',
      (tester) async {
    final picker = _DownloadPicker()..fail = true;
    await _openPoster(tester, _PosterApi(), picker);
    await tester.tap(find.text('Export SVG layout'));
    await tester.pumpAndSettle();
    expect(picker.calls, 1);
    expect(find.text('Poster export could not be saved. Please try again.'),
        findsOneWidget);
    expect(find.textContaining('Disposable test save failure'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('cancelling poster save does not report a false error or retry',
      (tester) async {
    final picker = _DownloadPicker()..cancel = true;
    await _openPoster(tester, _PosterApi(), picker);
    await tester.tap(find.text('Export SVG layout'));
    await tester.pumpAndSettle();
    expect(picker.calls, 1);
    expect(find.byType(SnackBar), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('non-poster records do not expose poster download controls',
      (tester) async {
    final picker = _DownloadPicker();
    await _openPoster(tester, _PosterApi(category: 'video'), picker);
    expect(find.text('Export SVG layout'), findsNothing);
    expect(picker.calls, 0);
    expect(tester.takeException(), isNull);
  });
}
