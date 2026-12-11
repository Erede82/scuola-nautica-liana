({String href, String hash, String search}) readBrowserAuthLocation() {
  return (href: '', hash: '', search: '');
}

void stashPasswordSetupPendingFlag() {}

bool peekPasswordSetupPendingFlag() => false;

bool consumePasswordSetupPendingFlag() => false;

void stashAuthCallbackHrefIfPresent(String href) {}

String? takeStashedAuthCallbackHref() => null;

void clearAuthCallbackHrefOnly() {}

void clearAuthCallbackStash() {}
