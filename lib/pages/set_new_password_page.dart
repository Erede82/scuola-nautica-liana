import 'package:flutter/material.dart';

import '../app_root_navigator.dart';
import '../constants/app_branding.dart';
import '../repositories/student_auth_registry.dart';
import '../services/auth_flow_state.dart';
import '../services/auth_logout_navigation.dart';
import '../services/auth_password_setup.dart';
import '../services/html_splash_lifecycle.dart';
import '../theme/app_visual_tokens.dart';

/// Completa il recovery Auth: richiede sessione recovery già stabilita dal link email.
class SetNewPasswordPage extends StatefulWidget {
  const SetNewPasswordPage({super.key});

  @override
  State<SetNewPasswordPage> createState() => _SetNewPasswordPageState();
}

class _SetNewPasswordPageState extends State<SetNewPasswordPage> {
  final _formKey = GlobalKey<FormState>();
  final _passwordCtrl = TextEditingController();
  final _confirmCtrl = TextEditingController();
  bool _loading = false;
  bool _obscure = true;

  static const Color _primaryColor = AppVisual.logoBlue;
  static const Color _backgroundColor = AppVisual.canvas;
  static const Color _textPrimaryColor = AppVisual.ink;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      HtmlSplashLifecycle.markAppSurfaceReady();
    });
  }

  @override
  void dispose() {
    passwordRecoveryInProgress.value = false;
    _passwordCtrl.dispose();
    _confirmCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    if (!_formKey.currentState!.validate()) return;
    if (_loading) return;

    setState(() => _loading = true);
    try {
      final err = await studentAuthRepository.updatePassword(
        newPassword: _passwordCtrl.text,
      );
      if (!mounted) return;
      if (err != null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(err), behavior: SnackBarBehavior.floating),
        );
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Password aggiornata. Accedi con la nuova password.'),
          behavior: SnackBarBehavior.floating,
        ),
      );
      completePasswordSetup();
      await signOutAndReturnToWelcome();
      appRootNavigatorKey.currentState?.pushNamed('/login');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return Scaffold(
      backgroundColor: _backgroundColor,
      appBar: AppBar(
        title: const Text('Imposta nuova password'),
        backgroundColor: _primaryColor,
        foregroundColor: Colors.white,
        centerTitle: true,
        automaticallyImplyLeading: false,
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(24, 28, 24, 32),
          children: [
            Center(
              child: Image.asset(
                AppBranding.logoMarkBlue,
                height: 64,
                fit: BoxFit.contain,
                filterQuality: FilterQuality.high,
                semanticLabel: AppBranding.schoolName,
                errorBuilder: (context, error, stackTrace) => Text(
                  AppBranding.schoolName,
                  textAlign: TextAlign.center,
                  style: textTheme.titleLarge?.copyWith(
                    color: _textPrimaryColor,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'Scegli la password personale per il tuo account. '
              'Il link dall’email (invito o recupero) deve essere ancora valido '
              'in questo browser.',
              textAlign: TextAlign.center,
              style: textTheme.bodyMedium?.copyWith(
                color: _textPrimaryColor.withValues(alpha: 0.85),
                height: 1.45,
              ),
            ),
            const SizedBox(height: 28),
            TextFormField(
              controller: _passwordCtrl,
              obscureText: _obscure,
              decoration: _decoration('Nuova password').copyWith(
                suffixIcon: IconButton(
                  onPressed: () => setState(() => _obscure = !_obscure),
                  icon: Icon(
                    _obscure
                        ? Icons.visibility_outlined
                        : Icons.visibility_off_outlined,
                  ),
                ),
              ),
              validator: (v) {
                final t = v ?? '';
                if (t.length < 8) {
                  return 'Usa almeno 8 caratteri.';
                }
                return null;
              },
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _confirmCtrl,
              obscureText: _obscure,
              decoration: _decoration('Conferma password'),
              onFieldSubmitted: (_) => _submit(),
              validator: (v) {
                if (v != _passwordCtrl.text) {
                  return 'Le password non coincidono.';
                }
                return null;
              },
            ),
            const SizedBox(height: 24),
            FilledButton(
              key: const Key('set_new_password_submit'),
              onPressed: _loading ? null : _submit,
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(52),
                backgroundColor: _primaryColor,
              ),
              child: _loading
                  ? const SizedBox(
                      height: 22,
                      width: 22,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Text('Salva password'),
            ),
          ],
        ),
      ),
    );
  }

  InputDecoration _decoration(String label) {
    return InputDecoration(
      labelText: label,
      filled: true,
      fillColor: Colors.white,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: AppVisual.chipFill),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: _primaryColor, width: 1.4),
      ),
    );
  }
}
