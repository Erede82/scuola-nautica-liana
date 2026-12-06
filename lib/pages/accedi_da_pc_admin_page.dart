import 'package:flutter/material.dart';

import '../config/device_login_admin_qr_config.dart';
import '../widgets/branded_app_bar_title.dart';
import '../widgets/device_login/device_login_admin_pc_qr_panel.dart';

/// PC: QR gestionale amministratore — stesso layout della schermata QR allievi.
class AccediDaPcAdminPage extends StatelessWidget {
  const AccediDaPcAdminPage({super.key});

  static const Color _warmBeige = Color(0xFFC7B299);
  static const Color _ivory = Color(0xFFF7F3ED);
  static const Color _logoBlue = Color(0xFF005E83);
  static const Color _ink = Color(0xFF0A0A0A);

  @override
  Widget build(BuildContext context) {
    if (!DeviceLoginAdminQrConfig.enabled) {
      return Scaffold(
        backgroundColor: _ivory,
        appBar: lianaAppBar(context: context, title: 'QR gestionale'),
        body: const Center(
          child: Padding(
            padding: EdgeInsets.all(24),
            child: Text(
              'QR gestionale non attivo in questa build.',
              textAlign: TextAlign.center,
            ),
          ),
        ),
      );
    }

    final textTheme = Theme.of(context).textTheme;

    return Scaffold(
      backgroundColor: _ivory,
      appBar: lianaAppBar(
        context: context,
        title: 'QR gestionale sul computer',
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
                    short: short,
                    onAuthenticated: () => navigateAdminPcAfterLogin(context),
                  )
                : _MobileColumn(
                    textTheme: textTheme,
                    short: short,
                    onAuthenticated: () => navigateAdminPcAfterLogin(context),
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
    required this.short,
    required this.onAuthenticated,
  });

  final TextTheme textTheme;
  final bool short;
  final VoidCallback onAuthenticated;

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
    required this.short,
    required this.onAuthenticated,
  });

  final TextTheme textTheme;
  final bool short;
  final VoidCallback onAuthenticated;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _QrCard(
          textTheme: textTheme,
          onAuthenticated: onAuthenticated,
          qrSize: short ? 200 : 240,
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
  });

  final TextTheme textTheme;
  final VoidCallback onAuthenticated;
  final double qrSize;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: AccediDaPcAdminPage._logoBlue.withValues(alpha: 0.18),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Inquadra questo codice con il cellulare',
            textAlign: TextAlign.center,
            style: textTheme.titleMedium?.copyWith(
              color: AccediDaPcAdminPage._ink,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'L’app sul cellulare deve essere già autenticata come amministratore. '
            'Mostra questo codice sul computer e conferma l’accesso dal cellulare.',
            textAlign: TextAlign.center,
            style: textTheme.bodyMedium?.copyWith(
              color: AccediDaPcAdminPage._ink.withValues(alpha: 0.75),
              height: 1.35,
            ),
          ),
          const SizedBox(height: 10),
          Text(
            'Questo codice apre solo il gestionale. '
            'Non usare il QR allievi e non aprire questa schermata sul cellulare per scansionare.',
            key: const Key('accedi_da_pc_admin_qr_clarification'),
            textAlign: TextAlign.center,
            style: textTheme.bodySmall?.copyWith(
              color: AccediDaPcAdminPage._logoBlue.withValues(alpha: 0.92),
              fontWeight: FontWeight.w600,
              height: 1.35,
            ),
          ),
          const SizedBox(height: 16),
          DeviceLoginAdminPcQrPanel(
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
    'Apri l’app sul cellulare come amministratore.',
    'Completa la verifica di sicurezza in Account, se richiesta.',
    'Seleziona «Collega un computer» e inquadra il QR.',
    'Conferma l’accesso con il codice dell’autenticatore.',
  ];

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 20),
      decoration: BoxDecoration(
        color: AccediDaPcAdminPage._warmBeige.withValues(alpha: 0.35),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: AccediDaPcAdminPage._logoBlue.withValues(alpha: 0.12),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Come funziona',
            style: textTheme.titleMedium?.copyWith(
              color: AccediDaPcAdminPage._ink,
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
                    color: AccediDaPcAdminPage._logoBlue,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _steps[i],
                    style: textTheme.bodyMedium?.copyWith(
                      color: AccediDaPcAdminPage._ink.withValues(alpha: 0.85),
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
