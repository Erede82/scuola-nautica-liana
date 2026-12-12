import 'dart:async';

import 'package:flutter/material.dart';

import '../constants/app_branding.dart';
import '../repositories/student_auth_registry.dart';
import '../theme/app_visual_tokens.dart';

/// Post-registrazione: conferma casella, ritardi, spam, reinvio con countdown 60s.
///
/// Non dichiara mai «email consegnata»: solo accettazione richiesta al server.
class RegistrationCheckEmailPage extends StatefulWidget {
  const RegistrationCheckEmailPage({super.key, required this.email});

  final String email;

  @override
  State<RegistrationCheckEmailPage> createState() =>
      _RegistrationCheckEmailPageState();
}

class _RegistrationCheckEmailPageState extends State<RegistrationCheckEmailPage> {
  static const int _cooldownSeconds = 60;

  int _secondsLeft = 0;
  Timer? _timer;
  bool _resending = false;
  String? _statusMessage;
  bool _statusIsError = false;

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _startCooldown() {
    _timer?.cancel();
    setState(() => _secondsLeft = _cooldownSeconds);
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) {
        t.cancel();
        return;
      }
      if (_secondsLeft <= 1) {
        t.cancel();
        setState(() => _secondsLeft = 0);
        return;
      }
      setState(() => _secondsLeft -= 1);
    });
  }

  Future<void> _resend() async {
    if (_resending || _secondsLeft > 0) return;
    setState(() {
      _resending = true;
      _statusMessage = null;
    });
    final err = await studentAuthRepository.resendSignupConfirmation(
      email: widget.email,
    );
    if (!mounted) return;
    setState(() {
      _resending = false;
      if (err == null) {
        _statusIsError = false;
        _statusMessage =
            'Richiesta di reinvio accettata dal server. Controlla la posta '
            '(anche spam). La consegna in inbox può richiedere alcuni secondi '
            'o più a seconda del provider.';
        _startCooldown();
      } else {
        _statusIsError = true;
        _statusMessage = err;
        final low = err.toLowerCase();
        if (low.contains('minuto') ||
            low.contains('429') ||
            low.contains('troppe')) {
          _startCooldown();
        }
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final canResend = !_resending && _secondsLeft == 0;

    return Scaffold(
      backgroundColor: AppVisual.canvas,
      appBar: AppBar(
        title: const Text('Controlla la posta'),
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
            'Conferma il tuo account',
            textAlign: TextAlign.center,
            style: textTheme.headlineSmall?.copyWith(
              color: AppVisual.ink,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 12),
          Text(
            'Abbiamo inviato una richiesta di conferma a',
            textAlign: TextAlign.center,
            style: textTheme.bodyMedium?.copyWith(
              color: AppVisual.ink.withValues(alpha: 0.85),
              height: 1.4,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            widget.email,
            textAlign: TextAlign.center,
            style: textTheme.titleSmall?.copyWith(
              color: AppVisual.logoBlueDeep,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 20),
          _tipCard(
            icon: Icons.mark_email_unread_outlined,
            title: 'Apri la casella di posta',
            body:
                'Cerca il messaggio di attivazione e apri il link per confermare '
                'l’account, poi accedi.',
          ),
          _tipCard(
            icon: Icons.schedule_outlined,
            title: 'Possibili ritardi',
            body:
                'Alcuni provider (es. Yahoo) possono ritardare la consegna di '
                'alcuni secondi o minuti. Attendi e aggiorna la posta.',
          ),
          _tipCard(
            icon: Icons.report_gmailerrorred_outlined,
            title: 'Controlla anche spam',
            body:
                'Se non vedi il messaggio, verifica cartelle Spam, Posta '
                'indesiderata o Promozioni.',
          ),
          if (_statusMessage != null) ...[
            const SizedBox(height: 12),
            Text(
              _statusMessage!,
              textAlign: TextAlign.center,
              style: textTheme.bodySmall?.copyWith(
                color: _statusIsError
                    ? Theme.of(context).colorScheme.error
                    : AppVisual.ink.withValues(alpha: 0.85),
                height: 1.4,
              ),
            ),
          ],
          const SizedBox(height: 24),
          FilledButton(
            key: const ValueKey('registration-resend-confirmation'),
            onPressed: canResend ? _resend : null,
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(52),
              backgroundColor: AppVisual.logoBlue,
            ),
            child: _resending
                ? const SizedBox(
                    height: 22,
                    width: 22,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : Text(
                    _secondsLeft > 0
                        ? 'Reinvia tra $_secondsLeft s'
                        : 'Reinvia email di conferma',
                  ),
          ),
          const SizedBox(height: 12),
          OutlinedButton(
            key: const ValueKey('registration-back-to-login'),
            onPressed: () {
              Navigator.of(context).pushNamedAndRemoveUntil(
                '/login',
                (route) => false,
              );
            },
            style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(48),
              foregroundColor: AppVisual.logoBlueDeep,
            ),
            child: const Text('Torna all’accesso'),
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
