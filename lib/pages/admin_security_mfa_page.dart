import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../config/device_login_admin_qr_config.dart';
import '../config/supabase_config.dart';
import '../services/device_login_admin_access.dart';
import '../services/device_login_admin_mfa_enroll.dart';
import '../theme/app_visual_tokens.dart';
import '../widgets/branded_app_bar_title.dart';

/// Account → Verifica di sicurezza amministratore (enrollment TOTP separato).
/// Non approva challenge QR e non abbassa aal2.
class AdminSecurityMfaPage extends StatefulWidget {
  const AdminSecurityMfaPage({super.key});

  @override
  State<AdminSecurityMfaPage> createState() => _AdminSecurityMfaPageState();
}

class _AdminSecurityMfaPageState extends State<AdminSecurityMfaPage> {
  bool _loading = true;
  bool _busy = false;
  bool _accessDenied = false;
  bool _totpReady = false;
  String? _status;
  String? _code;
  DeviceLoginAdminMfaEnrollResult? _enrollment;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _refresh());
  }

  Future<void> _refresh() async {
    if (!mounted) return;
    if (!DeviceLoginAdminQrConfig.enabled ||
        !canUseAdminDeviceLoginFromContext(context)) {
      setState(() {
        _accessDenied = true;
        _loading = false;
      });
      return;
    }
    if (!SupabaseConfig.isConfigured) {
      setState(() {
        _loading = false;
        _status = 'Supabase non configurato in questa build.';
      });
      return;
    }
    setState(() {
      _loading = true;
      _status = null;
    });
    try {
      final ready = await hasVerifiedTotpFactor();
      if (!mounted) return;
      setState(() {
        _totpReady = ready;
        _loading = false;
        _status = ready
            ? 'Autenticatore TOTP attivo. Puoi collegare un computer.'
            : 'Nessun autenticatore TOTP configurato.';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _status = humanizeAdminMfaAuthError(e);
      });
    }
  }

  Future<void> _startEnroll() async {
    setState(() {
      _busy = true;
      _status = null;
      _code = null;
    });
    try {
      final res = await beginTotpEnrollment();
      if (!mounted) return;
      setState(() {
        _enrollment = res;
        _totpReady = false;
        _status =
            'Scansiona il QR con l’app autenticatore, oppure inserisci la chiave manuale. Poi conferma il codice a 6 cifre.';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _status = humanizeAdminMfaAuthError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _cancelEnroll() async {
    setState(() {
      _busy = true;
      _status = null;
    });
    try {
      await cancelPendingTotpEnrollment();
      if (!mounted) return;
      setState(() {
        _enrollment = null;
        _code = null;
        _status = 'Configurazione annullata.';
      });
      await _refresh();
    } catch (e) {
      if (!mounted) return;
      setState(() => _status = humanizeAdminMfaAuthError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _verifyEnroll() async {
    final enroll = _enrollment;
    final code = _code?.trim() ?? '';
    if (enroll == null) return;
    if (!RegExp(r'^\d{6}$').hasMatch(code)) {
      setState(() => _status = 'Inserisci il codice TOTP a sei cifre.');
      return;
    }
    setState(() {
      _busy = true;
      _status = null;
    });
    try {
      await verifyTotpEnrollment(factorId: enroll.factorId, code: code);
      if (!mounted) return;
      final ready = await hasVerifiedTotpFactor();
      if (!mounted) return;
      setState(() {
        _enrollment = null;
        _code = null;
        _totpReady = ready;
        _status = ready
            ? 'Verifica di sicurezza attivata. Ora puoi usare «Collega un computer».'
            : 'Verifica inviata, ma il fattore non risulta ancora attivo. Riprova.';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _status = humanizeAdminMfaAuthError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final enroll = _enrollment;

    return Scaffold(
      backgroundColor: AppVisual.canvas,
      appBar: lianaAppBar(
        context: context,
        title: 'Verifica di sicurezza',
      ),
      body: SafeArea(
        child: _accessDenied
            ? Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text(
                    !DeviceLoginAdminQrConfig.enabled
                        ? 'Funzione non attiva in questa build.'
                        : 'Disponibile solo agli amministratori scuola.',
                    textAlign: TextAlign.center,
                    style: textTheme.bodyLarge?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              )
            : ListView(
                padding: EdgeInsets.fromLTRB(
                  20,
                  24,
                  20,
                  24 + MediaQuery.paddingOf(context).bottom,
                ),
                children: [
                  Text(
                    'Verifica di sicurezza amministratore',
                    textAlign: TextAlign.center,
                    style: textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Configura un autenticatore TOTP personale prima di collegare un computer. '
                    'I segreti non vengono salvati nei log dell’app.',
                    textAlign: TextAlign.center,
                    style: textTheme.bodyMedium?.copyWith(height: 1.4),
                  ),
                  const SizedBox(height: 20),
                  if (_loading)
                    const Center(child: CircularProgressIndicator())
                  else ...[
                    Container(
                      key: const Key('admin_security_mfa_status_card'),
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: AppVisual.border),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            _totpReady
                                ? 'Stato: TOTP attivo'
                                : 'Stato: TOTP non configurato',
                            textAlign: TextAlign.center,
                            style: textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w800,
                              color: _totpReady
                                  ? const Color(0xFF1B7A4A)
                                  : AppVisual.logoBlue,
                            ),
                          ),
                          if (_status != null) ...[
                            const SizedBox(height: 10),
                            Text(
                              _status!,
                              textAlign: TextAlign.center,
                              style: textTheme.bodyMedium?.copyWith(
                                height: 1.35,
                              ),
                            ),
                          ],
                          const SizedBox(height: 16),
                          if (!_totpReady && enroll == null)
                            FilledButton(
                              key: const Key('admin_security_mfa_enroll_start'),
                              onPressed: _busy ? null : _startEnroll,
                              child: const Text('Configura autenticatore TOTP'),
                            ),
                          if (enroll != null) ...[
                            Center(
                              child: QrImageView(
                                data: enroll.qrPayload,
                                size: 180,
                                backgroundColor: Colors.white,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              'Chiave manuale (non condividere):',
                              textAlign: TextAlign.center,
                              style: textTheme.bodySmall,
                            ),
                            SelectableText(
                              enroll.secret,
                              textAlign: TextAlign.center,
                              style: textTheme.bodySmall?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            TextButton(
                              onPressed: _busy
                                  ? null
                                  : () async {
                                      await Clipboard.setData(
                                        ClipboardData(text: enroll.secret),
                                      );
                                    },
                              child: const Text('Copia chiave'),
                            ),
                            const SizedBox(height: 8),
                            TextField(
                              key: const Key('admin_security_mfa_totp'),
                              keyboardType: TextInputType.number,
                              maxLength: 6,
                              inputFormatters: [
                                FilteringTextInputFormatter.digitsOnly,
                              ],
                              decoration: const InputDecoration(
                                labelText: 'Codice TOTP (6 cifre)',
                                border: OutlineInputBorder(),
                                counterText: '',
                              ),
                              onChanged: (v) => _code = v,
                            ),
                            const SizedBox(height: 12),
                            FilledButton(
                              key: const Key('admin_security_mfa_verify'),
                              onPressed: _busy ? null : _verifyEnroll,
                              child: _busy
                                  ? const SizedBox(
                                      width: 22,
                                      height: 22,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                      ),
                                    )
                                  : const Text('Conferma attivazione'),
                            ),
                            const SizedBox(height: 8),
                            OutlinedButton(
                              key: const Key('admin_security_mfa_cancel'),
                              onPressed: _busy ? null : _cancelEnroll,
                              child: const Text('Annulla configurazione'),
                            ),
                          ],
                          if (_totpReady) ...[
                            OutlinedButton(
                              key: const Key('admin_security_mfa_refresh'),
                              onPressed: _busy ? null : _refresh,
                              child: const Text('Aggiorna stato'),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ],
              ),
      ),
    );
  }
}
