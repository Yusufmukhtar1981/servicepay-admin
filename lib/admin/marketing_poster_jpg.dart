import 'marketing_poster_jpg_stub.dart'
    if (dart.library.html) 'marketing_poster_jpg_web.dart' as impl;

import 'dart:typed_data';

/// Whether this platform can convert rendered PNG artwork to JPG without a
/// new package dependency. Only the web Admin can.
bool get posterJpgSupported => impl.posterJpgSupported;

/// Converts an exact-size PNG render to JPG of the same dimensions.
Future<Uint8List> posterPngToJpg(Uint8List png, int width, int height) =>
    impl.posterPngToJpg(png, width, height);
