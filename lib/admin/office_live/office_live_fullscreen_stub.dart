/// Non-web fallback: fullscreen is not requested on native platforms. Kiosk
/// mode then only hides on-screen chrome; device security is never bypassed.
bool officeLiveFullscreenSupported() => false;

bool officeLiveIsFullscreen() => false;

Future<void> officeLiveEnterFullscreen() async {}

Future<void> officeLiveExitFullscreen() async {}

Stream<bool> officeLiveFullscreenChanges() => const Stream<bool>.empty();
