import 'dart:typed_data';

import 'admin_delivery_document_actions_stub.dart'
    if (dart.library.html) 'admin_delivery_document_actions_web.dart' as impl;

Future<String> downloadDeliveryPdfBytes(Uint8List bytes, String filename) =>
    impl.downloadDeliveryPdfBytes(bytes, filename);

Future<String> shareDeliveryPdfBytes(
  Uint8List bytes,
  String filename, {
  required String title,
  required String text,
}) =>
    impl.shareDeliveryPdfBytes(bytes, filename, title: title, text: text);

Future<String> printDeliveryHtml(String htmlContent) =>
    impl.printDeliveryHtml(htmlContent);
