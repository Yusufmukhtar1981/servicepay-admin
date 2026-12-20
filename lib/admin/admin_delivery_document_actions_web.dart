// ignore_for_file: deprecated_member_use, avoid_web_libraries_in_flutter

import 'dart:async';
import 'dart:html' as html;
import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'dart:typed_data';

String _safeFilename(String raw) {
  final String cleaned = raw.trim().replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
  if (cleaned.isEmpty) return 'servicepay-delivery-receipt.pdf';
  return cleaned.toLowerCase().endsWith('.pdf') ? cleaned : '$cleaned.pdf';
}

bool _isValidPdf(Uint8List bytes) =>
    bytes.length >= 5 &&
    bytes[0] == 0x25 &&
    bytes[1] == 0x50 &&
    bytes[2] == 0x44 &&
    bytes[3] == 0x46;

Future<String> downloadDeliveryPdfBytes(Uint8List bytes, String filename) async {
  if (!_isValidPdf(bytes)) {
    throw StateError('Received invalid PDF data from server.');
  }
  final String safeName = _safeFilename(filename);
  final html.Blob blob = html.Blob(<Object>[bytes], 'application/pdf');
  final String url = html.Url.createObjectUrlFromBlob(blob);
  final html.AnchorElement anchor = html.AnchorElement(href: url)
    ..setAttribute('download', safeName)
    ..style.display = 'none';
  html.document.body?.children.add(anchor);
  anchor.click();
  anchor.remove();
  // Delay revocation so Safari, Chrome, and mobile browsers finish reading the Blob.
  Timer(const Duration(seconds: 12), () {
    try {
      html.Url.revokeObjectUrl(url);
    } catch (_) {}
  });
  return 'PDF downloaded: $safeName';
}

Future<String> shareDeliveryPdfBytes(
  Uint8List bytes,
  String filename, {
  required String title,
  required String text,
}) async {
  if (!_isValidPdf(bytes)) {
    throw StateError('Received invalid PDF data from server.');
  }
  final String safeName = _safeFilename(filename);
  try {
    final JSObject nav = globalContext.getProperty<JSObject>('navigator'.toJS);
    if (nav.has('share')) {
      final html.File pdfFile = html.File(
        <Object>[bytes],
        safeName,
        <String, Object>{'type': 'application/pdf'},
      );
      final JSObject shareData = JSObject();
      shareData.setProperty('title'.toJS, title.toJS);
      shareData.setProperty('text'.toJS, text.toJS);
      shareData.setProperty('files'.toJS, <JSAny>[pdfFile as JSAny].toJS);

      bool canShareFiles = true;
      if (nav.has('canShare')) {
        final JSBoolean res = nav.callMethod<JSBoolean>('canShare'.toJS, shareData);
        canShareFiles = res.toDart;
      }
      if (canShareFiles) {
        final JSPromise<JSAny?> promise =
            nav.callMethod<JSPromise<JSAny?>>('share'.toJS, shareData);
        await promise.toDart;
        return 'PDF shared successfully.';
      }
    }
  } catch (err) {
    final String msg = err.toString();
    if (msg.contains('AbortError')) {
      return 'Share cancelled.';
    }
  }
  // Desktop browsers without Web Share file support: download the real PDF file
  // so the user can attach it directly in WhatsApp Web or Email (never a broken link).
  await downloadDeliveryPdfBytes(bytes, safeName);
  return 'PDF downloaded ($safeName). Attach this file directly in WhatsApp or Email.';
}

Future<String> printDeliveryHtml(String htmlContent) async {
  if (htmlContent.trim().isEmpty) {
    throw StateError('Printable document is empty.');
  }
  final String printableHtml = htmlContent.contains('window.print()')
      ? htmlContent
      : '$htmlContent<script>window.addEventListener("load",function(){setTimeout(function(){window.print();},200);});</script>';

  final html.IFrameElement frame = html.IFrameElement()
    ..style.position = 'fixed'
    ..style.right = '0'
    ..style.bottom = '0'
    ..style.width = '0'
    ..style.height = '0'
    ..style.border = '0'
    ..srcdoc = printableHtml;

  final Completer<void> ready = Completer<void>();
  frame.onLoad.first.then((_) {
    if (!ready.isCompleted) ready.complete();
  });
  html.document.body?.children.add(frame);

  try {
    await ready.future.timeout(const Duration(seconds: 6));
    await Future<void>.delayed(const Duration(milliseconds: 220));
    final JSObject frameJs = frame as JSObject;
    final JSAny? contentWin = frameJs.getProperty<JSAny?>('contentWindow'.toJS);
    if (contentWin != null) {
      final JSObject winObj = contentWin as JSObject;
      if (winObj.has('focus')) winObj.callMethod<JSAny?>('focus'.toJS);
      if (winObj.has('print')) winObj.callMethod<JSAny?>('print'.toJS);
    } else {
      html.window.print();
    }
  } finally {
    Timer(const Duration(seconds: 60), () {
      try {
        frame.remove();
      } catch (_) {}
    });
  }
  return 'Print preview opened.';
}
