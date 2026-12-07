import 'package:flutter/material.dart';

import '../../domain/backoffice/backoffice.dart';
import '../../repositories/backoffice/backoffice_repository.dart';
import '../../services/device_login_scheda_qr_status.dart';
import '../../services/staff_access_service.dart';
import '../../utils/admin_access_utils.dart';
import '../../services/auth_identity.dart';
import 'backoffice_formatters.dart';
import 'backoffice_ui_tokens.dart';
import 'student_360_section_layout.dart';

/// Sezione Scheda 360: stato Accesso QR computer (senza bypass Edge).
class Student360QrAccessSection extends StatefulWidget {
  const Student360QrAccessSection({
    super.key,
    required this.view,
    required this.repository,
    required this.onRefreshDetail,
    this.sessionsCapability =
        StudentSchedaQrSessionsCapability.unsupportedByStaffApi,
    this.activePcSessionCount,
    this.lastPcLinkAt,
    this.onRevokePcSessions,
  });

  final StudentAdmin360View view;
  final BackofficeRepository repository;
  final BackofficeDetailRefresh onRefreshDetail;

  /// Override testabile; default = API staff assente.
  final StudentSchedaQrSessionsCapability sessionsCapability;

  /// Conteggio sessioni PC attive se già noto (solo con capability staff).
  final int? activePcSessionCount;

  /// Ultimo collegamento PC se tracciato (solo con capability staff).
  final DateTime? lastPcLinkAt;

  /// Revoca staff opzionale (solo se [sessionsCapability] lo consente).
  final Future<void> Function()? onRevokePcSessions;

  @override
  State<Student360QrAccessSection> createState() =>
      _Student360QrAccessSectionState();
}

class _Student360QrAccessSectionState extends State<Student360QrAccessSection> {
  bool _busy = false;
  String? _error;

  StudentSchedaQrStatus get _status {
    final p = widget.view.profile;
    return computeStudentSchedaQrStatus(
      registrationStatus: p.registrationStatus,
      isTestAccount: p.isTestAccount,
      linkedAuthUserId: p.linkedAuthUserId,
      sessionsCapability: widget.sessionsCapability,
    );
  }

  bool _isStaffViewer(StaffAccessSnapshot snap) {
    return snap.staffRole != null ||
        AdminAccessUtils.isSchoolAdmin(
          email: AuthIdentity.resolvedAccountEmail(),
          staffRole: snap.staffRole,
        );
  }

  Future<void> _activateViaExistingFlow() async {
    if (_busy) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Attiva percorso'),
        content: const Text(
          'Attiva l’iscrizione con il flusso già esistente '
          '(registration_status → attivo). '
          'Non bypassa Edge QR e non crea nuovi numeri di registro.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Annulla'),
          ),
          FilledButton(
            key: const ValueKey('student-360-qr-confirm-activate'),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Conferma'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.repository.activateStudentCourse(widget.view.profile.id);
      final fresh =
          await widget.repository.getStudentAdmin360(widget.view.profile.id);
      if (fresh != null) {
        await widget.onRefreshDetail(fresh);
      } else {
        await widget.onRefreshDetail();
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Percorso attivato. QR disponibile se Auth resta collegato.'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e.toString());
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Attivazione non riuscita: $e'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _revokeWithConfirm() async {
    final revoke = widget.onRevokePcSessions;
    if (revoke == null || !_status.canShowStaffSessionControls) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Revoca collegamenti PC'),
        content: const Text(
          'Revocare le sessioni PC attive di questo allievo? '
          'L’operazione è registrata in audit lato Edge.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Annulla'),
          ),
          FilledButton(
            key: const ValueKey('student-360-qr-confirm-revoke'),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Revoca'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await revoke();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Sessioni PC revocate.'),
          behavior: SnackBarBehavior.floating,
        ),
      );
      await widget.onRefreshDetail();
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e.toString());
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Revoca non riuscita: $e'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final status = _status;
    final p = widget.view.profile;

    return Student360InfoCard(
      title: 'Accesso QR computer',
      child: ValueListenableBuilder<StaffAccessSnapshot>(
        valueListenable: staffAccessNotifier,
        builder: (context, snap, _) {
          final showActivate = _isStaffViewer(snap) &&
              !status.isAvailable &&
              p.registrationStatus == StudentRegistrationStatus.pending &&
              status.hasLinkedAuth;

          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (_busy) ...[
                const LinearProgressIndicator(minHeight: 2),
                const SizedBox(height: 8),
              ],
              student360KvRow(
                'Stato QR',
                status.statusLabel,
                textTheme,
                labelWidth: 140,
                bottomPadding: 8,
                valueKey: const ValueKey('student-360-qr-status'),
              ),
              if (status.unavailableReason != null)
                student360KvRow(
                  'Motivo',
                  status.unavailableReason!,
                  textTheme,
                  labelWidth: 140,
                  bottomPadding: 8,
                  valueKey: const ValueKey('student-360-qr-reason'),
                ),
              student360KvRow(
                'Stato iscrizione',
                BackofficeFormatters.registrationStatus(p.registrationStatus),
                textTheme,
                labelWidth: 140,
                bottomPadding: 8,
                valueKey: const ValueKey('student-360-qr-registration'),
              ),
              student360KvRow(
                'Flag TEST',
                p.isTestAccount ? 'Sì (non blocca il QR)' : 'No',
                textTheme,
                labelWidth: 140,
                bottomPadding: 8,
                valueKey: const ValueKey('student-360-qr-test-flag'),
              ),
              student360KvRow(
                'Account Auth',
                status.hasLinkedAuth ? 'Collegato' : 'Non collegato',
                textTheme,
                labelWidth: 140,
                bottomPadding: 8,
              ),
              if (status.canShowStaffSessionControls) ...[
                student360KvRow(
                  'Sessioni PC attive',
                  widget.activePcSessionCount != null
                      ? '${widget.activePcSessionCount}'
                      : '—',
                  textTheme,
                  labelWidth: 140,
                  bottomPadding: 8,
                  valueKey: const ValueKey('student-360-qr-sessions'),
                ),
                student360KvRow(
                  'Ultimo collegamento',
                  widget.lastPcLinkAt != null
                      ? BackofficeFormatters.dateUi(widget.lastPcLinkAt)
                      : 'Non tracciato',
                  textTheme,
                  labelWidth: 140,
                  bottomPadding: 8,
                  valueKey: const ValueKey('student-360-qr-last-link'),
                ),
                if (widget.onRevokePcSessions != null) ...[
                  const SizedBox(height: 4),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: OutlinedButton.icon(
                      key: const ValueKey('student-360-qr-revoke'),
                      style: OutlinedButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        foregroundColor: BackofficeUiTokens.primary,
                      ),
                      onPressed: _busy ? null : _revokeWithConfirm,
                      icon: const Icon(Icons.link_off_outlined, size: 18),
                      label: const Text('Revoca collegamenti PC'),
                    ),
                  ),
                ],
              ] else
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(
                    key: const ValueKey('student-360-qr-sessions-unsupported'),
                    'Sessioni PC e revoca da Scheda 360: non disponibili '
                    '(API staff assente; revoca solo dal percorso allievo o futura Edge autorizzata). '
                    'Nessun token o secret esposto qui.',
                    style: textTheme.bodySmall?.copyWith(
                      color: BackofficeUiTokens.textMuted,
                    ),
                  ),
                ),
              if (status.activationHint != null) ...[
                Text(
                  status.activationHint!,
                  style: textTheme.bodySmall?.copyWith(
                    color: BackofficeUiTokens.textMuted,
                  ),
                ),
                const SizedBox(height: 8),
              ],
              if (showActivate)
                Align(
                  alignment: Alignment.centerLeft,
                  child: FilledButton.icon(
                    key: const ValueKey('student-360-qr-activate'),
                    style: FilledButton.styleFrom(
                      backgroundColor: BackofficeUiTokens.success,
                      foregroundColor: Colors.white,
                      visualDensity: VisualDensity.compact,
                    ),
                    onPressed: _busy ? null : _activateViaExistingFlow,
                    icon: const Icon(Icons.play_circle_outline, size: 18),
                    label: const Text('Attiva percorso'),
                  ),
                ),
              if (_error != null) ...[
                const SizedBox(height: 8),
                Text(
                  _error!,
                  key: const ValueKey('student-360-qr-error'),
                  style: textTheme.bodySmall?.copyWith(
                    color: Colors.red.shade700,
                  ),
                ),
              ],
            ],
          );
        },
      ),
    );
  }
}
