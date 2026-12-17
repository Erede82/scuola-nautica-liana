import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../services/auth_password_setup.dart';

/// Configurazione Supabase da `--dart-define` (CI / release) o valori vuoti in dev senza backend.
///
/// Esempio locale:
/// ```bash
/// flutter run --dart-define=SUPABASE_URL=https://xxx.supabase.co \
///   --dart-define=SUPABASE_ANON_KEY=eyJ...
/// ```
abstract final class SupabaseConfig {
  static const String _url = String.fromEnvironment(
    'SUPABASE_URL',
    defaultValue: '',
  );
  static const String _anonKey = String.fromEnvironment(
    'SUPABASE_ANON_KEY',
    defaultValue: '',
  );

  /// `true` se URL e anon key sono valorizzati (progetto collegato a Supabase).
  static bool get isConfigured =>
      _url.trim().isNotEmpty && _anonKey.trim().isNotEmpty;

  /// Sessione già presente dopo [initialize]. Falso se il client non è configurato.
  static bool get hasAuthSession =>
      isConfigured && Supabase.instance.client.auth.currentSession != null;

  /// URL progetto (client anon / Edge Functions). Mai service_role.
  static String get url => _url.trim();

  /// Anon / publishable key (mai privilegiata).
  static String get anonKey => _anonKey.trim();

  /// Redirect OAuth (Google). Web: origine corrente; mobile: `--dart-define` o default scheme app.
  static String get oauthRedirectUrl {
    if (kIsWeb) {
      return Uri.base.origin;
    }
    const custom = String.fromEnvironment(
      'SUPABASE_OAUTH_REDIRECT',
      defaultValue: '',
    );
    if (custom.trim().isNotEmpty) {
      return custom.trim();
    }
    return 'it.scuolanauticaliana.app://login-callback';
  }

  /// Redirect recovery/invito password: origin corrente + `?liana_auth=password_setup`.
  static String get passwordSetupRedirectUrl {
    if (kIsWeb) {
      return buildPasswordSetupRedirectUrl(origin: Uri.base.origin);
    }
    const custom = String.fromEnvironment(
      'SUPABASE_PASSWORD_SETUP_REDIRECT',
      defaultValue: '',
    );
    if (custom.trim().isNotEmpty) {
      return custom.trim();
    }
    // Gate email staging/RC: redirect fisso su app-rc (mai prod/nautica da qui).
    return kRcPasswordSetupRedirectUrl;
  }

  /// Helper testabile / Edge: stesso marker su un origin scelto.
  static String passwordSetupRedirectUrlForOrigin(String origin) {
    return buildPasswordSetupRedirectUrl(origin: origin);
  }

  /// Fallback non-web quando `CHECKOUT_REDIRECT_ORIGIN` non è valorizzato.
  static const String defaultNonWebCheckoutRedirectOrigin =
      'https://app.autoscuolaliana.it';

  /// Origin autorizzato per successUrl/cancelUrl Stripe Checkout (web: [Uri.base.origin]).
  static String get checkoutRedirectOrigin {
    if (kIsWeb) {
      return Uri.base.origin;
    }
    const custom = String.fromEnvironment(
      'CHECKOUT_REDIRECT_ORIGIN',
      defaultValue: '',
    );
    return resolveNonWebCheckoutRedirectOrigin(custom);
  }

  /// Risolve l'origin Stripe Checkout fuori dal web (override → fallback production).
  @visibleForTesting
  static String resolveNonWebCheckoutRedirectOrigin(String customOrigin) {
    final trimmed = customOrigin.trim();
    if (trimmed.isNotEmpty) {
      return trimmed;
    }
    return defaultNonWebCheckoutRedirectOrigin;
  }

  static String extraCheckoutSuccessUrl(String productId) =>
      _extraCheckoutReturnUri(
        status: 'success',
        productId: productId,
      ).toString();

  static String extraCheckoutCancelUrl(String productId) =>
      _extraCheckoutReturnUri(
        status: 'cancel',
        productId: productId,
      ).toString();

  /// Costruisce success/cancel URL non-web da origin + productId.
  @visibleForTesting
  static Uri buildNonWebExtraCheckoutReturnUri({
    required String origin,
    required String status,
    required String productId,
  }) {
    return Uri.parse(origin).replace(
      path: '/',
      queryParameters: <String, String>{
        'extraCheckout': status,
        'productId': productId,
      },
    );
  }

  static Uri _extraCheckoutReturnUri({
    required String status,
    required String productId,
  }) {
    if (kIsWeb) {
      final base = Uri.base;
      return base.replace(
        queryParameters: <String, String>{
          ...base.queryParameters,
          'extraCheckout': status,
          'productId': productId,
        },
      );
    }
    return buildNonWebExtraCheckoutReturnUri(
      origin: checkoutRedirectOrigin,
      status: status,
      productId: productId,
    );
  }

  /// Inizializza il client. No-op se non configurato.
  static Future<void> initialize() async {
    if (!isConfigured) return;
    await Supabase.initialize(url: _url.trim(), anonKey: _anonKey.trim());
  }
}
