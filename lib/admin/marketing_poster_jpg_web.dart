// ignore_for_file: avoid_web_libraries_in_flutter, deprecated_member_use
import 'dart:async';
import 'dart:convert';
import 'dart:html' as html;
import 'dart:typed_data';

const bool posterJpgSupported = true;

/// Draws the Flutter-rendered PNG into a same-size browser canvas and encodes
/// it as JPEG. Nothing leaves the browser.
Future<Uint8List> posterPngToJpg(Uint8List png, int width, int height) async {
  final url = html.Url.createObjectUrlFromBlob(html.Blob([png], 'image/png'));
  try {
    final img = html.ImageElement();
    final loaded = img.onLoad.first;
    final failed = img.onError.first;
    img.src = url;
    await Future.any([
      loaded,
      failed.then((_) => throw StateError('Rendered poster could not be read.')),
    ]).timeout(const Duration(seconds: 20));
    final canvas = html.CanvasElement(width: width, height: height);
    final ctx = canvas.context2D;
    ctx.fillStyle = '#003d30';
    ctx.fillRect(0, 0, width, height);
    ctx.drawImageScaled(img, 0, 0, width, height);
    final dataUrl = canvas.toDataUrl('image/jpeg', 0.92);
    final comma = dataUrl.indexOf(',');
    if (!dataUrl.startsWith('data:image/jpeg') || comma < 0) {
      throw StateError('This browser could not encode JPG.');
    }
    return base64Decode(dataUrl.substring(comma + 1));
  } finally {
    html.Url.revokeObjectUrl(url);
  }
}
