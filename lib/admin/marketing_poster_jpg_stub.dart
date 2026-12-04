import 'dart:typed_data';

const bool posterJpgSupported = false;

Future<Uint8List> posterPngToJpg(Uint8List png, int width, int height) =>
    Future.error(UnsupportedError(
        'JPG export is only available in the web Admin. Export PNG instead.'));
