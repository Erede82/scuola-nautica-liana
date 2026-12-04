import 'package:flutter/foundation.dart';

import 'ios_pwa_edge_back_guard_stub.dart'
    if (dart.library.html) 'ios_pwa_edge_back_guard_web.dart' as impl;
import '../utils/ios_pwa_safe_padding_stub.dart'
    if (dart.library.html) '../utils/ios_pwa_safe_padding_web.dart' as padding;

/// Protezione edge-swipe back WebKit (PWA iOS standalone).
///
/// Idempotente. La logica JS vive in `web/index.html` (pre-Flutter);
/// qui si riarma solo se necessario. Non altera Capri/Stripe/Auth deep link.
Future<void> installIosPwaEdgeBackGuard() async {
  if (!kIsWeb) return;
  if (!padding.iosPwaIsIosWeb() || !padding.iosPwaIsStandalone()) return;
  await impl.installIosPwaEdgeBackGuard();
}
