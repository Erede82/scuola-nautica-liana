import 'package:flutter/material.dart';

import '../constants/app_branding.dart';
import '../theme/app_visual_tokens.dart';

/// Post-signup pubblico quando Auth non ha creato un account nuovo
/// (anti-enumerazione GoTrue: email già confermata / obfuscata).
///
/// Non dichiara «email inviata» né «email già registrata».
/// Stato account esplicito solo dopo prova di possesso (accesso).
class RegistrationAccountGuidancePage extends StatelessWidget {
  const RegistrationAccountGuidancePage({super.key, required this.email});

  final String email;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return Scaffold(
      backgroundColor: AppVisual.canvas,
      appBar: AppBar(
        title: const Text('Continua dall’accesso'),
        backgroundColor: AppVisual.logoBlue,
        foregroundColor: Colors.white,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 28, 24, 40),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Image.asset(
                AppBranding.logoMarkBlue,
                height: 72,
                fit: BoxFit.contain,
                filterQuality: FilterQuality.high,
                semanticLabel: AppBranding.schoolName,
                errorBuilder: (_, error, stackTrace) => Text(
                  AppBranding.schoolName,
                  style: textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w800,
                    color: AppVisual.ink,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 20),
            Text(
              'Usa l’accesso per questa email',
              textAlign: TextAlign.center,
              style: textTheme.headlineSmall?.copyWith(
                color: AppVisual.ink,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              'Non è stata avviata una nuova registrazione per',
              textAlign: TextAlign.center,
              style: textTheme.bodyMedium?.copyWith(
                color: AppVisual.ink.withValues(alpha: 0.85),
                height: 1.4,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              email,
              textAlign: TextAlign.center,
              style: textTheme.titleSmall?.copyWith(
                color: AppVisual.logoBlueDeep,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 20),
            _tipCard(
              icon: Icons.login_outlined,
              title: 'Accedi',
              body:
                  'Se hai già impostato la password, entra con email e password.',
            ),
            _tipCard(
              icon: Icons.lock_reset_outlined,
              title: 'Recupero password',
              body:
                  'Se non ricordi la password, richiedi il recupero dall’accesso. '
                  'La richiesta parte solo quando la invii tu.',
            ),
            _tipCard(
              icon: Icons.mark_email_unread_outlined,
              title: 'Conferma ancora in sospeso?',
              body:
                  'Se non hai mai aperto il link di conferma, controlla la posta '
                  '(anche spam) del messaggio precedente. Dopo la conferma, accedi.',
            ),
            const SizedBox(height: 24),
            FilledButton(
              key: const ValueKey('registration-guidance-login'),
              onPressed: () {
                Navigator.of(context).pushNamedAndRemoveUntil(
                  '/login',
                  (route) => false,
                );
              },
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(52),
                backgroundColor: AppVisual.logoBlue,
              ),
              child: const Text('Vai all’accesso'),
            ),
            const SizedBox(height: 12),
            OutlinedButton(
              key: const ValueKey('registration-guidance-forgot'),
              onPressed: () {
                Navigator.of(context).pushNamed('/forgot-password');
              },
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(48),
                foregroundColor: AppVisual.logoBlueDeep,
              ),
              child: const Text('Recupero password'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _tipCard({
    required IconData icon,
    required String title,
    required String body,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: AppVisual.ivory,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppVisual.chipFill),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, color: AppVisual.logoBlue, size: 26),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        color: AppVisual.ink,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      body,
                      style: TextStyle(
                        color: AppVisual.ink.withValues(alpha: 0.8),
                        height: 1.35,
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
