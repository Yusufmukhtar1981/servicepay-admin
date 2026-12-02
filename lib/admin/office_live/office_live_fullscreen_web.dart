// ignore_for_file: avoid_web_libraries_in_flutter, deprecated_member_use

import 'dart:html' as html;

/// Standard Fullscreen API. Requests only work from a user gesture and the
/// browser keeps its own Esc-to-exit behaviour.
bool officeLiveFullscreenSupported() =>
    html.document.fullscreenEnabled ?? false;

bool officeLiveIsFullscreen() => html.document.fullscreenElement != null;

Future<void> officeLiveEnterFullscreen() async {
  try {
    await html.document.documentElement?.requestFullscreen();
  } catch (_) {
    // Browser refused (policy or no gesture); kiosk continues without it.
  }
}

Future<void> officeLiveExitFullscreen() async {
  try {
    if (html.document.fullscreenElement != null) html.document.exitFullscreen();
  } catch (_) {}
}

Stream<bool> officeLiveFullscreenChanges() => html.document.onFullscreenChange
    .map((_) => html.document.fullscreenElement != null);
