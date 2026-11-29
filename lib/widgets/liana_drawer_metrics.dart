import 'package:flutter/widgets.dart';

/// Larghezza drawer allievo/admin: abbastanza per logo+nome, senza coprire tutto.
abstract final class LianaDrawerMetrics {
  static const double desktopWidth = 304;
  static const double phoneMin = 280;
  static const double phoneMax = 304;
  static const double phoneFraction = 0.82;

  static double widthFor(BuildContext context) {
    final screenW = MediaQuery.sizeOf(context).width;
    if (screenW >= 600) return desktopWidth;
    return (screenW * phoneFraction).clamp(phoneMin, phoneMax);
  }
}
