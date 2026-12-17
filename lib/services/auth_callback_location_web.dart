// ignore_for_file: avoid_web_libraries_in_flutter, deprecated_member_use

import 'dart:html' as html;

import 'package:flutter/foundation.dart';

import 'auth_callback_url.dart';

/// Location browser reale (query + hash Auth), non filtrata da HashUrlStrategy.
({String href, String hash, String search}) readBrowserAuthLocation() {
  final loc = html.window.location;
  return (href: loc.href, hash: loc.hash, search: loc.search ?? '');
}

void stashPasswordSetupPendingFlag() {
  try {
    html.window.sessionStorage['liana_password_setup_pending'] = '1';
  } catch (_) {}
}

bool peekPasswordSetupPendingFlag() {
  try {
    return html.window.sessionStorage['liana_password_setup_pending'] == '1';
  } catch (_) {
    return false;
  }
}

bool consumePasswordSetupPendingFlag() {
  try {
    final v = html.window.sessionStorage['liana_password_setup_pending'];
    html.window.sessionStorage.remove('liana_password_setup_pending');
    return v == '1';
  } catch (_) {
    return false;
  }
}

const String _activePasswordSetupKey = 'liana_password_setup_active';

bool peekPasswordSetupActiveFlag() {
  try {
    return html.window.sessionStorage[_activePasswordSetupKey] == '1';
  } catch (_) {
    return false;
  }
}

void stashPasswordSetupActiveFlag() {
  try {
    html.window.sessionStorage[_activePasswordSetupKey] = '1';
  } catch (_) {}
}

void consumePasswordSetupActiveFlag() {
  try {
    html.window.sessionStorage.remove(_activePasswordSetupKey);
  } catch (_) {}
}

/// Salva href callback Auth in sessionStorage (mai loggato).
void stashAuthCallbackHrefIfPresent(String href) {
  try {
    final lower = href.toLowerCase();
    final hasPayload =
        lower.contains('access_token=') ||
        lower.contains('type=recovery') ||
        lower.contains('type=invite') ||
        lower.contains('type=signup') ||
        RegExp(r'[?&#]code=').hasMatch(lower);
    if (hasPayload) {
      html.window.sessionStorage['liana_auth_callback_href'] = href;
    }
  } catch (_) {}
}

String? takeStashedAuthCallbackHref() {
  try {
    final href = html.window.sessionStorage['liana_auth_callback_href'];
    html.window.sessionStorage.remove('liana_auth_callback_href');
    if (href == null || href.trim().isEmpty) return null;
    return href;
  } catch (_) {
    return null;
  }
}

void clearAuthCallbackHrefOnly() {
  try {
    html.window.sessionStorage.remove('liana_auth_callback_href');
  } catch (_) {}
}

void clearAuthCallbackStash() {
  try {
    html.window.sessionStorage.remove('liana_auth_callback_href');
    html.window.sessionStorage.remove('liana_password_setup_pending');
  } catch (_) {
    if (kDebugMode) {
      // ignore
    }
  }
}

const String _handledAuthCodeKey = 'liana_handled_auth_code';

String? readHandledAuthCode() {
  try {
    final value = html.window.sessionStorage[_handledAuthCodeKey];
    if (value == null || value.isEmpty) return null;
    return value;
  } catch (_) {
    return null;
  }
}

void rememberHandledAuthCode(String code) {
  try {
    if (code.isEmpty) return;
    html.window.sessionStorage[_handledAuthCodeKey] = code;
  } catch (_) {}
}

void stripAuthCallbackInBrowser() {
  try {
    final href = html.window.location.href;
    final next = stripAuthCallbackFromHref(href);
    if (next == href) return;
    html.window.history.replaceState(null, '', next);
  } catch (_) {}
}
