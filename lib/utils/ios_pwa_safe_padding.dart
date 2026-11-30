import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import 'ios_pwa_safe_padding_stub.dart'
    if (dart.library.html) 'ios_pwa_safe_padding_web.dart' as impl;

/// Inset minimo top per PWA iOS Home Screen senza `viewport-fit=cover`.
///
/// Con `black-translucent` e senza cover, Flutter spesso riceve `padding.top=0`
/// e i titoli AppBar finiscono sotto la status bar. Non reintrodurre cover
/// (rompe hit-test Capri): iniettiamo solo l'inset mancante in standalone.
///
/// Il sentinel CSS in `web/index.html` può essere più basso (solo icone
/// status): non deve eguagliare questo valore, altrimenti sulla Welcome
/// compare una banda blu piena sopra la foto.
abstract final class LianaIosPwaSafePadding {
  static const double minTopInsetPx = 47;

  @visibleForTesting
  static bool shouldApply({
    required bool isWeb,
    required bool isIosWeb,
    required bool isStandalone,
    required double paddingTop,
  }) {
    return isWeb && isIosWeb && isStandalone && paddingTop < minTopInsetPx;
  }

  static MediaQueryData apply(MediaQueryData data) {
    if (!shouldApply(
      isWeb: kIsWeb,
      isIosWeb: impl.iosPwaIsIosWeb(),
      isStandalone: impl.iosPwaIsStandalone(),
      paddingTop: data.padding.top,
    )) {
      return data;
    }
    final top = math.max(data.padding.top, minTopInsetPx);
    final viewTop = math.max(data.viewPadding.top, minTopInsetPx);
    return data.copyWith(
      padding: data.padding.copyWith(top: top),
      viewPadding: data.viewPadding.copyWith(top: viewTop),
    );
  }
}
