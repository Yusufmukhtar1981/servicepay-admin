import 'dart:typed_data';

Future<String> downloadDeliveryPdfBytes(Uint8List bytes, String filename) async {
  if (bytes.isEmpty) {
    throw StateError('Generated PDF is empty.');
  }
  return 'PDF prepared ($filename, ${bytes.length} bytes).';
}

Future<String> shareDeliveryPdfBytes(
  Uint8List bytes,
  String filename, {
  required String title,
  required String text,
}) async {
  if (bytes.isEmpty) {
    throw StateError('Generated PDF is empty.');
  }
  return 'PDF ready to share ($filename).';
}

Future<String> printDeliveryHtml(String htmlContent) async {
  if (htmlContent.trim().isEmpty) {
    throw StateError('Printable document is empty.');
  }
  return 'Print preview prepared.';
}
