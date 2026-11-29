import 'package:flutter/material.dart';

import '../constants/app_branding.dart';

/// Altezza toolbar istituzionale: compatta, senza fascia blu eccessiva.
/// La SafeArea iOS PWA resta gestita da [LianaIosPwaSafePadding], non da qui.
const double kLianaAppBarToolbarHeight = 52;

/// Torna alla root dello stack (Home studente / Home admin / Welcome).
void lianaNavigateToAppHome(BuildContext context) {
  final nav = Navigator.of(context);
  if (nav.canPop()) {
    nav.popUntil((route) => route.isFirst);
  }
}

/// Titolo AppBar: solo testo bianco, leggibile. Logo non in centro.
class SectionAppBarTitle extends StatelessWidget {
  const SectionAppBarTitle(
    this.title, {
    super.key,
    this.logoHeight = 24,
    @Deprecated('Logo in centro rimosso: usare LianaAppBarHomeLogoAction a destra')
    this.showLogo = false,
  });

  final String title;
  final double logoHeight;

  /// Deprecato: il logo non va più nel titolo centrale.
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
          fontSize: 18,
          fontWeight: FontWeight.w600,
        );

    return Text(
      title,
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
      softWrap: true,
      textAlign: TextAlign.center,
      style: textStyle.copyWith(height: 1.15, fontSize: textStyle.fontSize ?? 18),
    );
  }
}

/// Pannello admin: stesso titolo testuale (logo solo a destra).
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

/// Logo Scuola Nautica Liana a destra: tap → Home principale.
class LianaAppBarHomeLogoAction extends StatelessWidget {
  const LianaAppBarHomeLogoAction({
    super.key,
    this.onPressed,
    this.logoHeight = 28,
    this.tooltip = 'Home',
  });

  final VoidCallback? onPressed;
  final double logoHeight;
  final String tooltip;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      key: const ValueKey('liana-appbar-home-logo'),
      tooltip: tooltip,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
      onPressed: onPressed ?? () => lianaNavigateToAppHome(context),
      icon: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Image.asset(
          AppBranding.logoMarkWhite,
          height: logoHeight,
          fit: BoxFit.contain,
          filterQuality: FilterQuality.high,
          errorBuilder: (_, _, _) => const Icon(
            Icons.home_outlined,
            color: Colors.white,
            size: 22,
          ),
        ),
      ),
    );
  }
}
