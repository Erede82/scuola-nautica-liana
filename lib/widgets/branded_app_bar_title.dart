import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../constants/app_branding.dart';
import '../theme/app_visual_tokens.dart';
import '../utils/ios_pwa_safe_padding.dart';

/// Altezza della riga azioni (toolbar iOS-compatta).
const double kLianaAppBarToolbarHeight = 44;

/// Quanto la riga titolo sale dentro l'inset status.
///
/// **Obbligatorio:** lo stesso valore va sottratto dal preferredSize esposto allo
/// Scaffold (`toolbar − pull`). Non reintrodurre l'inset nel preferredSize
/// (doppio conteggio) e non alzare solo la riga senza shrink (blu morto sotto).
const double kLianaAppBarOpticalPullPx = 26;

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
    final fontSize = textStyle.fontSize ?? 17;

    // Una sola riga: su iPhone con hamburger/frecce/logo lo spazio centrale
    // è stretto; FittedBox riduce il font solo se la larghezza non basta.
    return LayoutBuilder(
      builder: (context, constraints) {
        final maxW = constraints.maxWidth;
        // Sotto ~210px (moduli admin su iPhone) parte da un base leggermente
        // più compatto; FittedBox può ridurre ancora se necessario.
        final tunedSize = maxW > 0 && maxW < 210
            ? math.min(fontSize, 15.5)
            : fontSize;
        return FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.center,
          child: Text(
            title,
            maxLines: 1,
            softWrap: false,
            overflow: TextOverflow.visible,
            textAlign: TextAlign.center,
            style: textStyle.copyWith(
              height: 1.1,
              fontSize: tunedSize,
            ),
          ),
        );
      },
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
/// **Critico — niente inset doppio:** `Scaffold(primary: true)` (default) aggiunge
/// già `padding.top` allo slot AppBar. Quindi [PreferredSize.preferredSize] deve
/// essere solo `toolbar − pull`, non `inset + toolbar`. Se si reintroduce l'inset
/// nel preferredSize torna la fascia blu eccessiva (regressione).
///
/// - Chrome interno: altezza `inset + toolbar − pull`, riga titolo a `inset − pull`.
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
  /// Freccia modulo precedente (dopo hamburger), es. admin.
  Widget? moduleNavPrev,
  /// Freccia modulo successivo (prima del logo Home), es. admin.
  Widget? moduleNavNext,
  Key? key,
}) {
  final rawTop = MediaQuery.paddingOf(context).top;
  final pull = rawTop >= 40 ? kLianaAppBarOpticalPullPx : 0.0;
  // Altezza dipinta (status + toolbar compatta, senza banda morta sotto).
  final chromeHeight = rawTop + kLianaAppBarToolbarHeight - pull;
  // Cosa comunica allo Scaffold: SOLO toolbar−pull (Scaffold somma padding.top).
  final scaffoldToolbarHeight = kLianaAppBarToolbarHeight - pull;

  return PreferredSize(
    preferredSize: Size.fromHeight(scaffoldToolbarHeight),
    child: AppBar(
      key: key,
      primary: false,
      toolbarHeight: chromeHeight,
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
        height: chromeHeight,
        title: title,
        leading: leading,
        actions: actions,
        showHomeLogo: showHomeLogo,
        automaticallyImplyLeading: automaticallyImplyLeading,
        homeLogoOnPressed: homeLogoOnPressed,
        homeLogoKey: homeLogoKey,
        moduleNavPrev: moduleNavPrev,
        moduleNavNext: moduleNavNext,
      ),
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
    this.moduleNavPrev,
    this.moduleNavNext,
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
  final Widget? moduleNavPrev;
  final Widget? moduleNavNext;

  static const double _sideSlot = 48;
  static const double _navSlot = 40;

  @override
  Widget build(BuildContext context) {
    // Stesso pull già scalato da [height]: riga a filo basso dell'inset utile.
    final rowTop = rawTop >= 40
        ? math.max(0.0, rawTop - kLianaAppBarOpticalPullPx)
        : rawTop;
    assert(
      (height - rowTop - kLianaAppBarToolbarHeight).abs() < 0.5,
      'preferredSize e rowTop devono combaciare (niente blu morto sotto toolbar)',
    );

    final implyLeading =
        automaticallyImplyLeading &&
        leading == null &&
        Navigator.canPop(context);
    final leadingWidget =
        leading ??
        (implyLeading ? const BackButton(color: Colors.white) : null);

    final hasModuleNav = moduleNavPrev != null || moduleNavNext != null;
    final leftWidth =
        _sideSlot + (moduleNavPrev != null ? _navSlot : 0.0);
    final rightWidth =
        (moduleNavNext != null ? _navSlot : 0.0) +
        (showHomeLogo ? _sideSlot : 0.0) +
        ((actions?.length ?? 0) * 40.0) +
        4.0;
    final titleInset = hasModuleNav
        ? math.max(leftWidth, rightWidth) + 4
        : 52.0;

    final trailing = <Widget>[
      if (moduleNavNext != null)
        SizedBox(width: _navSlot, child: Center(child: moduleNavNext)),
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
                      padding: EdgeInsets.symmetric(horizontal: titleInset),
                      child: SectionAppBarTitle(title),
                    ),
                    Row(
                      children: [
                        SizedBox(
                          width: leftWidth,
                          child: Row(
                            children: [
                              SizedBox(
                                width: _sideSlot,
                                child: leadingWidget != null
                                    ? Center(child: leadingWidget)
                                    : null,
                              ),
                              if (moduleNavPrev != null)
                                SizedBox(
                                  width: _navSlot,
                                  child: Center(child: moduleNavPrev),
                                ),
                            ],
                          ),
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
    'Inset layout PWA resta 47; il sentinel CSS può essere più basso (solo status).',
  );
  assert(
    kLianaAppBarOpticalPullPx > 0 &&
        kLianaAppBarOpticalPullPx < kLianaAppBarToolbarHeight,
    'Optical pull deve essere >0 e < toolbar (shrink preferredSize, no clip)',
  );
}
