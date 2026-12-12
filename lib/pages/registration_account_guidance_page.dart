import 'package:flutter/material.dart';

import '../constants/app_branding.dart';
import '../theme/app_visual_tokens.dart';

/// Post-signup: account già presente o esito obfuscato (anti-enum).
///
/// Solo grafica/copy. Nessun invio email dichiarato.
class RegistrationAccountGuidancePage extends StatelessWidget {
  const RegistrationAccountGuidancePage({
    super.key,
    required this.email,
    this.discloseExistingAccount = true,
  });

  final String email;

  /// `true` quando lo stato può essere comunicato in sicurezza (email già in Auth).
  /// `false` per copy anti-enumerazione su path pubblico non verificato.
  final bool discloseExistingAccount;

  static const Color _ivory = Color(0xFFF7F3ED);
  static const Color _blue = Color(0xFF005E83);
  static const double _cardMaxWidth = 480;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final title = discloseExistingAccount
        ? 'Email già registrata'
        : 'Accedi o completa la registrazione';
    final description = discloseExistingAccount
        ? 'L’indirizzo email inserito è già associato a un account della nostra piattaforma.'
        : 'Per continuare con l’indirizzo indicato, accedi al tuo account oppure recupera la password.';
    final continueCopy = discloseExistingAccount
        ? 'Per continuare il tuo percorso, accedi al tuo account oppure recupera la password.'
        : 'Se hai già un account, accedi. Se non ricordi la password, usa il recupero. '
            'Se stai completando una registrazione, controlla la posta già ricevuta.';

    return Scaffold(
      backgroundColor: _ivory,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final horizontal = constraints.maxWidth < 520 ? 20.0 : 28.0;
            return Center(
              child: SingleChildScrollView(
                padding: EdgeInsets.fromLTRB(horizontal, 28, horizontal, 32),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: _cardMaxWidth),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      DecoratedBox(
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(
                            color: AppVisual.border.withValues(alpha: 0.45),
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.045),
                              blurRadius: 18,
                              offset: const Offset(0, 8),
                            ),
                          ],
                        ),
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(28, 32, 28, 28),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Center(
                                child: Image.asset(
                                  AppBranding.logoScuolaNauticaLianaBlue,
                                  height: 72,
                                  fit: BoxFit.contain,
                                  filterQuality: FilterQuality.high,
                                  semanticLabel: AppBranding.schoolName,
                                  errorBuilder: (_, error, stackTrace) =>
                                      Image.asset(
                                    AppBranding.logoMarkBlue,
                                    height: 56,
                                    fit: BoxFit.contain,
                                    filterQuality: FilterQuality.high,
                                    semanticLabel: AppBranding.schoolName,
                                    errorBuilder: (_, e, st) => Text(
                                      AppBranding.schoolName,
                                      textAlign: TextAlign.center,
                                      style: textTheme.titleLarge?.copyWith(
                                        color: _blue,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(height: 28),
                              Text(
                                title,
                                textAlign: TextAlign.center,
                                style: textTheme.headlineSmall?.copyWith(
                                  color: AppVisual.ink,
                                  fontWeight: FontWeight.w400,
                                  height: 1.2,
                                ),
                              ),
                              const SizedBox(height: 14),
                              Text(
                                description,
                                textAlign: TextAlign.center,
                                style: textTheme.bodyMedium?.copyWith(
                                  color: AppVisual.inkMuted,
                                  height: 1.45,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                              const SizedBox(height: 20),
                              DecoratedBox(
                                decoration: BoxDecoration(
                                  color: _ivory,
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(
                                    color: AppVisual.border.withValues(
                                      alpha: 0.4,
                                    ),
                                  ),
                                ),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 16,
                                    vertical: 12,
                                  ),
                                  child: Text(
                                    email,
                                    textAlign: TextAlign.center,
                                    style: textTheme.titleSmall?.copyWith(
                                      color: _blue,
                                      fontWeight: FontWeight.w600,
                                      letterSpacing: 0.1,
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(height: 18),
                              Text(
                                continueCopy,
                                textAlign: TextAlign.center,
                                style: textTheme.bodyMedium?.copyWith(
                                  color: AppVisual.ink.withValues(alpha: 0.88),
                                  height: 1.45,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                              const SizedBox(height: 28),
                              FilledButton(
                                key: const ValueKey(
                                  'registration-guidance-login',
                                ),
                                onPressed: () {
                                  Navigator.of(context)
                                      .pushNamedAndRemoveUntil(
                                    '/login',
                                    (route) => false,
                                  );
                                },
                                style: FilledButton.styleFrom(
                                  minimumSize: const Size.fromHeight(52),
                                  backgroundColor: _blue,
                                  foregroundColor: Colors.white,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  textStyle: textTheme.labelLarge?.copyWith(
                                    fontWeight: FontWeight.w700,
                                    color: Colors.white,
                                  ),
                                ),
                                child: const Text('Accedi al tuo account'),
                              ),
                              const SizedBox(height: 12),
                              OutlinedButton(
                                key: const ValueKey(
                                  'registration-guidance-forgot',
                                ),
                                onPressed: () {
                                  Navigator.of(context)
                                      .pushNamed('/forgot-password');
                                },
                                style: OutlinedButton.styleFrom(
                                  minimumSize: const Size.fromHeight(48),
                                  foregroundColor: _blue,
                                  side: BorderSide(
                                    color: _blue.withValues(alpha: 0.55),
                                  ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  textStyle: textTheme.labelLarge?.copyWith(
                                    fontWeight: FontWeight.w600,
                                    color: _blue,
                                  ),
                                ),
                                child: const Text('Recupera password'),
                              ),
                              const SizedBox(height: 22),
                              Text(
                                'Non hai ancora attivato il tuo account? '
                                'Controlla l’email di conferma ricevuta in precedenza.',
                                textAlign: TextAlign.center,
                                style: textTheme.bodySmall?.copyWith(
                                  color: AppVisual.inkMuted.withValues(
                                    alpha: 0.9,
                                  ),
                                  height: 1.4,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 22),
                      Text(
                        'Quando il mare è calmo… traccia la rotta giusta.',
                        textAlign: TextAlign.center,
                        style: textTheme.titleMedium?.copyWith(
                          color: AppVisual.inkMuted.withValues(alpha: 0.75),
                          fontWeight: FontWeight.w400,
                          height: 1.35,
                        ),
                      ),
                      const SizedBox(height: 10),
                      TextButton(
                        key: const ValueKey('registration-guidance-home'),
                        onPressed: () {
                          // Welcome pubblica: reset stack+hash come Accedi→/login.
                          // popUntil(isFirst) lascia spesso #/register dopo
                          // pushReplacement dalla registrazione.
                          Navigator.of(context).pushNamedAndRemoveUntil(
                            '/',
                            (route) => false,
                          );
                        },
                        style: TextButton.styleFrom(
                          foregroundColor: AppVisual.inkMuted,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 10,
                          ),
                          textStyle: textTheme.labelLarge?.copyWith(
                            fontWeight: FontWeight.w600,
                            fontSize: 13.5,
                          ),
                        ),
                        child: const Text('← Torna alla pagina iniziale'),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
