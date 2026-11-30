import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../constants/app_branding.dart';
import '../theme/app_visual_tokens.dart';
import '../utils/ios_pwa_safe_padding.dart';

/// Altezza della riga azioni sotto l'inset status.
const double kLianaAppBarToolbarHeight = 48;

/// Riduce il vuoto blu tra icone status e titolo (solo posizione riga chrome).
const double kLianaAppBarOpticalPullPx = 10;

/// Torna alla root dello stack (Home studente / Home admin / Welcome).
void lianaNavigateToAppHome(BuildContext context) {
  final nav = Navigator.of(context);
  if (nav.canPop()) {
    nav.popUntil((route) => route.isFirst);
  }
}

/// Dicitura UI compatta per titoli AppBar (non altera catalogo/DB).
String lianaCompactUiCategoryLabel(String name) {
  var s = name.trim();
  s = s.replaceAll(
    RegExp(r'Entro\s+le\s+12\s+miglia(?:\s+motore)?', caseSensitive: false),
    'Entro le 12 M.',
  );
  s = s.replaceAll(
    RegExp(r'Oltre\s+le\s+12\s+miglia(?:\s+motore)?', caseSensitive: false),
    'Oltre le 12 M.',
  );
  return s;
}

String lianaQuizExamAppBarTitle(String categoryName) =>
    'Quiz esame — ${lianaCompactUiCategoryLabel(categoryName)}';

/// Titolo AppBar: solo testo bianco, leggibile.
class SectionAppBarTitle extends StatelessWidget {
  const SectionAppBarTitle(
    this.title, {
    super.key,
    this.logoHeight = 24,
    @Deprecated(
      'Logo in centro rimosso: usare LianaAppBarHomeLogoAction a destra',
    )
    this.showLogo = false,
  });

  final String title;
  final double logoHeight;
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
          fontSize: 17,
          fontWeight: FontWeight.w600,
        );

    return Text(
      title,
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
      softWrap: true,
      textAlign: TextAlign.center,
      style: textStyle.copyWith(
        height: 1.15,
        fontSize: textStyle.fontSize ?? 17,
      ),
    );
  }
}

/// Pannello admin: stesso titolo testuale.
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
    this.logoHeight = 26,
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
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
      constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
      onPressed: onPressed ?? () => lianaNavigateToAppHome(context),
      icon: Image.asset(
        AppBranding.logoMarkWhite,
        height: logoHeight,
        fit: BoxFit.contain,
        filterQuality: FilterQuality.high,
        errorBuilder: (_, _, _) =>
            const Icon(Icons.home_outlined, color: Colors.white, size: 22),
      ),
    );
  }
}

/// AppBar istituzionale con altezza corretta rispetto a [MediaQuery.padding].
///
/// - Fascia blu: solo `padding.top` (SafeArea PWA) + toolbar 48.
/// - Optical pull: la riga titolo sale di 10px dentro l'inset ampio, senza
///   ridurre il preferredSize (niente gap beige sotto l'header).
/// - Titolo centrato sulla larghezza schermo (Stack), non sullo spazio residuo.
PreferredSizeWidget lianaAppBar({
  required BuildContext context,
  required String title,
  Widget? leading,
  List<Widget>? actions,
  bool showHomeLogo = true,
  bool automaticallyImplyLeading = true,
  VoidCallback? homeLogoOnPressed,
  Key? homeLogoKey,
  Key? key,
}) {
  final rawTop = MediaQuery.paddingOf(context).top;
  final height = rawTop + kLianaAppBarToolbarHeight;
  // AppBar reale (primary:false): preferredSize = toolbarHeight, utile ai test
  // e allo Scaffold; il layout interno gestisce inset + optical pull.
  return AppBar(
    key: key,
    primary: false,
    toolbarHeight: height,
    backgroundColor: AppVisual.logoBlue,
    foregroundColor: Colors.white,
    surfaceTintColor: Colors.transparent,
    elevation: 0,
    scrolledUnderElevation: 0,
    automaticallyImplyLeading: false,
    titleSpacing: 0,
    centerTitle: true,
    title: const SizedBox.shrink(),
    flexibleSpace: _LianaAppBarChrome(
      rawTop: rawTop,
      height: height,
      title: title,
      leading: leading,
      actions: actions,
      showHomeLogo: showHomeLogo,
      automaticallyImplyLeading: automaticallyImplyLeading,
      homeLogoOnPressed: homeLogoOnPressed,
      homeLogoKey: homeLogoKey,
    ),
  );
}

class _LianaAppBarChrome extends StatelessWidget {
  const _LianaAppBarChrome({
    required this.rawTop,
    required this.height,
    required this.title,
    required this.showHomeLogo,
    required this.automaticallyImplyLeading,
    this.leading,
    this.actions,
    this.homeLogoOnPressed,
    this.homeLogoKey,
  });

  final double rawTop;
  final double height;
  final String title;
  final Widget? leading;
  final List<Widget>? actions;
  final bool showHomeLogo;
  final bool automaticallyImplyLeading;
  final VoidCallback? homeLogoOnPressed;
  final Key? homeLogoKey;

  @override
  Widget build(BuildContext context) {
    // Tirare su la riga azioni dentro l'inset, senza tagliare l'altezza totale.
    final rowTop = rawTop >= 40
        ? math.max(0.0, rawTop - kLianaAppBarOpticalPullPx)
        : rawTop;

    final implyLeading =
        automaticallyImplyLeading &&
        leading == null &&
        Navigator.canPop(context);
    final leadingWidget =
        leading ??
        (implyLeading ? const BackButton(color: Colors.white) : null);

    final trailing = <Widget>[
      ...?actions,
      if (showHomeLogo)
        LianaAppBarHomeLogoAction(
          key: homeLogoKey,
          onPressed: homeLogoOnPressed,
        ),
      const SizedBox(width: 2),
    ];

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.light,
        statusBarBrightness: Brightness.dark,
      ),
      child: Material(
        color: AppVisual.logoBlue,
        elevation: 0,
        child: SizedBox(
          height: height,
          width: double.infinity,
          child: Stack(
            children: [
              Positioned(
                top: rowTop,
                left: 0,
                right: 0,
                height: kLianaAppBarToolbarHeight,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 52),
                      child: SectionAppBarTitle(title),
                    ),
                    Row(
                      children: [
                        SizedBox(
                          width: 48,
                          child: leadingWidget != null
                              ? Center(child: leadingWidget)
                              : null,
                        ),
                        const Spacer(),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: trailing,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ignore: unused_element
void _assertPaddingConstAligned() {
  assert(
    LianaIosPwaSafePadding.minTopInsetPx == 47,
    'Sentinel CSS e optical pull devono restare allineati a minTopInsetPx',
  );
}
