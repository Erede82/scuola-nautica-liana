import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../constants/app_branding.dart';
import '../domain/backoffice/ids.dart';
import '../models/student_session.dart';
import '../repositories/backoffice/backoffice_registry.dart';
import '../services/auth_identity.dart';
import '../services/auth_logout_navigation.dart';
import '../services/demo_student_enrollment.dart';
import '../services/staff_access_service.dart';
import '../utils/admin_access_utils.dart';
import '../widgets/backoffice/backoffice_new_practice_dialog.dart';
import '../widgets/branded_app_bar_title.dart';
import '../widgets/liana_drawer_metrics.dart';
import '../widgets/staff/staff_access_gate.dart';
import 'accedi_da_pc_page.dart';
import 'account_hub_page.dart';
import 'backoffice/accounting_payments_directory_page.dart';
import 'backoffice/guidance_appointments_directory_page.dart';
import 'backoffice/online_payments_admin_page.dart';
import 'backoffice/practice_dossiers_directory_page.dart';
import 'backoffice/school_management_shell_page.dart';
import 'backoffice/school_workstations_admin_page.dart';
import 'backoffice/settings_directory_page.dart';
import 'backoffice/student_360_direct_page.dart';
import 'backoffice/video_courses_admin_page.dart';
import 'feature_placeholder_page.dart';
import 'home_page.dart';
import 'student_area_preview_page.dart';
import 'study_access_admin_page.dart';
import '../theme/app_visual_tokens.dart';

class AdminHomePage extends StatelessWidget {
  const AdminHomePage({super.key});

  static const Color _primaryColor = AppVisual.logoBlue;
  static const Color _primaryDarkColor = AppVisual.logoBlueDeep;
  static const Color _backgroundColor = AppVisual.canvas;
  static const Color _cardColor = AppVisual.ivory;
  static const Color _textPrimaryColor = AppVisual.ink;
  static const Color _textSecondaryColor = AppVisual.inkMuted;

  static const double _pageHorizontalPadding = 16;
  static const double _moduleGridSpacing = 16;

  /// Padding verticali desktop (header + griglia) usati per l'altezza dinamica.
  static const double _desktopHeaderTopPad = 14;
  static const double _desktopHeaderToGridGap = 14;
  static const double _desktopGridBottomPad = 20;

  /// Stima altezza blocco titolo + "Nuova pratica" (riga desktop).
  static const double _desktopHeaderEstimate = 56;

  static const double _minDesktopCardExtent = 156;

  /// Cap di sicurezza alto: sui desktop testati la viewport guida l'altezza.
  static const double _maxDesktopCardExtent = 480;

  /// Larghezza utile della griglia: viewport meno padding laterale (no cap desktop).
  double _contentWidth(double viewportWidth) {
    return viewportWidth - _pageHorizontalPadding * 2;
  }

  /// Colonne moduli sulla larghezza reale della viewport (prima del padding).
  /// `<620` → 1, `620–979` → 2, `≥980` → 4.
  static int dashboardColumnCount(double viewportWidth) {
    if (viewportWidth >= 980) return 4;
    if (viewportWidth >= 620) return 2;
    return 1;
  }

  /// Altezza card: fissa su mobile/tablet; su desktop (4 col) adattiva al body.
  ///
  /// Formula desktop:
  /// `available = bodyHeight - headerPads - headerEstimate - gridBottom - rowGap`
  /// `cardHeight = (available / 2).clamp(156, 480)`
  static double moduleMainAxisExtent({
    required int columns,
    required double bodyHeight,
  }) {
    switch (columns) {
      case 4:
        final overhead =
            _desktopHeaderTopPad +
            _desktopHeaderEstimate +
            _desktopHeaderToGridGap +
            _desktopGridBottomPad +
            _moduleGridSpacing;
        final available = bodyHeight - overhead;
        final raw = available / 2;
        return raw.clamp(_minDesktopCardExtent, _maxDesktopCardExtent);
      case 2:
        return 152;
      default:
        return 136;
    }
  }

  void _openPlaceholder(
    BuildContext context, {
    required String title,
    required String message,
    required IconData icon,
    String tagLabel = 'In arrivo',
  }) {
    Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => FeaturePlaceholderPage(
          title: title,
          message: message,
          icon: icon,
          tagLabel: tagLabel,
        ),
      ),
    );
  }

  void _openManagementModule(
    BuildContext context,
    _ManagementModuleKind module, {
    StudentId? initialOpenStudentId,
  }) {
    Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => _ManagementModulePage(
          initialModule: module,
          initialOpenStudentId: initialOpenStudentId,
        ),
      ),
    );
  }

  Future<void> _onNewPracticeFromDashboard(BuildContext context) async {
    final outcome = await showBackofficeNewPracticeDialog(
      context,
      repository: backofficeRepository,
    );
    if (!context.mounted || outcome == null) return;
    _openManagementModule(
      context,
      _ManagementModuleKind.students,
      initialOpenStudentId: outcome.profile.id,
    );
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return ValueListenableBuilder<StaffAccessSnapshot>(
      valueListenable: staffAccessNotifier,
      builder: (context, snap, _) {
        final isAdmin = AdminAccessUtils.isSchoolAdmin(
          email: AuthIdentity.resolvedAccountEmail(),
          staffRole: snap.staffRole,
        );

        if (snap.isLoading) {
          return Scaffold(
            backgroundColor: _backgroundColor,
            body: const Center(
              child: CircularProgressIndicator(color: AppVisual.logoBlue),
            ),
          );
        }

        if (!isAdmin) {
          return Scaffold(
            backgroundColor: _backgroundColor,
            appBar: AppBar(
              backgroundColor: _primaryColor,
              foregroundColor: Colors.white,
              surfaceTintColor: Colors.transparent,
              title: const Text('Accesso non consentito'),
            ),
            body: Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.lock_outline_rounded,
                      size: 56,
                      color: _primaryColor,
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'Questa area è riservata agli amministratori.',
                      textAlign: TextAlign.center,
                      style: textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: _textPrimaryColor,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      'Il tuo account non dispone dei permessi necessari per accedere al pannello gestionale.',
                      textAlign: TextAlign.center,
                      style: textTheme.bodyMedium?.copyWith(
                        color: _textSecondaryColor,
                      ),
                    ),
                    const SizedBox(height: 18),
                    FilledButton(
                      onPressed: () {
                        Navigator.of(context).pushReplacement(
                          MaterialPageRoute<void>(
                            builder: (_) => const HomePage(),
                          ),
                        );
                      },
                      style: FilledButton.styleFrom(
                        backgroundColor: _primaryColor,
                        foregroundColor: Colors.white,
                      ),
                      child: const Text('Torna alla Home'),
                    ),
                  ],
                ),
              ),
            ),
          );
        }

        // Root admin: non tornare a login/QR con indietro browser/gesto.
        return PopScope(
          canPop: false,
          child: Scaffold(
          backgroundColor: _backgroundColor,
          appBar: lianaAppBar(
            context: context,
            title: 'Pannello amministrativo',
            automaticallyImplyLeading: false,
            leading: Builder(
              builder: (context) => IconButton(
                icon: const Icon(Icons.menu_rounded),
                color: Colors.white,
                tooltip: 'Apri il menu',
                onPressed: () => Scaffold.of(context).openDrawer(),
              ),
            ),
          ),
          drawer: _AdminDrawer(
            onOpenPlaceholder: (title, message, icon) {
              Navigator.pop(context);
              _openPlaceholder(
                context,
                title: title,
                message: message,
                icon: icon,
              );
            },
          ),
          // top:false — AppBar gestisce già la status bar; SafeArea(top)
          // con safe-area iOS creava inset doppio e hit disallineati.
          body: SafeArea(
            top: false,
            child: LayoutBuilder(
              builder: (context, constraints) {
                final viewportWidth = constraints.maxWidth;
                final bodyHeight = constraints.maxHeight;
                final contentWidth = _contentWidth(viewportWidth);

                final moduleColumns = dashboardColumnCount(viewportWidth);
                final isNarrow = moduleColumns == 1;
                final isDesktopGrid = moduleColumns == 4;
                final moduleExtent = moduleMainAxisExtent(
                  columns: moduleColumns,
                  bodyHeight: bodyHeight,
                );
                final headerTopPad = isDesktopGrid
                    ? _desktopHeaderTopPad
                    : 18.0;
                final gridTopGap = isDesktopGrid
                    ? _desktopHeaderToGridGap
                    : 18.0;
                final gridBottomPad = isDesktopGrid
                    ? _desktopGridBottomPad
                    : 28.0;

                final header = isNarrow
                    ? Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            'Moduli gestionali',
                            style: textTheme.titleLarge?.copyWith(
                              color: _textPrimaryColor,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Accesso rapido alle aree operative della scuola.',
                            style: textTheme.bodyMedium?.copyWith(
                              color: _textSecondaryColor,
                              height: 1.25,
                            ),
                          ),
                          const SizedBox(height: 14),
                          Align(
                            alignment: Alignment.centerLeft,
                            child: FilledButton.icon(
                              onPressed: () =>
                                  _onNewPracticeFromDashboard(context),
                              icon: const Icon(
                                Icons.add_circle_outline_rounded,
                                size: 20,
                              ),
                              label: const Text('Nuova pratica'),
                              style: FilledButton.styleFrom(
                                backgroundColor: AppVisual.logoBlue,
                                foregroundColor: Colors.white,
                              ),
                            ),
                          ),
                        ],
                      )
                    : Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Moduli gestionali',
                                  style: textTheme.titleLarge?.copyWith(
                                    color: _textPrimaryColor,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  'Accesso rapido alle aree operative della scuola.',
                                  style: textTheme.bodyMedium?.copyWith(
                                    color: _textSecondaryColor,
                                    height: 1.25,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 10),
                          Padding(
                            padding: const EdgeInsets.only(top: 2),
                            child: FilledButton.icon(
                              onPressed: () =>
                                  _onNewPracticeFromDashboard(context),
                              icon: const Icon(
                                Icons.add_circle_outline_rounded,
                                size: 20,
                              ),
                              label: const Text('Nuova pratica'),
                              style: FilledButton.styleFrom(
                                backgroundColor: AppVisual.logoBlue,
                                foregroundColor: Colors.white,
                              ),
                            ),
                          ),
                        ],
                      );

                return Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: _pageHorizontalPadding,
                  ),
                  child: Align(
                    alignment: Alignment.topCenter,
                    child: ConstrainedBox(
                      constraints: BoxConstraints(maxWidth: contentWidth),
                      child: CustomScrollView(
                        slivers: [
                          SliverPadding(
                            padding: EdgeInsets.fromLTRB(0, headerTopPad, 0, 0),
                            sliver: SliverToBoxAdapter(child: header),
                          ),
                          SliverPadding(
                            padding: EdgeInsets.fromLTRB(
                              0,
                              gridTopGap,
                              0,
                              gridBottomPad,
                            ),
                            sliver: isNarrow
                                ? SliverToBoxAdapter(
                                    child: _NarrowModulesCarousel(
                                      modules: _managementModules,
                                      cardExtent: moduleExtent,
                                      onOpen: (kind) =>
                                          _openManagementModule(context, kind),
                                    ),
                                  )
                                : SliverGrid(
                                    gridDelegate:
                                        SliverGridDelegateWithFixedCrossAxisCount(
                                          crossAxisCount: moduleColumns,
                                          mainAxisSpacing: _moduleGridSpacing,
                                          crossAxisSpacing: _moduleGridSpacing,
                                          mainAxisExtent: moduleExtent,
                                        ),
                                    delegate: SliverChildBuilderDelegate((
                                      context,
                                      index,
                                    ) {
                                      final module =
                                          _managementModules[index];
                                      return KeyedSubtree(
                                        key: ValueKey<String>(
                                          'admin-module-${module.kind.name}',
                                        ),
                                        child: _ManagementModuleCard(
                                          module: module,
                                          tallDesktop:
                                              isDesktopGrid &&
                                              moduleExtent >= 200 &&
                                              viewportWidth >= 1200,
                                          onTap: () =>
                                              _openManagementModule(
                                            context,
                                            module.kind,
                                          ),
                                        ),
                                      );
                                    }, childCount: _managementModules.length),
                                  ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ),
        );
      },
    );
  }
}

enum _ManagementModuleKind {
  students,
  practices,
  agenda,
  accounting,
  onlinePayments,
  studyAccess,
  videoCourses,
  settings,
}

class _ManagementModule {
  const _ManagementModule({
    required this.kind,
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.message,
    this.available = false,
  });

  final _ManagementModuleKind kind;
  final String title;
  final String subtitle;
  final IconData icon;
  final String message;
  final bool available;
}

const List<_ManagementModule> _managementModules = [
  _ManagementModule(
    kind: _ManagementModuleKind.students,
    title: 'Allievi',
    subtitle: 'Profili, iscrizioni e schede 360°',
    icon: Icons.groups_rounded,
    message: 'Gestione allievi reale.',
    available: true,
  ),
  _ManagementModule(
    kind: _ManagementModuleKind.practices,
    title: 'Pratiche',
    subtitle: 'Dossier, documenti e stato pratica',
    icon: Icons.folder_copy_rounded,
    message:
        'Elenco fascicoli dal database: ricerca, filtri e apertura Scheda 360.',
    available: true,
  ),
  _ManagementModule(
    kind: _ManagementModuleKind.agenda,
    title: 'Guide / Agenda',
    subtitle: 'Guide, uscite e appuntamenti',
    icon: Icons.sailing_rounded,
    message:
        'Elenco appuntamenti guida: filtri e apertura Scheda 360. Il dettaglio e la registrazione restano nella Scheda 360.',
    available: true,
  ),
  _ManagementModule(
    kind: _ManagementModuleKind.accounting,
    title: 'Contabilità',
    subtitle: 'Incassi registrati',
    icon: Icons.payments_rounded,
    message:
        'Elenco globale incassi (sola lettura), filtri e apertura Scheda 360. '
        'La registrazione avviene solo dalla Scheda 360.',
    available: true,
  ),
  _ManagementModule(
    kind: _ManagementModuleKind.onlinePayments,
    title: 'Pagamenti online',
    subtitle: 'Ordini PSP, link manuali, privatisti e regali',
    icon: Icons.shopping_cart_checkout_rounded,
    message:
        'Ordini online e fulfillment videocorsi separati dalla Contabilità iscrizione.',
    available: true,
  ),
  _ManagementModule(
    kind: _ManagementModuleKind.studyAccess,
    title: 'Accessi studio',
    subtitle: 'Sblocchi lezioni, quiz esame e ripasso errori',
    icon: Icons.admin_panel_settings_outlined,
    message:
        'Gestione accessi studio per allievo: schede lezione, quiz esame e ripasso errori.',
    available: true,
  ),
  _ManagementModule(
    kind: _ManagementModuleKind.videoCourses,
    title: 'Videocorsi',
    subtitle: 'Extra, prodotti e contenuti video',
    icon: Icons.video_library_rounded,
    message:
        'Qui collegheremo prodotti Extra, video acquistabili e stato acquisti allievo.',
  ),
  _ManagementModule(
    kind: _ManagementModuleKind.settings,
    title: 'Impostazioni',
    subtitle: 'Prestazioni, istruttori e parametri',
    icon: Icons.tune_rounded,
    message:
        'Catalogo prestazioni preimpostate e parametri gestionali della scuola.',
    available: true,
  ),
];

_ManagementModule _moduleByKind(_ManagementModuleKind kind) {
  return _managementModules.firstWhere((module) => module.kind == kind);
}

/// Carosello moduli su viewport a 1 colonna (iPhone): frecce sx/dx + swipe.
class _NarrowModulesCarousel extends StatefulWidget {
  const _NarrowModulesCarousel({
    required this.modules,
    required this.cardExtent,
    required this.onOpen,
  });

  final List<_ManagementModule> modules;
  final double cardExtent;
  final void Function(_ManagementModuleKind kind) onOpen;

  @override
  State<_NarrowModulesCarousel> createState() => _NarrowModulesCarouselState();
}

class _NarrowModulesCarouselState extends State<_NarrowModulesCarousel> {
  late final PageController _pageController;
  int _index = 0;

  @override
  void initState() {
    super.initState();
    _pageController = PageController();
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  void _goTo(int index) {
    if (index < 0 || index >= widget.modules.length) return;
    _pageController.animateToPage(
      index,
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  Widget build(BuildContext context) {
    final total = widget.modules.length;
    final canPrev = _index > 0;
    final canNext = _index < total - 1;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: widget.cardExtent,
          child: PageView.builder(
            controller: _pageController,
            itemCount: total,
            onPageChanged: (i) => setState(() => _index = i),
            itemBuilder: (context, index) {
              final module = widget.modules[index];
              return KeyedSubtree(
                key: ValueKey<String>('admin-module-${module.kind.name}'),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 2),
                  child: _ManagementModuleCard(
                    module: module,
                    onTap: () => widget.onOpen(module.kind),
                  ),
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            IconButton(
              key: const ValueKey('admin-modules-prev'),
              tooltip: 'Modulo precedente',
              onPressed: canPrev ? () => _goTo(_index - 1) : null,
              icon: const Icon(Icons.chevron_left_rounded),
              color: AppVisual.logoBlue,
            ),
            Expanded(
              child: Text(
                '${_index + 1} / $total',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.labelLarge?.copyWith(
                  color: AppVisual.inkMuted,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            IconButton(
              key: const ValueKey('admin-modules-next'),
              tooltip: 'Modulo successivo',
              onPressed: canNext ? () => _goTo(_index + 1) : null,
              icon: const Icon(Icons.chevron_right_rounded),
              color: AppVisual.logoBlue,
            ),
          ],
        ),
      ],
    );
  }
}

class _ManagementModuleCard extends StatelessWidget {
  const _ManagementModuleCard({
    required this.module,
    required this.onTap,
    this.tallDesktop = false,
  });

  final _ManagementModule module;
  final VoidCallback onTap;
  final bool tallDesktop;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final iconBox = tallDesktop ? 60.0 : 52.0;
    final iconSize = tallDesktop ? 30.0 : 28.0;
    final hPad = tallDesktop ? 18.0 : 14.0;
    final vPad = tallDesktop ? 18.0 : 14.0;
    return Material(
      color: AdminHomePage._cardColor,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          width: double.infinity,
          height: double.infinity,
          padding: EdgeInsets.symmetric(horizontal: hPad, vertical: vPad),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppVisual.border),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Container(
                width: iconBox,
                height: iconBox,
                decoration: BoxDecoration(
                  color: AppVisual.brandAzure.withValues(alpha: 0.10),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  module.icon,
                  size: iconSize,
                  color: AdminHomePage._primaryColor,
                ),
              ),
              SizedBox(width: tallDesktop ? 14 : 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            module.title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: textTheme.titleMedium?.copyWith(
                              color: AdminHomePage._textPrimaryColor,
                              fontWeight: FontWeight.w800,
                              fontSize:
                                  (textTheme.titleMedium?.fontSize ?? 16) +
                                  (tallDesktop ? 2 : 1),
                            ),
                          ),
                        ),
                        if (!module.available) const _ComingSoonBadge(),
                      ],
                    ),
                    SizedBox(height: tallDesktop ? 8 : 6),
                    Text(
                      module.subtitle,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.bodyMedium?.copyWith(
                        color: AdminHomePage._textSecondaryColor,
                        height: 1.25,
                        fontSize:
                            (textTheme.bodyMedium?.fontSize ?? 14) +
                            (tallDesktop ? 1 : 0.5),
                      ),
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

class _ComingSoonBadge extends StatelessWidget {
  const _ComingSoonBadge();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: AppVisual.warmBeige.withValues(alpha: 0.22),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: AppVisual.warmBeige.withValues(alpha: 0.55)),
      ),
      child: Text(
        'In arrivo',
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
          color: AdminHomePage._primaryDarkColor,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
}

class _ManagementModulePage extends StatefulWidget {
  const _ManagementModulePage({
    required this.initialModule,
    this.initialOpenStudentId,
  });

  final _ManagementModuleKind initialModule;
  final StudentId? initialOpenStudentId;

  @override
  State<_ManagementModulePage> createState() => _ManagementModulePageState();
}

class _ManagementModulePageState extends State<_ManagementModulePage> {
  late final _ManagementModuleKind _activeModule = widget.initialModule;
  final GlobalKey<SchoolManagementShellPageState> _studentsShellKey =
      GlobalKey<SchoolManagementShellPageState>();
  StudentId? _shellBootstrapStudentId;

  Future<void> _openStudent360(
    StudentId studentId, {
    int initialTabIndex = 0,
  }) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => Student360DirectPage(
          studentId: studentId,
          initialTabIndex: initialTabIndex,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final module = _moduleByKind(_activeModule);
    return Scaffold(
      backgroundColor: AppVisual.canvas,
      appBar: lianaAppBar(
        context: context,
        title: module.title,
        automaticallyImplyLeading: false,
        leading: Builder(
          builder: (context) => IconButton(
            icon: const Icon(Icons.menu_rounded),
            color: Colors.white,
            tooltip: 'Apri il menu',
            onPressed: () => Scaffold.of(context).openDrawer(),
          ),
        ),
        homeLogoKey: const ValueKey('admin-module-home'),
        homeLogoOnPressed: () => Navigator.of(context).pop(),
      ),
      drawer: _AdminDrawer(
        onOpenPlaceholder: (title, message, icon) {
          Navigator.pop(context);
          Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => FeaturePlaceholderPage(
                title: title,
                message: message,
                icon: icon,
                tagLabel: 'In arrivo',
              ),
            ),
          );
        },
      ),
      // Barra moduli orizzontale rimossa: sezioni da drawer / Home.
      body: _buildModuleContent(module),
    );
  }

  Widget _buildModuleContent(_ManagementModule module) {
    switch (module.kind) {
      case _ManagementModuleKind.students:
        return StaffAccessGate(
          showStaffWelcomeSnack: true,
          gateTitle: 'Backoffice scuola',
          child: SchoolManagementShellPage(
            key: _studentsShellKey,
            embedded: true,
            bootstrapSelectStudentId:
                _shellBootstrapStudentId ?? widget.initialOpenStudentId,
          ),
        );
      case _ManagementModuleKind.studyAccess:
        return StaffAccessGate(
          showStaffWelcomeSnack: true,
          gateTitle: 'Backoffice scuola',
          child: const StudyAccessAdminPage(embedded: true),
        );
      case _ManagementModuleKind.practices:
        return StaffAccessGate(
          showStaffWelcomeSnack: true,
          gateTitle: 'Backoffice scuola',
          child: PracticeDossiersDirectoryPage(
            embedded: true,
            onOpenStudent360: _openStudent360,
          ),
        );
      case _ManagementModuleKind.agenda:
        return StaffAccessGate(
          showStaffWelcomeSnack: true,
          gateTitle: 'Backoffice scuola',
          child: GuidanceAppointmentsDirectoryPage(
            embedded: true,
            onOpenStudent360: _openStudent360,
          ),
        );
      case _ManagementModuleKind.accounting:
        return StaffAccessGate(
          showStaffWelcomeSnack: true,
          gateTitle: 'Backoffice scuola',
          child: AccountingPaymentsDirectoryPage(
            embedded: true,
            onOpenStudent360: _openStudent360,
          ),
        );
      case _ManagementModuleKind.onlinePayments:
        return StaffAccessGate(
          showStaffWelcomeSnack: true,
          gateTitle: 'Backoffice scuola',
          child: const OnlinePaymentsAdminPage(embedded: true),
        );
      case _ManagementModuleKind.videoCourses:
        return StaffAccessGate(
          showStaffWelcomeSnack: true,
          gateTitle: 'Backoffice scuola',
          child: const VideoCoursesAdminPage(embedded: true),
        );
      case _ManagementModuleKind.settings:
        return StaffAccessGate(
          showStaffWelcomeSnack: true,
          gateTitle: 'Backoffice scuola',
          child: const SettingsDirectoryPage(embedded: true),
        );
    }
  }
}

class _AdminDrawer extends StatelessWidget {
  const _AdminDrawer({required this.onOpenPlaceholder});

  final void Function(String title, String message, IconData icon)
  onOpenPlaceholder;

  static const Color _primaryColor = AdminHomePage._primaryColor;
  static const Color _backgroundColor = AdminHomePage._backgroundColor;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return Drawer(
      width: LianaDrawerMetrics.widthFor(context),
      backgroundColor: _backgroundColor,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ColoredBox(
            color: _primaryColor,
            // Compromesso: non SafeArea piena (~47px vuoti) né pull AppBar 26
            // (troppo alto). Pull drawer dedicato → logo più leggibile.
            child: Builder(
              builder: (context) {
                final topInset = MediaQuery.paddingOf(context).top;
                // ~16px di “salita” nell'inset: più basso dell'ultima release.
                const drawerPullPx = 16.0;
                final contentTop = topInset >= 40
                    ? math.max(16.0, topInset - drawerPullPx) + 4
                    : (topInset > 0 ? topInset + 6 : 10.0);
                return Padding(
                  padding: EdgeInsets.fromLTRB(14, contentTop, 14, 10),
                  child: Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Image.asset(
                            AppBranding.logoMarkWhite,
                            height: 32,
                            width: 32,
                            fit: BoxFit.contain,
                            alignment: Alignment.center,
                            filterQuality: FilterQuality.high,
                            errorBuilder: (context, error, stackTrace) =>
                                const SizedBox.shrink(),
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Area amministrativa',
                          textAlign: TextAlign.center,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: textTheme.titleSmall?.copyWith(
                            color: Colors.white,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.15,
                            height: 1.15,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          AppBranding.inAppName,
                          textAlign: TextAlign.center,
                          maxLines: 2,
                          softWrap: true,
                          overflow: TextOverflow.ellipsis,
                          style: textTheme.bodySmall?.copyWith(
                            color: Colors.white.withValues(alpha: 0.92),
                            fontWeight: FontWeight.w600,
                            height: 1.15,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
          Divider(
            height: 1,
            thickness: 1,
            color: AppVisual.border.withValues(alpha: 0.5),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(8, 10, 8, 8),
              children: [
                _DrawerItem(
                  icon: Icons.space_dashboard_rounded,
                  label: 'Home admin',
                  onTap: () {
                    final nav = Navigator.of(context);
                    nav.pop(); // chiude drawer
                    if (nav.canPop()) {
                      nav.popUntil((route) => route.isFirst);
                    }
                  },
                ),
                _DrawerItem(
                  icon: Icons.manage_accounts_rounded,
                  label: 'Account',
                  onTap: () {
                    final nav = Navigator.of(context);
                    nav.pop();
                    nav.push<void>(
                      MaterialPageRoute<void>(
                        builder: (_) => const AccountHubPage(),
                      ),
                    );
                  },
                ),
                _DrawerItem(
                  icon: Icons.lock_open_rounded,
                  label: 'Accessi studio',
                  onTap: () {
                    final nav = Navigator.of(context);
                    nav.pop();
                    nav.push<void>(
                      MaterialPageRoute<void>(
                        builder: (_) => const _ManagementModulePage(
                          initialModule: _ManagementModuleKind.studyAccess,
                        ),
                      ),
                    );
                  },
                ),
                _DrawerItem(
                  icon: Icons.groups_rounded,
                  label: 'Allievi',
                  onTap: () {
                    final nav = Navigator.of(context);
                    nav.pop();
                    nav.push<void>(
                      MaterialPageRoute<void>(
                        builder: (_) => const _ManagementModulePage(
                          initialModule: _ManagementModuleKind.students,
                        ),
                      ),
                    );
                  },
                ),
                _DrawerItem(
                  icon: Icons.visibility_rounded,
                  label: 'Controlla area utente',
                  onTap: () {
                    final nav = Navigator.of(context);
                    nav.pop();
                    nav.push<void>(
                      MaterialPageRoute<void>(
                        builder: (_) => const StudentAreaPreviewPage(),
                      ),
                    );
                  },
                ),
                // QR su display PC scuola (challenge per allievo). Approve Edge
                // solo studente: l’admin non eleva privilegi da questa voce.
                _DrawerItem(
                  icon: Icons.qr_code_2_rounded,
                  label: 'QR Code',
                  onTap: () {
                    final nav = Navigator.of(context);
                    nav.pop();
                    nav.push<void>(
                      MaterialPageRoute<void>(
                        builder: (_) => const AccediDaPcPage(),
                      ),
                    );
                  },
                ),
                if (SchoolWorkstationsAdminPage.featureEnabled)
                  _DrawerItem(
                    icon: Icons.computer_rounded,
                    label: 'Computer della scuola',
                    onTap: () {
                      final nav = Navigator.of(context);
                      nav.pop();
                      nav.push<void>(
                        MaterialPageRoute<void>(
                          builder: (_) => const SchoolWorkstationsAdminPage(),
                        ),
                      );
                    },
                  ),
                _DrawerItem(
                  icon: Icons.settings_suggest_rounded,
                  label: 'Configurazioni',
                  onTap: () {
                    onOpenPlaceholder(
                      'Configurazioni',
                      'Qui inseriremo le impostazioni generali del gestionale.',
                      Icons.settings_suggest_rounded,
                    );
                  },
                ),
              ],
            ),
          ),
          ValueListenableBuilder<StaffAccessSnapshot>(
            valueListenable: staffAccessNotifier,
            builder: (context, staffSnap, _) {
              return ValueListenableBuilder<StudentSession?>(
                valueListenable: studentSession,
                builder: (context, sess, _) {
                  final canLogout = staffSnap.hasAuthSession || sess != null;

                  return SafeArea(
                    top: false,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Divider(
                            height: 1,
                            thickness: 1,
                            color: AppVisual.border.withValues(alpha: 0.5),
                          ),
                          const SizedBox(height: 14),
                          Center(
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 280),
                              child: OutlinedButton.icon(
                                key: const ValueKey('admin-drawer-logout'),
                                onPressed: () async {
                                  if (!canLogout) {
                                    onOpenPlaceholder(
                                      'Esci',
                                      'Non risulti collegato con un account attivo in questa sessione.',
                                      Icons.logout_rounded,
                                    );
                                    return;
                                  }

                                  Navigator.of(context).pop();
                                  await signOutAndReturnToWelcome();
                                },
                                icon: const Icon(Icons.logout_rounded),
                                label: const Text('Esci'),
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: _primaryColor,
                                  side: BorderSide(
                                    color: _primaryColor.withValues(
                                      alpha: 0.45,
                                    ),
                                  ),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 20,
                                    vertical: 12,
                                  ),
                                  minimumSize: const Size(160, 44),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              );
            },
          ),
        ],
      ),
    );
  }
}

class _DrawerItem extends StatelessWidget {
  const _DrawerItem({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  static const Color _textPrimaryColor = AdminHomePage._textPrimaryColor;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Material(
        color: Colors.transparent,
        child: ListTile(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          leading: Icon(icon, color: AppVisual.logoBlue),
          title: Text(
            label,
            style: textTheme.titleSmall?.copyWith(
              color: _textPrimaryColor,
              fontWeight: FontWeight.w600,
            ),
          ),
          onTap: onTap,
          hoverColor: AppVisual.chipFill,
          splashColor: AppVisual.logoBlue.withValues(alpha: 0.09),
        ),
      ),
    );
  }
}
