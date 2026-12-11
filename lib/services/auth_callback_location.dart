import 'auth_callback_location_stub.dart'
    if (dart.library.html) 'auth_callback_location_web.dart' as impl;

({String href, String hash, String search}) readBrowserAuthLocation() =>
    impl.readBrowserAuthLocation();

void stashPasswordSetupPendingFlag() => impl.stashPasswordSetupPendingFlag();

bool peekPasswordSetupPendingFlag() => impl.peekPasswordSetupPendingFlag();

bool consumePasswordSetupPendingFlag() => impl.consumePasswordSetupPendingFlag();

void stashAuthCallbackHrefIfPresent(String href) =>
    impl.stashAuthCallbackHrefIfPresent(href);

String? takeStashedAuthCallbackHref() => impl.takeStashedAuthCallbackHref();

void clearAuthCallbackHrefOnly() => impl.clearAuthCallbackHrefOnly();

void clearAuthCallbackStash() => impl.clearAuthCallbackStash();
