import 'package:flutter/material.dart';

import '../../domain/backoffice/backoffice.dart';
import '../../domain/international_phone.dart';
import '../../repositories/backoffice/backoffice_repository.dart';
import '../../services/staff_access_service.dart';
import '../../theme/app_visual_tokens.dart';
import '../../utils/admin_access_utils.dart';
import '../../services/auth_identity.dart';
import 'assign_practice_registry_dialog.dart';
import 'backoffice_formatters.dart';
import 'backoffice_ui_tokens.dart';
import 'edit_student_anagrafica_dialog.dart';
import 'edit_student_phone_dialog.dart';
import 'rectify_practice_registry_dialog.dart';
import 'student_360_activity_log_section.dart';
import 'student_360_photo_signature_section.dart';
import 'student_360_qr_access_section.dart';
import 'student_360_section_layout.dart';
import 'student_onboarding_section.dart';
import 'student_record_dialogs.dart';

/// Tab Scheda: anagrafica, iscrizione, pratica/registro, foto/firma, azioni segreteria.
class Student360SchedaSection extends StatelessWidget {
  const Student360SchedaSection({
    super.key,
    required this.view,
    required this.repository,
    required this.onRefreshDetail,
  });

  final StudentAdmin360View view;
  final BackofficeRepository repository;
  final BackofficeDetailRefresh onRefreshDetail;

  static const double _photoColumnWidth = 200;

  static String registryPracticeTypeLabelIt(String? t) {
    switch (t) {
      case 'new_license':
        return 'Conseguimento patente';
      case 'renewal':
        return 'Rinnovo patente';
      case 'duplicate':
        return 'Duplicato patente';
      default:
        if (t == null || t.isEmpty) return '—';
        return t;
    }
  }

  static String _documentiLine(StudentAdmin360View view) {
    final d = view.practiceDossier;
    if (d == null) {
      return 'Fascicolo non ancora aperto';
    }
    return BackofficeFormatters.documentStatus(d.documentStatus);
  }

  Widget _phoneRow(
    BuildContext context,
    StudentProfile p,
    TextTheme textTheme,
    double kvLabel,
    double kvPad,
  ) {
    final display = InternationalPhoneRules.formatForDisplay(
      p.phone,
      phoneCountryIso2: p.phoneCountryIso2,
    );
    return Padding(
      padding: EdgeInsets.only(bottom: kvPad),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: kvLabel,
            child: Text(
              'Telefono',
              style: textTheme.bodyMedium?.copyWith(
                color: AppVisual.inkMuted,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          Expanded(
            child: Text(
              display,
              key: const ValueKey('student-360-phone-value'),
              style: textTheme.bodyMedium?.copyWith(
                color: AppVisual.ink,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          IconButton(
            key: const ValueKey('student-360-edit-phone'),
            tooltip: 'Modifica cellulare',
            visualDensity: VisualDensity.compact,
            constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
            icon: const Icon(Icons.edit_outlined, size: 20),
            onPressed: () async {
              final ok = await showEditStudentPhoneDialog(
                context: context,
                repository: repository,
                studentId: p.id,
                currentPhone: p.phone,
                currentPhoneCountryIso2: p.phoneCountryIso2,
              );
              if (ok) {
                await onRefreshDetail();
              }
            },
          ),
        ],
      ),
    );
  }

  Widget _anagraficaColonna(
    BuildContext context,
    StudentProfile p,
    PostalAddress? addr,
    TextTheme textTheme,
  ) {
    const kvLabel = 132.0;
    const kvPad = 6.0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        student360SubsectionTitle('Dati personali', textTheme),
        student360KvRow(
          'Nome',
          p.firstName,
          textTheme,
          labelWidth: kvLabel,
          bottomPadding: kvPad,
        ),
        student360KvRow(
          'Cognome',
          p.lastName,
          textTheme,
          labelWidth: kvLabel,
          bottomPadding: kvPad,
        ),
        student360KvRow(
          'Codice fiscale',
          p.taxCode ?? '—',
          textTheme,
          labelWidth: kvLabel,
          bottomPadding: kvPad,
        ),
        student360KvRow(
          'Data di nascita',
          p.birthDate != null ? BackofficeFormatters.dateUi(p.birthDate) : '—',
          textTheme,
          labelWidth: kvLabel,
          bottomPadding: kvPad,
        ),
        if (p.birthPlace != null && p.birthPlace!.trim().isNotEmpty)
          student360KvRow(
            'Luogo di nascita',
            p.birthPlace!.trim(),
            textTheme,
            labelWidth: kvLabel,
            bottomPadding: kvPad,
          ),
        if (p.gender != null && p.gender!.trim().isNotEmpty)
          student360KvRow(
            'Genere',
            p.gender!.trim(),
            textTheme,
            labelWidth: kvLabel,
            bottomPadding: kvPad,
          ),
        const SizedBox(height: 8),
        student360SubsectionTitle('Contatti', textTheme),
        _phoneRow(context, p, textTheme, kvLabel, kvPad),
        student360KvRow(
          'Email',
          p.email ?? '—',
          textTheme,
          labelWidth: kvLabel,
          bottomPadding: kvPad,
        ),
        const SizedBox(height: 8),
        student360SubsectionTitle('Residenza', textTheme),
        student360KvRow(
          'Indirizzo',
          (addr?.streetLine1 != null && addr!.streetLine1!.trim().isNotEmpty)
              ? addr.streetLine1!.trim()
              : '—',
          textTheme,
          labelWidth: kvLabel,
          bottomPadding: kvPad,
        ),
        student360KvRow(
          'CAP',
          (addr?.postalCode != null && addr!.postalCode!.trim().isNotEmpty)
              ? addr.postalCode!.trim()
              : '—',
          textTheme,
          labelWidth: kvLabel,
          bottomPadding: kvPad,
        ),
        student360KvRow(
          'Comune',
          (addr?.city != null && addr!.city!.trim().isNotEmpty)
              ? addr.city!.trim()
              : '—',
          textTheme,
          labelWidth: kvLabel,
          bottomPadding: kvPad,
        ),
        student360KvRow(
          'Provincia',
          (addr?.provinceCode != null && addr!.provinceCode!.trim().isNotEmpty)
              ? addr.provinceCode!.trim()
              : '—',
          textTheme,
          labelWidth: kvLabel,
          bottomPadding: kvPad,
        ),
      ],
    );
  }

  static const double _siblingCardMinHeight = 320;

  Widget _iscrizioneCard(
    StudentProfile p,
    TextTheme textTheme, {
    bool stretch = false,
  }) {
    return Student360InfoCard(
      title: 'Iscrizione',
      stretch: stretch,
      minHeight: stretch ? _siblingCardMinHeight : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          student360KvRow(
            'Percorso',
            BackofficeFormatters.enrollmentCoursePath(p.enrolledCoursePath),
            textTheme,
            labelWidth: 140,
            bottomPadding: 8,
          ),
          student360KvRow(
            'Categoria',
            BackofficeFormatters.categoryName(p.enrolledLicenseCategory),
            textTheme,
            labelWidth: 140,
            bottomPadding: 8,
          ),
          student360KvRow(
            'Stato iscrizione',
            BackofficeFormatters.registrationStatus(p.registrationStatus),
            textTheme,
            labelWidth: 140,
            bottomPadding: 8,
          ),
          student360KvRow(
            'Stato onboarding',
            BackofficeFormatters.onboardingStatus(p.onboardingStatus),
            textTheme,
            labelWidth: 140,
            bottomPadding: 8,
          ),
          student360KvRow(
            'Account app',
            p.linkedAuthUserId ?? 'Non collegato',
            textTheme,
            labelWidth: 140,
            bottomPadding: 8,
          ),
          student360KvRow(
            'Data iscrizione',
            BackofficeFormatters.dateUi(
              p.effectiveEnrollmentDate(
                practiceRegistrationDate: view.practiceDossier?.registrationDate,
              ),
            ),
            textTheme,
            labelWidth: 140,
            bottomPadding: 8,
          ),
          student360KvRow(
            'Inserito nel software',
            p.createdAt != null
                ? BackofficeFormatters.dateUi(p.createdAt)
                : '—',
            textTheme,
            labelWidth: 140,
            bottomPadding: 8,
          ),
          student360KvRow(
            'Stato documenti',
            _documentiLine(view),
            textTheme,
            labelWidth: 140,
            bottomPadding: 8,
          ),
          if (p.onboardingNotes != null &&
              p.onboardingNotes!.trim().isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              'Note onboarding',
              style: textTheme.labelMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 2),
            SelectableText(p.onboardingNotes!, style: textTheme.bodySmall),
          ],
        ],
      ),
    );
  }

  Widget _praticaCard(
    BuildContext context,
    PracticeLicenseDossier? d,
    TextTheme textTheme, {
    bool stretch = false,
  }) {
    return Student360InfoCard(
      title: 'Pratica',
      stretch: stretch,
      minHeight: stretch ? _siblingCardMinHeight : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (d == null)
            Text(
              'Nessun fascicolo aperto.',
              style: textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            )
          else ...[
            student360KvRow(
              'Tipo pratica',
              registryPracticeTypeLabelIt(d.practiceType),
              textTheme,
              labelWidth: 140,
              bottomPadding: 8,
            ),
            student360KvRow(
              'Stato pratica',
              BackofficeFormatters.practiceStatus(d.practiceStatus),
              textTheme,
              labelWidth: 140,
              bottomPadding: 8,
            ),
            student360KvRow(
              'Stato documenti',
              BackofficeFormatters.documentStatus(d.documentStatus),
              textTheme,
              labelWidth: 140,
              bottomPadding: 8,
            ),
            student360KvRow(
              'Data iscrizione',
              BackofficeFormatters.dateUi(d.registrationDate),
              textTheme,
              labelWidth: 140,
              bottomPadding: 8,
            ),
            if (d.registryYear != null)
              student360KvRow(
                'Anno registro',
                '${d.registryYear}',
                textTheme,
                labelWidth: 140,
                bottomPadding: 8,
              ),
            student360KvRow(
              'N. registro',
              (d.registryNumber != null &&
                      d.registryCode != null &&
                      d.registryCode!.isNotEmpty)
                  ? '${d.registryNumber}'
                  : 'Non assegnato',
              textTheme,
              labelWidth: 140,
              bottomPadding: 8,
            ),
            student360KvRow(
              'Codice registro',
              (d.registryCode != null && d.registryCode!.isNotEmpty)
                  ? d.registryCode!
                  : '—',
              textTheme,
              labelWidth: 140,
              bottomPadding: 8,
            ),
            student360KvRow(
              'Classificazione registro',
              d.registryConfirmationStatus.labelIt,
              textTheme,
              labelWidth: 140,
              bottomPadding: 8,
            ),
            if (view.profile.isTestAccount)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Chip(
                    key: const ValueKey('student-360-test-account-chip'),
                    label: const Text('TEST'),
                    visualDensity: VisualDensity.compact,
                    backgroundColor: Colors.orange.shade100,
                  ),
                ),
              ),
            if (canAssignPracticeRegistryNumberToDossier(d)) ...[
              const SizedBox(height: 4),
              Align(
                alignment: Alignment.centerLeft,
                child: OutlinedButton.icon(
                  key: const ValueKey('student-360-assign-registry'),
                  style: OutlinedButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    foregroundColor: BackofficeUiTokens.primary,
                  ),
                  onPressed: () async {
                    final regDate = d.registrationDate;
                    if (regDate == null) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text(
                            'Data iscrizione mancante: impossibile assegnare il numero di registro.',
                          ),
                          behavior: SnackBarBehavior.floating,
                        ),
                      );
                      return;
                    }
                    final assignment =
                        await showAssignPracticeRegistryNumberDialog(
                      context: context,
                      repository: repository,
                      practiceDossierId: d.id,
                      registrationDate: regDate,
                      studentFullName: view.profile.displayName,
                    );
                    if (!context.mounted) return;
                    if (assignment == null) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          'Numero registro assegnato: ${assignment.registryCode}',
                        ),
                        behavior: SnackBarBehavior.floating,
                      ),
                    );
                    await onRefreshDetail();
                  },
                  icon: const Icon(Icons.tag_outlined, size: 18),
                  label: const Text('Assegna n. registro'),
                ),
              ),
              const SizedBox(height: 8),
            ],
            ValueListenableBuilder<StaffAccessSnapshot>(
              valueListenable: staffAccessNotifier,
              builder: (context, snap, _) {
                final isAdmin = AdminAccessUtils.isSchoolAdmin(
                  email: AuthIdentity.resolvedAccountEmail(),
                  staffRole: snap.staffRole,
                );
                if (!isAdmin) return const SizedBox.shrink();

                final canRectify = canRectifyPracticeRegistryNumber(
                  practiceType: d.practiceType,
                  hasRegistryNumberAssigned:
                      practiceDossierHasRegistryNumberAssigned(d),
                );

                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (canRectify) ...[
                      Align(
                        alignment: Alignment.centerLeft,
                        child: OutlinedButton.icon(
                          key: const ValueKey('student-360-rectify-registry'),
                          style: OutlinedButton.styleFrom(
                            visualDensity: VisualDensity.compact,
                            foregroundColor: BackofficeUiTokens.primary,
                          ),
                          onPressed: () async {
                            final year = d.registryYear;
                            final number = d.registryNumber;
                            if (year == null || number == null) return;
                            final result =
                                await showRectifyPracticeRegistryNumberDialog(
                              context: context,
                              repository: repository,
                              practiceDossierId: d.id,
                              currentRegistryYear: year,
                              currentRegistryNumber: number,
                              currentRegistryCode: d.registryCode,
                              studentFullName: view.profile.displayName,
                            );
                            if (!context.mounted) return;
                            if (result == null) return;
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(
                                  'Registro aggiornato: '
                                  '${result.oldRegistryCode ?? result.oldRegistryNumber} → '
                                  '${result.registryCode}',
                                ),
                                behavior: SnackBarBehavior.floating,
                              ),
                            );
                            await onRefreshDetail();
                          },
                          icon: const Icon(Icons.edit_outlined, size: 18),
                          label: const Text('Modifica numero registro'),
                        ),
                      ),
                      const SizedBox(height: 8),
                    ],
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton(
                        key: const ValueKey(
                          'student-360-registry-classification',
                        ),
                        onPressed: () async {
                          final next = await showDialog<
                              PracticeRegistryConfirmationStatus>(
                            context: context,
                            builder: (ctx) {
                              return SimpleDialog(
                                title: const Text('Classificazione registro'),
                                children: [
                                  for (final s
                                      in PracticeRegistryConfirmationStatus
                                          .values)
                                    SimpleDialogOption(
                                      onPressed: () =>
                                          Navigator.of(ctx).pop(s),
                                      child: Text(s.labelIt),
                                    ),
                                ],
                              );
                            },
                          );
                          if (next == null || !context.mounted) return;
                          try {
                            await repository
                                .setPracticeRegistryConfirmationStatus(
                              practiceDossierId: d.id,
                              status: next,
                              reason: 'Modifica da Scheda 360',
                            );
                            if (!context.mounted) return;
                            await onRefreshDetail();
                          } catch (e) {
                            if (!context.mounted) return;
                            final msg =
                                e is StateError ? e.message : e.toString();
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(
                                  'Impossibile aggiornare la classificazione.\n$msg',
                                ),
                                behavior: SnackBarBehavior.floating,
                              ),
                            );
                          }
                        },
                        child: const Text('Modifica classificazione'),
                      ),
                    ),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton(
                        key: const ValueKey('student-360-toggle-test-flag'),
                        onPressed: () async {
                          final makeTest = !view.profile.isTestAccount;
                          try {
                            await repository.setStudentTestAccountFlag(
                              studentId: view.profile.id,
                              isTestAccount: makeTest,
                              reason: makeTest
                                  ? 'Marcatura TEST da Scheda 360'
                                  : 'Rimozione flag TEST da Scheda 360',
                            );
                            if (!context.mounted) return;
                            await onRefreshDetail();
                          } catch (e) {
                            if (!context.mounted) return;
                            final msg =
                                e is StateError ? e.message : e.toString();
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(
                                  'Impossibile aggiornare il flag TEST.\n$msg',
                                ),
                                behavior: SnackBarBehavior.floating,
                              ),
                            );
                          }
                        },
                        child: Text(
                          view.profile.isTestAccount
                              ? 'Rimuovi flag TEST'
                              : 'Segna come TEST',
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                  ],
                );
              },
            ),
            if (d.practiceNumber != null && d.practiceNumber!.trim().isNotEmpty)
              student360KvRow(
                'N. pratica',
                d.practiceNumber!,
                textTheme,
                labelWidth: 140,
                bottomPadding: 8,
              ),
            if (d.licenseNumber != null && d.licenseNumber!.trim().isNotEmpty)
              student360KvRow(
                'N. patente',
                d.licenseNumber!,
                textTheme,
                labelWidth: 140,
                bottomPadding: 8,
              ),
            if (d.issueDate != null)
              student360KvRow(
                'Rilascio',
                BackofficeFormatters.dateUi(d.issueDate),
                textTheme,
                labelWidth: 140,
                bottomPadding: 8,
              ),
            if (d.expirationDate != null)
              student360KvRow(
                'Scadenza',
                BackofficeFormatters.dateUi(d.expirationDate),
                textTheme,
                labelWidth: 140,
                bottomPadding: 8,
              ),
          ],
          const SizedBox(height: 8),
          FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: BackofficeUiTokens.primary,
              foregroundColor: Colors.white,
              visualDensity: VisualDensity.compact,
            ),
            onPressed: () => showUpdatePracticeDossierDialog(
              context,
              view: view,
              repository: repository,
              onRefreshDetail: onRefreshDetail,
            ),
            icon: const Icon(Icons.folder_shared_outlined, size: 18),
            label: const Text('Aggiorna fascicolo'),
          ),
          const SizedBox(height: 12),
          student360SubsectionTitle('Azioni', textTheme),
          const SizedBox(height: 8),
          StudentOnboardingSection(
            view: view,
            repository: repository,
            onRefreshDetail: onRefreshDetail,
            embeddedInScheda: true,
            compactActions: true,
            inlineInPraticaCard: true,
            hideRegistrationFee: true,
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = view.profile;
    final d = view.practiceDossier;
    final textTheme = Theme.of(context).textTheme;
    final addr = p.address;

    return Student360SectionScroll(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final wide = constraints.maxWidth >= student360TwoColumnBreakpoint;

          final schedaAllievo = Student360InfoCard(
            title: 'Scheda allievo',
            titleTrailing: IconButton(
              key: const ValueKey('student-360-edit-anagrafica'),
              tooltip: 'Modifica anagrafica',
              visualDensity: VisualDensity.compact,
              constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
              icon: const Icon(Icons.edit_outlined, size: 20),
              onPressed: () async {
                final ok = await showEditStudentAnagraficaDialog(
                  context: context,
                  repository: repository,
                  profile: p,
                );
                if (!context.mounted) return;
                if (ok) {
                  final fresh = await repository.getStudentAdmin360(p.id);
                  if (fresh != null) {
                    await onRefreshDetail(fresh);
                  } else {
                    await onRefreshDetail();
                  }
                  if (!context.mounted) return;
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Anagrafica aggiornata.')),
                  );
                }
              },
            ),
            child: wide
                ? Student360ResponsiveRow(
                    spacing: 20,
                    leftFixedWidth: _photoColumnWidth,
                    left: Student360PhotoSignatureSection(
                      view: view,
                      repository: repository,
                      onRefreshDetail: onRefreshDetail,
                      sidebarLayout: true,
                    ),
                    right: _anagraficaColonna(context, p, addr, textTheme),
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Student360PhotoSignatureSection(
                        view: view,
                        repository: repository,
                        onRefreshDetail: onRefreshDetail,
                        sidebarLayout: true,
                      ),
                      const SizedBox(height: 16),
                      _anagraficaColonna(context, p, addr, textTheme),
                    ],
                  ),
          );

          final iscrizionePratica = Student360SiblingCardsRow(
            spacing: 12,
            left: _iscrizioneCard(p, textTheme, stretch: wide),
            right: _praticaCard(context, d, textTheme, stretch: wide),
          );

          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              schedaAllievo,
              const SizedBox(height: 12),
              iscrizionePratica,
              const SizedBox(height: 12),
              Student360QrAccessSection(
                view: view,
                repository: repository,
                onRefreshDetail: onRefreshDetail,
              ),
              const SizedBox(height: 12),
              Student360ActivityLogSection(view: view),
            ],
          );
        },
      ),
    );
  }
}
