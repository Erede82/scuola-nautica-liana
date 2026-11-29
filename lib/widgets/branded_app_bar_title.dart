import 'package:flutter/material.dart';

import '../constants/app_branding.dart';

/// Titolo AppBar: marchio bianco (simbolo) + testo, senza glow o contenitori
/// semitrasparenti — per fondo blu (home e sezioni allievo).
class SectionAppBarTitle extends StatelessWidget {
  const SectionAppBarTitle(
    this.title, {
    super.key,
    this.logoHeight = 24,
    this.showLogo = true,
  });

  final String title;
  final double logoHeight;

  /// Se false: solo testo (es. Accessi studio embedded, logo già a destra/Home).
  final bool showLogo;

  @override
  Widget build(BuildContext context) {
    final base =
        Theme.of(context).appBarTheme.titleTextStyle ??
        Theme.of(context).textTheme.titleLarge;
    final textStyle =
        base?.copyWith(color: Colors.white, fontWeight: FontWeight.w600) ??
        const TextStyle(
          color: Colors.white,
          fontSize: 19,
          fontWeight: FontWeight.w600,
        );

    // Il PNG del marchio ha il disegno a filo dei bordi: il padding evita
    // che la toolbar o la status bar taglino le punte. Il titolo si adatta
    // in larghezza senza rimpicciolire il logo.
    return Row(
      children: [
        if (showLogo) ...[
          Padding(
            // Margine verticale ampio: status bar iOS translucent non clippa.
            padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 6),
            child: Image.asset(
              AppBranding.logoMarkWhite,
              height: logoHeight,
              fit: BoxFit.contain,
              filterQuality: FilterQuality.high,
              errorBuilder: (_, _, _) => const SizedBox.shrink(),
            ),
          ),
          const SizedBox(width: 10),
        ],
        Flexible(
          child: Text(
            title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            softWrap: true,
            style: textStyle.copyWith(height: 1.15),
          ),
        ),
      ],
    );
  }
}

/// Pannello admin: simbolo + testo bianco, stesso criterio visivo.
class AdminPanelAppBarTitle extends StatelessWidget {
  const AdminPanelAppBarTitle({
    super.key,
    required this.title,
    this.logoHeight = 24,
  });

  final String title;
  final double logoHeight;

  @override
  Widget build(BuildContext context) {
    return SectionAppBarTitle(title, logoHeight: logoHeight);
  }
}
