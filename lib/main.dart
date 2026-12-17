import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import 'app.dart';
import 'config/supabase_config.dart';
import 'services/auth_password_setup.dart';
import 'services/liana_url_strategy.dart';
import 'services/html_splash_lifecycle.dart';
import 'services/pwa_runtime_diagnostics.dart';
import 'services/startup_diagnostics.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // FRONT.1: Montserrat + Ovo sono in assets/google_fonts/. Nessun fetch
  // runtime da fonts.gstatic.com (evita swap metrico al cold start).
  GoogleFonts.config.allowRuntimeFetching = false;
  configureLianaUrlStrategy();
  // Diagnostica osservazionale (sessionStorage, TTL).
  installPwaRuntimeDiagnosticsProbe();
  StartupDiagnostics.ensureStarted();
  HtmlSplashLifecycle.ensureIntroStarted();
  // Route stale `#/forgot-password`: normalizzata in web/index.html prima di Flutter.
  // Vedi [web_startup_route_guard.dart] e [auth_password_setup.dart].
  StartupDiagnostics.log('SUPABASE_INIT start');
  await SupabaseConfig.initialize();
  StartupDiagnostics.log('SUPABASE_INIT complete');
  primePasswordSetupFromBrowserUri(hasSession: SupabaseConfig.hasAuthSession);
  if (kDebugMode) {
    debugPrint(
      '[ScuolaNauticaLiana] SupabaseConfig.isConfigured='
      '${SupabaseConfig.isConfigured}',
    );
  }
  StartupDiagnostics.log('RUN_APP');
  runApp(const ScuolaNauticaLianaApp());
}
