import 'package:flutter/foundation.dart';

/// Zona bordo sinistro (px) dove nasce lo swipe-back WebKit.
const double kLianaIosPwaEdgeBackZonePx = 16;

/// Abilita la protezione solo su PWA iOS installata (standalone).
@visibleForTesting
bool shouldInstallIosPwaEdgeBackGuard({
  required bool isWeb,
  required TargetPlatform platform,
  required bool isStandalone,
}) {
  if (!isWeb || !isStandalone) return false;
  return platform == TargetPlatform.iOS;
}

/// True se il touch inizia nella zona bordo che attiva lo swipe-back.
@visibleForTesting
bool iosPwaEdgeBackTouchInZone({
  required double clientX,
  required double edgeZonePx,
}) {
  return clientX >= 0 && clientX <= edgeZonePx;
}

/// True se il move è un pan orizzontale tipico dello swipe-back.
@visibleForTesting
bool iosPwaEdgeBackIsHorizontalPan({
  required double deltaX,
  required double deltaY,
  double minDeltaX = 8,
}) {
  final dx = deltaX.abs();
  final dy = deltaY.abs();
  return dx >= minDeltaX && dx > dy;
}
