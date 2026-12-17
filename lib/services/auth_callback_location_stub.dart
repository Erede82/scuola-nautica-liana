({String href, String hash, String search}) readBrowserAuthLocation() {
  return (href: '', hash: '', search: '');
}

void stashPasswordSetupPendingFlag() {}

bool peekPasswordSetupPendingFlag() => false;

bool consumePasswordSetupPendingFlag() => false;

bool peekPasswordSetupActiveFlag() => false;

void stashPasswordSetupActiveFlag() {}

void consumePasswordSetupActiveFlag() {}

void stashAuthCallbackHrefIfPresent(String href) {}

String? takeStashedAuthCallbackHref() => null;

void clearAuthCallbackHrefOnly() {}

void clearAuthCallbackStash() {}

String? readHandledAuthCode() => null;

void rememberHandledAuthCode(String code) {}

void stripAuthCallbackInBrowser() {}
