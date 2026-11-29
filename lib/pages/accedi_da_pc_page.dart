import 'package:flutter/material.dart';

import '../widgets/branded_app_bar_title.dart';
import '../widgets/device_login_pc_qr_panel.dart';

/// Apre la pagina QR a schermo intero (niente dialog/bottom sheet piccoli).
void showAccediDaPcBottomSheet(BuildContext context) {
  Navigator.of(context).push<void>(
    MaterialPageRoute<void>(
      builder: (_) => const AccediDaPcPage(),
    ),
  );
}

class _AccediPalette {
  static const Color warmBeige = Color(0xFFC7B299);
  static const Color ivory = Color(0xFFF7F3ED);
  static const Color logoBlue = Color(0xFF005E83);
  static const Color ink = Color(0xFF0A0A0A);
}

/// QR Login universale: nessun pairing/postazione richiesto.
///
/// [schoolKiosk] resta solo per test legacy (default false). Il percorso
/// operativo usa sempre `sessionMode=standard` senza proof.
class AccediDaPcPage extends StatelessWidget {
  const AccediDaPcPage({
    super.key,
    this.schoolKiosk = false,
    this.workstationProof,
    this.schoolLabel,
  });

  /// Legacy/test only — operativo: false.
  final bool schoolKiosk;
  final String? workstationProof;
  final String? schoolLabel;

  void _onAuthenticated(BuildContext context) {
    final nav = Navigator.of(context);
    nav.popUntil((route) => route.isFirst);
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    // Percorso operativo: mai kiosk/proof (pairing abbandonato).
    // Idle/avviso: gestiti dal guard via navigator root (non da questa pagina).
    const useKiosk = false;

    return Scaffold(
      backgroundColor: _AccediPalette.ivory,
      appBar: AppBar(
        backgroundColor: _AccediPalette.logoBlue,
        foregroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        centerTitle: true,
        toolbarHeight: kLianaAppBarToolbarHeight,
        titleSpacing: 8,
        leading: IconButton(
          tooltip: 'Torna all’accesso',
          icon: const Icon(Icons.arrow_back_rounded),
          onPressed: () => Navigator.of(context).maybePop(),
        ),
        title: const SectionAppBarTitle('Accedi con QR Code'),
        actions: const [
          LianaAppBarHomeLogoAction(),
          SizedBox(width: 4),
        ],
        shape: const RoundedRectangleBorder(),
      ),
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final wide = constraints.maxWidth >= 900;
            final short = constraints.maxHeight < 640;
            final pad = EdgeInsets.fromLTRB(
              wide ? 36 : 20,
              short ? 12 : 20,
              wide ? 36 : 20,
              20 + MediaQuery.paddingOf(context).bottom,
            );

            final content = wide
                ? _DesktopTwoColumn(
                    textTheme: textTheme,
                    onAuthenticated: () => _onAuthenticated(context),
                    short: short,
                    schoolKiosk: useKiosk,
                  )
                : _MobileColumn(
                    textTheme: textTheme,
                    onAuthenticated: () => _onAuthenticated(context),
                    short: short,
                    schoolKiosk: useKiosk,
                  );

            if (short) {
              return SingleChildScrollView(padding: pad, child: content);
            }
            return Padding(padding: pad, child: content);
          },
        ),
      ),
    );
  }
}

class _DesktopTwoColumn extends StatelessWidget {
  const _DesktopTwoColumn({
    required this.textTheme,
    required this.onAuthenticated,
    required this.short,
    required this.schoolKiosk,
  });

  final TextTheme textTheme;
  final VoidCallback onAuthenticated;
  final bool short;
  final bool schoolKiosk;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          flex: 11,
          child: _QrCard(
            textTheme: textTheme,
            onAuthenticated: onAuthenticated,
            qrSize: short ? 220 : 280,
            schoolKiosk: schoolKiosk,
          ),
        ),
        const SizedBox(width: 28),
        Expanded(
          flex: 9,
          child: _HowItWorks(textTheme: textTheme),
        ),
      ],
    );
  }
}

class _MobileColumn extends StatelessWidget {
  const _MobileColumn({
    required this.textTheme,
    required this.onAuthenticated,
    required this.short,
    required this.schoolKiosk,
  });

  final TextTheme textTheme;
  final VoidCallback onAuthenticated;
  final bool short;
  final bool schoolKiosk;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _QrCard(
          textTheme: textTheme,
          onAuthenticated: onAuthenticated,
          qrSize: short ? 200 : 240,
          schoolKiosk: schoolKiosk,
        ),
        const SizedBox(height: 20),
        _HowItWorks(textTheme: textTheme),
        const SizedBox(height: 12),
        TextButton(
          onPressed: () => Navigator.of(context).maybePop(),
          child: const Text('Torna all’accesso'),
        ),
      ],
    );
  }
}

class _QrCard extends StatelessWidget {
  const _QrCard({
    required this.textTheme,
    required this.onAuthenticated,
    required this.qrSize,
    required this.schoolKiosk,
  });

  final TextTheme textTheme;
  final VoidCallback onAuthenticated;
  final double qrSize;
  final bool schoolKiosk;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: _AccediPalette.logoBlue.withValues(alpha: 0.18),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Inquadra questo codice con l’iPhone',
            textAlign: TextAlign.center,
            style: textTheme.titleMedium?.copyWith(
              color: _AccediPalette.ink,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'L’app sullo smartphone deve essere già autenticata. '
            'Funziona su qualsiasi computer, senza registrazione.',
            textAlign: TextAlign.center,
            style: textTheme.bodyMedium?.copyWith(
              color: _AccediPalette.ink.withValues(alpha: 0.75),
              height: 1.35,
            ),
          ),
          const SizedBox(height: 16),
          DeviceLoginPcQrPanel(
            schoolKiosk: schoolKiosk,
            qrSize: qrSize,
            onAuthenticated: onAuthenticated,
          ),
          const SizedBox(height: 8),
          TextButton(
            onPressed: () => Navigator.of(context).maybePop(),
            child: const Text('Torna all’accesso'),
          ),
        ],
      ),
    );
  }
}

class _HowItWorks extends StatelessWidget {
  const _HowItWorks({required this.textTheme});

  final TextTheme textTheme;

  static const _steps = [
    'Apri l’app sul telefono.',
    'Seleziona «Collega un computer».',
    'Inquadra il QR.',
    'Conferma l’accesso.',
  ];

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 20),
      decoration: BoxDecoration(
        color: _AccediPalette.warmBeige.withValues(alpha: 0.35),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: _AccediPalette.logoBlue.withValues(alpha: 0.12),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Come funziona',
            style: textTheme.titleMedium?.copyWith(
              color: _AccediPalette.ink,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 12),
          for (var i = 0; i < _steps.length; i++) ...[
            if (i > 0) const SizedBox(height: 8),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${i + 1}.',
                  style: textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                    color: _AccediPalette.logoBlue,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _steps[i],
                    style: textTheme.bodyMedium?.copyWith(
                      color: _AccediPalette.ink.withValues(alpha: 0.85),
                      height: 1.35,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
