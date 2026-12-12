import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../data/anagrafica/comuni_cap_repository.dart';
import '../../data/anagrafica/comuni_repository.dart';
import '../../domain/anagrafica/anagrafica_field_validation.dart';
import '../../domain/anagrafica/anagrafica_format.dart';
import '../../domain/anagrafica/codice_fiscale.dart';
import '../../domain/anagrafica/comune_catastale.dart';
import '../../domain/backoffice/backoffice.dart';
import '../../domain/course_taxonomy.dart';
import '../../domain/international_phone.dart';
import '../../repositories/backoffice/backoffice_repository.dart';
import '../../services/app_update/update_protected_dialog.dart';
import '../../services/app_update/update_protected_mutation.dart';
import '../../repositories/backoffice/student_fiscal_code_write_error.dart';
import '../../repositories/backoffice/management_repository_registry.dart';
import '../../theme/app_visual_tokens.dart';
import '../../utils/app_access_password_generator.dart';
import '../international_phone_field.dart';
import 'backoffice_formatters.dart';

enum _BackofficePracticeCategory { entro12Motore, d1, oltre12VelaMotore }

enum _StudentGender { male, female }

enum _RegistryPracticeType { newLicense, renewal, duplicate }

extension on _RegistryPracticeType {
  String get dbValue => switch (this) {
    _RegistryPracticeType.newLicense => 'new_license',
    _RegistryPracticeType.renewal => 'renewal',
    _RegistryPracticeType.duplicate => 'duplicate',
  };
}

class _PracticeCategorySpec {
  const _PracticeCategorySpec({
    required this.pathStorage,
    required this.licenseCategory,
  });

  /// Valore `students.enrolled_course_path` ammesso dal CHECK SQL.
  final String pathStorage;

  /// Valore `students.enrolled_license_category` (`motore` | `vela` | `d1`).
  final String licenseCategory;
}

/// Riferimento leggibile richiesto in note (gli enum DB restano compatibili).
String _operatorCatalogRef(_BackofficePracticeCategory c) {
  switch (c) {
    case _BackofficePracticeCategory.entro12Motore:
      return 'entro_12_miglia_motore';
    case _BackofficePracticeCategory.d1:
      return 'd1';
    case _BackofficePracticeCategory.oltre12VelaMotore:
      return 'oltre_12_miglia_vela_motore';
  }
}

_PracticeCategorySpec _specFor(_BackofficePracticeCategory c) {
  switch (c) {
    case _BackofficePracticeCategory.entro12Motore:
      return const _PracticeCategorySpec(
        pathStorage: EnrollmentCoursePathStorage.entro12Miglia,
        licenseCategory: 'motore',
      );
    case _BackofficePracticeCategory.d1:
      return const _PracticeCategorySpec(
        pathStorage: EnrollmentCoursePathStorage.d1,
        licenseCategory: 'd1',
      );
    case _BackofficePracticeCategory.oltre12VelaMotore:
      return const _PracticeCategorySpec(
        pathStorage: EnrollmentCoursePathStorage.entro12MigliaVela,
        licenseCategory: 'vela',
      );
  }
}

_BackofficePracticeCategory? _chipForPathAndCategory(
  String path,
  String licenseCategory,
) {
  for (final c in _BackofficePracticeCategory.values) {
    final spec = _specFor(c);
    if (spec.pathStorage == path && spec.licenseCategory == licenseCategory) {
      return c;
    }
  }
  return null;
}

_RegistryPracticeType? _registryTypeFromDb(String dbValue) {
  return switch (dbValue) {
    'new_license' => _RegistryPracticeType.newLicense,
    'renewal' => _RegistryPracticeType.renewal,
    'duplicate' => _RegistryPracticeType.duplicate,
    _ => null,
  };
}

String _composeInternalNotes({
  required String operatorNotes,
  required bool usesGlasses,
  required String categoryReference,
  required String? birthProvince,
}) {
  final blocks = <String>[];
  final op = operatorNotes.trim();
  if (op.isNotEmpty) {
    blocks.add(op);
  }
  final bp = birthProvince?.trim();
  if (bp != null && bp.isNotEmpty) {
    blocks.add('Provincia di nascita (indicata in segreteria): $bp');
  }
  final meta = <String>[
    'Categoria pratica (riferimento operatore): $categoryReference',
    'Occhiali/lenti: ${usesGlasses ? 'Sì' : 'No'}',
  ];
  blocks.add(meta.join('\n'));
  return blocks.join('\n\n');
}

Future<void> showAppAccessCredentialsDialog(
  BuildContext context,
  StudentAppAccessCredentials credentials,
) async {
  final isInvite =
      credentials.deliveryMode == StudentAppAccessDeliveryMode.emailInvite;
  await showUpdateProtectedDialog<void>(
    context: context,
    builder: (ctx) {
      Future<void> copyToClipboard() async {
        final text = isInvite
            ? 'Email: ${credentials.email}\n'
                'È stata inviata un’email per impostare la password.'
            : 'Email: ${credentials.email}\n'
                'Password temporanea: ${credentials.temporaryPassword}';
        await Clipboard.setData(ClipboardData(text: text));
        if (!ctx.mounted) return;
        ScaffoldMessenger.of(ctx).showSnackBar(
          SnackBar(
            content: Text(
              isInvite
                  ? 'Email copiata negli appunti.'
                  : 'Credenziali copiate negli appunti.',
            ),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }

      return AlertDialog(
        title: Text(
          isInvite ? 'Invito accesso app inviato' : 'Accesso app creato',
        ),
        content: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              SelectableText('Email: ${credentials.email}'),
              if (isInvite) ...[
                const SizedBox(height: 14),
                Text(
                  'È stata inviata un’email all’allievo per attivare l’account '
                  'e impostare una password personale. '
                  'Nessuna password è stata comunicata in chiaro.',
                  style: Theme.of(ctx).textTheme.bodySmall?.copyWith(
                    color: AppVisual.inkMuted,
                    height: 1.35,
                  ),
                ),
              ] else ...[
                const SizedBox(height: 10),
                SelectableText(
                  'Password temporanea: ${credentials.temporaryPassword}',
                ),
                const SizedBox(height: 14),
                Text(
                  'Accedi all’app studente con questa email (tutto minuscolo) e questa password. '
                  'Se il messaggio è «Email o password non corrette», verifica di aver copiato '
                  'esattamente quanto riportato qui, senza spazi in più.',
                  style: Theme.of(ctx).textTheme.bodySmall?.copyWith(
                    color: AppVisual.inkMuted,
                    height: 1.35,
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  'Copia queste credenziali e comunicale all’allievo. '
                  'La password non sarà più visibile dopo la chiusura e non viene inviata via email.',
                  style: Theme.of(ctx).textTheme.bodySmall?.copyWith(
                    color: AppVisual.inkMuted,
                    height: 1.35,
                  ),
                ),
              ],
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => copyToClipboard(),
            child: Text(isInvite ? 'Copia email' : 'Copia credenziali'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Chiudi'),
          ),
        ],
      );
    },
  );
}

String? _validateNewPracticeFields({
  required String lastName,
  required String firstName,
  required InternationalPhoneValue? phoneValue,
  required String email,
  required bool createAppAccess,
  required String accessPasswordDraft,
  required String fiscalCode,
  required DateTime? birthDate,
  required String birthPlace,
  required String birthProvince,
  required String address,
  required String city,
  required String province,
  required String cap,
  required _StudentGender? gender,
  required bool? usesGlasses,
  required bool createPracticeDossier,
  required DateTime registrationDateForRegistry,
  required bool requiresEnrollmentSelection,
  required String? enrolledCoursePath,
  required String? enrolledLicenseCategory,
}) {
  if (lastName.trim().isEmpty) {
    return 'Inserisci il cognome.';
  }
  if (firstName.trim().isEmpty) {
    return 'Inserisci il nome.';
  }
  if (gender == null) {
    return 'Seleziona il sesso.';
  }
  if (birthDate == null) {
    return 'Seleziona la data di nascita.';
  }
  if (birthPlace.trim().isEmpty) {
    return 'Inserisci il luogo di nascita.';
  }
  final birthProvinceErr = AnagraficaFieldValidation.validateBirthProvince(
    birthProvince,
  );
  if (birthProvinceErr != null) {
    return birthProvinceErr;
  }
  if (fiscalCode.trim().isEmpty) {
    return 'Inserisci il codice fiscale.';
  }
  if (!CodiceFiscale.isFormalmenteValido(fiscalCode)) {
    return 'Il codice fiscale non è formalmente valido: '
        'verifica formato (16 caratteri) e carattere di controllo.';
  }
  if (address.trim().isEmpty) {
    return 'Inserisci l’indirizzo.';
  }
  if (city.trim().isEmpty) {
    return 'Inserisci la città.';
  }
  if (province.trim().isEmpty) {
    return 'Inserisci la provincia di residenza.';
  }
  if (cap.trim().isEmpty) {
    return 'Inserisci il CAP.';
  }
  final capErr = AnagraficaFieldValidation.validateItalianCap(cap);
  if (capErr != null) {
    return capErr;
  }
  if (phoneValue == null) {
    return InternationalPhoneValidationResult.emptyMessage;
  }
  if (usesGlasses == null) {
    return 'Indica se l’allievo usa occhiali o lenti.';
  }
  if (requiresEnrollmentSelection) {
    if (enrolledCoursePath == null ||
        enrolledCoursePath.trim().isEmpty ||
        enrolledLicenseCategory == null ||
        enrolledLicenseCategory.trim().isEmpty) {
      return 'Seleziona la categoria pratica (percorso e modulo).';
    }
  }
  if (createPracticeDossier) {
    final rd = registrationDateForRegistry;
    if (rd.year < 1990 || rd.year > DateTime.now().year + 1) {
      return 'Verifica la data di iscrizione al registro.';
    }
  }
  final emailErr = AnagraficaFieldValidation.validateEmail(
    email,
    requireNonEmpty: createAppAccess,
    emptyMessage: 'Inserisci l’email per l’accesso app.',
  );
  if (emailErr != null) {
    return emailErr;
  }
  if (createAppAccess) {
    final ap = accessPasswordDraft.trim();
    if (ap.isNotEmpty && ap.length < 8) {
      return 'La password temporanea deve avere almeno 8 caratteri (oppure lascia vuoto per generarla).';
    }
  }
  return null;
}

/// Esito dialog nuova pratica: creazione riuscita oppure apertura anagrafica esistente.
class BackofficeNewPracticeResult {
  const BackofficeNewPracticeResult.created(this.outcome)
      : openExistingStudentId = null;

  const BackofficeNewPracticeResult.openExisting(this.openExistingStudentId)
      : outcome = null;

  final BackofficeNewStudentOutcome? outcome;
  final StudentId? openExistingStudentId;

  StudentId? get studentIdToOpen =>
      openExistingStudentId ?? outcome?.profile.id;
}

/// Dialog staff-safe: crea anagrafica `students` (e opzionalmente `practice_dossiers`)
/// senza Auth né sessione studente.
Future<BackofficeNewPracticeResult?> showBackofficeNewPracticeDialog(
  BuildContext context, {
  required BackofficeRepository repository,
}) async {
  return showUpdateProtectedDialog<BackofficeNewPracticeResult>(
    context: context,
    builder: (ctx) => _BackofficeNewPracticeDialogBody(repository: repository),
  );
}

/// Dialog conflitto email accesso app: messaggio chiaro, niente “email inviata”.
Future<bool> showStudentAppAccessConflictDialog(
  BuildContext context, {
  required String message,
  StudentId? openableStudentId,
  String? linkedStudentName,
}) async {
  final openLabel = linkedStudentName != null && linkedStudentName.trim().isNotEmpty
      ? 'Apri anagrafica ($linkedStudentName)'
      : 'Apri anagrafica esistente';
  final result = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Email già presente'),
      content: SingleChildScrollView(
        child: Text(
          '$message\n\nNessuna email di attivazione è stata inviata.',
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(false),
          child: const Text('Chiudi'),
        ),
        if (openableStudentId != null)
          FilledButton(
            key: const ValueKey('app-access-conflict-open-existing'),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(openLabel),
          ),
      ],
    ),
  );
  return result == true;
}

class _BackofficeNewPracticeDialogBody extends StatefulWidget {
  const _BackofficeNewPracticeDialogBody({required this.repository});

  final BackofficeRepository repository;

  @override
  State<_BackofficeNewPracticeDialogBody> createState() =>
      _BackofficeNewPracticeDialogBodyState();
}

class _BackofficeNewPracticeDialogBodyState
    extends State<_BackofficeNewPracticeDialogBody> {
  final _lastNameCtrl = TextEditingController();
  final _firstNameCtrl = TextEditingController();
  final _birthProvinceCtrl = TextEditingController();
  final _fiscalCtrl = TextEditingController();
  final _addressCtrl = TextEditingController();
  final _cityCtrl = TextEditingController();
  final _provinceCtrl = TextEditingController();
  final _capCtrl = TextEditingController();
  final _birthPlaceCtrl = TextEditingController();
  final _emailAppCtrl = TextEditingController();
  final _passwordTempCtrl = TextEditingController();
  InternationalPhoneValue? _phoneValue;

  _BackofficePracticeCategory? _categoryChip =
      _BackofficePracticeCategory.entro12Motore;
  String? _enrolledCoursePath;
  String? _enrolledLicenseCategory;
  PracticeServiceTemplate? _selectedTemplate;
  List<PracticeServiceTemplate> _templates = const [];
  bool _templatesLoading = true;
  String? _templatesLoadError;
  _StudentGender? _gender;
  bool? _usesGlasses;
  DateTime? _birthDate;
  bool _createDossier = true;
  bool _dossierCheckboxEnabled = true;
  _RegistryPracticeType _registryPracticeType =
      _RegistryPracticeType.newLicense;
  late DateTime _registrationDate;
  bool _historicalImport = false;
  late int _registryYear;
  PracticeRegistryAssignMode _registryAssignMode =
      PracticeRegistryAssignMode.automatic;
  final _manualRegistryNumberCtrl = TextEditingController();
  PracticeRegistryProgressiveParse _manualRegistryParse =
      const PracticeRegistryProgressiveParse();
  /// Coppie anno→progressivi già presenti (soft-check UI; la RPC resta autoritativa).
  final Set<String> _reservedRegistryKeys = <String>{};
  bool _reservedRegistryLoading = false;
  PracticeRegistryConfirmationStatus _registryConfirmationStatus =
      PracticeRegistryConfirmationStatus.provvisorio;
  bool _createAppAccess = false;
  StudentAppAccessDeliveryMode _appAccessDeliveryMode =
      StudentAppAccessDeliveryMode.emailInvite;
  bool _busy = false;
  bool _obscurePassword = true;
  /// Errore salvataggio/validazione visibile dentro il dialog (non solo snackbar).
  String? _formError;

  /// Dataset Comuni/Belfiore: caricato in [initState]. Finché non è disponibile
  /// (placeholder vuoto), il calcolo automatico del CF resta disabilitato.
  final ComuniRepository _comuniRepo = ComuniRepository();
  final ComuniCapRepository _comuniCapRepo = ComuniCapRepository();
  bool _comuniDatasetAvailable = false;

  /// Comune selezionato dall'autocomplete (porta con sé il codice Belfiore).
  /// `null` se l'operatore digita liberamente o sceglie un luogo non in elenco.
  ComuneCatastale? _selectedBirthComune;

  /// Comune di residenza selezionato dall'autocomplete (solo città/provincia).
  ComuneCatastale? _selectedResidenceComune;

  /// Hint sotto al CAP quando il Comune ha più CAP disponibili.
  bool _residenceMultiCapHint = false;

  /// `true` se l'ultimo CAP è stato precompilato automaticamente (unico CAP).
  bool _capAutoFilled = false;

  bool get _canCalcolaCf =>
      !_busy && _comuniDatasetAvailable && _selectedBirthComune != null;

  void _calcolaCodiceFiscale() {
    final comune = _selectedBirthComune;
    if (comune == null) return;
    if (_lastNameCtrl.text.trim().isEmpty ||
        _firstNameCtrl.text.trim().isEmpty) {
      _showCfSnack('Inserisci nome e cognome per calcolare il codice fiscale.');
      return;
    }
    if (_gender == null) {
      _showCfSnack('Seleziona il sesso per calcolare il codice fiscale.');
      return;
    }
    if (_birthDate == null) {
      _showCfSnack(
        'Seleziona la data di nascita per calcolare il codice fiscale.',
      );
      return;
    }
    try {
      final cf = CodiceFiscale.genera(
        cognome: _lastNameCtrl.text,
        nome: _firstNameCtrl.text,
        isFemmina: _gender == _StudentGender.female,
        dataNascita: _birthDate!,
        codiceCatastale: comune.codiceCatastale,
      );
      setState(() => _fiscalCtrl.text = cf);
      _showCfSnack(
        'Codice fiscale calcolato: $cf. Resta modificabile: '
        'verificalo dal documento.',
      );
    } catch (e) {
      _showCfSnack('Impossibile calcolare il codice fiscale: $e');
    }
  }

  void _showCfSnack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), behavior: SnackBarBehavior.floating),
    );
  }

  void _resetResidenceCapAssist() {
    _residenceMultiCapHint = false;
    if (_capAutoFilled) {
      _capCtrl.clear();
      _capAutoFilled = false;
    }
  }

  void _applyResidenceCapAssist(ComuneCatastale comune) {
    final caps = _comuniCapRepo.capsForBelfiore(comune.codiceCatastale);
    if (caps.length == 1) {
      _capCtrl.text = caps.first;
      _capAutoFilled = true;
      _residenceMultiCapHint = false;
    } else if (caps.length > 1) {
      if (_capAutoFilled) {
        _capCtrl.clear();
        _capAutoFilled = false;
      }
      _residenceMultiCapHint = true;
    } else {
      _resetResidenceCapAssist();
    }
  }

  /// Autocomplete Comune italiano (nascita o residenza). Fallback TextField se
  /// il dataset non è disponibile.
  Widget _buildComuneAutocompleteField({
    required TextEditingController controller,
    required ComuneCatastale? selectedComune,
    required void Function(ComuneCatastale?) onSelectedComuneChanged,
    required void Function(ComuneCatastale comune) onComuneSelected,
    required String hintWithDataset,
    required String hintWithoutDataset,
  }) {
    if (!_comuniDatasetAvailable) {
      return TextField(
        controller: controller,
        enabled: !_busy,
        textCapitalization: TextCapitalization.words,
        decoration: InputDecoration(
          hintText: hintWithoutDataset,
          border: const OutlineInputBorder(),
        ),
      );
    }
    return Autocomplete<ComuneCatastale>(
      optionsBuilder: (TextEditingValue value) => _comuniRepo.cerca(value.text),
      displayStringForOption: (c) => AnagraficaFormat.titleCase(c.nome),
      onSelected: (c) {
        setState(() {
          onSelectedComuneChanged(c);
          onComuneSelected(c);
        });
      },
      optionsViewBuilder: (context, onSelected, options) {
        return Align(
          alignment: Alignment.topLeft,
          child: Material(
            elevation: 4,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 240, maxWidth: 360),
              child: ListView.builder(
                padding: EdgeInsets.zero,
                shrinkWrap: true,
                itemCount: options.length,
                itemBuilder: (context, index) {
                  final c = options.elementAt(index);
                  return ListTile(
                    dense: true,
                    title: Text(
                      '${AnagraficaFormat.titleCase(c.nome)} (${c.provincia})',
                    ),
                    onTap: () => onSelected(c),
                  );
                },
              ),
            ),
          ),
        );
      },
      fieldViewBuilder:
          (context, fieldController, focusNode, onFieldSubmitted) {
            return TextField(
              controller: fieldController,
              focusNode: focusNode,
              enabled: !_busy,
              textCapitalization: TextCapitalization.characters,
              decoration: InputDecoration(
                hintText: hintWithDataset,
                border: const OutlineInputBorder(),
              ),
              onChanged: (v) {
                controller.text = v;
                if (selectedComune != null &&
                    selectedComune.nomeNormalizzato != v.trim().toUpperCase()) {
                  setState(() => onSelectedComuneChanged(null));
                }
              },
            );
          },
    );
  }

  bool get _enrollmentFromTemplate =>
      _selectedTemplate != null && _selectedTemplate!.definesEnrollment;

  bool get _requiresManualCategory => !_enrollmentFromTemplate;

  bool get _isD1RegistryStandby =>
      (_selectedTemplate?.isD1RegistryStandby ?? false) ||
      isD1EnrollmentPath(_enrolledCoursePath);

  bool get _isRenewalOrDuplicatePractice {
    if (_selectedTemplate?.isRenewalOrDuplicate ?? false) return true;
    if (!_createPracticeDossierForSubmit) return false;
    return _registryPracticeType == _RegistryPracticeType.renewal ||
        _registryPracticeType == _RegistryPracticeType.duplicate;
  }

  bool get _requiresEnrollmentSelection => !_isRenewalOrDuplicatePractice;

  bool get _createPracticeDossierForSubmit {
    if (_selectedTemplate?.excludesRegistry ?? false) return false;
    if (_isD1RegistryStandby) return false;
    return _createDossier;
  }

  /// Solo il conseguimento può ricevere un numero registro (auto/manuale).
  /// Rinnovo e duplicato creano il fascicolo ma NON consumano un numero.
  bool get _canAssignRegistryForSubmit =>
      _createPracticeDossierForSubmit && !_isRenewalOrDuplicatePractice;

  PracticeRegistryAssignMode get _effectiveRegistryAssignMode {
    if (!_canAssignRegistryForSubmit) {
      return PracticeRegistryAssignMode.none;
    }
    return _registryAssignMode;
  }

  void _resolveEnrollmentFromChip(_BackofficePracticeCategory category) {
    final spec = _specFor(category);
    _enrolledCoursePath = spec.pathStorage;
    _enrolledLicenseCategory = spec.licenseCategory;
  }

  void _refreshDossierControls() {
    final blocked =
        (_selectedTemplate?.excludesRegistry ?? false) || _isD1RegistryStandby;
    if (blocked) {
      _createDossier = false;
      _dossierCheckboxEnabled = false;
    } else {
      _dossierCheckboxEnabled = true;
      _createDossier = true;
    }
  }

  void _applyTemplate(PracticeServiceTemplate? template) {
    _selectedTemplate = template;
    if (template == null) {
      _categoryChip = _BackofficePracticeCategory.entro12Motore;
      _resolveEnrollmentFromChip(_categoryChip!);
      _registryPracticeType = _RegistryPracticeType.newLicense;
      _refreshDossierControls();
      return;
    }

    if (!template.excludesAutomaticRegistry) {
      _registryPracticeType =
          _registryTypeFromDb(template.practiceType) ??
          _RegistryPracticeType.newLicense;
    }

    if (template.definesEnrollment) {
      _enrolledCoursePath = template.enrolledCoursePath;
      _enrolledLicenseCategory = template.enrolledLicenseCategory;
      _categoryChip = _chipForPathAndCategory(
        template.enrolledCoursePath!,
        template.enrolledLicenseCategory!,
      );
    } else {
      _enrolledCoursePath = null;
      _enrolledLicenseCategory = null;
      _categoryChip = null;
    }

    _refreshDossierControls();
  }

  Future<void> _loadTemplates() async {
    try {
      final list = await managementRepository.listPracticeServiceTemplates(
        includeInactive: false,
      );
      if (!mounted) return;
      setState(() {
        _templates = list;
        _templatesLoading = false;
        _templatesLoadError = null;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _templatesLoading = false;
        _templatesLoadError =
            'Catalogo prestazioni non disponibile. Puoi continuare con inserimento manuale.';
      });
    }
  }

  String _categoryReferenceForNotes() {
    if (_isRenewalOrDuplicatePractice &&
        (_enrolledCoursePath == null || _enrolledCoursePath!.trim().isEmpty)) {
      return renewalDuplicatePracticePathLabel(
        template: _selectedTemplate,
        registryPracticeTypeDb: _createPracticeDossierForSubmit
            ? _registryPracticeType.dbValue
            : null,
      );
    }
    if (_enrollmentFromTemplate && _selectedTemplate != null) {
      return practiceServiceTemplateEnrollmentLabel(_selectedTemplate!);
    }
    if (_categoryChip != null) {
      return _operatorCatalogRef(_categoryChip!);
    }
    if (_enrolledCoursePath != null && _enrolledLicenseCategory != null) {
      return '$_enrolledCoursePath · $_enrolledLicenseCategory';
    }
    return 'non specificata';
  }

  @override
  void initState() {
    super.initState();
    final n = DateTime.now();
    _registrationDate = DateTime(n.year, n.month, n.day);
    _registryYear = n.year < 2025 ? 2025 : n.year;
    _manualRegistryNumberCtrl.addListener(_onManualRegistryNumberChanged);
    _resolveEnrollmentFromChip(_BackofficePracticeCategory.entro12Motore);
    _loadTemplates();
    _loadComuniDataset();
  }

  Future<void> _loadComuniDataset() async {
    await Future.wait([
      _comuniRepo.ensureLoaded(),
      _comuniCapRepo.ensureLoaded(),
    ]);
    if (!mounted) return;
    setState(() => _comuniDatasetAvailable = _comuniRepo.disponibile);
  }

  @override
  void dispose() {
    _lastNameCtrl.dispose();
    _firstNameCtrl.dispose();
    _birthProvinceCtrl.dispose();
    _fiscalCtrl.dispose();
    _addressCtrl.dispose();
    _cityCtrl.dispose();
    _provinceCtrl.dispose();
    _capCtrl.dispose();
    _birthPlaceCtrl.dispose();
    _emailAppCtrl.dispose();
    _passwordTempCtrl.dispose();
    _manualRegistryNumberCtrl.removeListener(_onManualRegistryNumberChanged);
    _manualRegistryNumberCtrl.dispose();
    super.dispose();
  }

  String _registryReserveKey(int year, int number) => '$year/$number';

  bool _isRegistryNumberReserved(int year, int number) =>
      _reservedRegistryKeys.contains(_registryReserveKey(year, number));

  PracticeRegistryProgressiveParse _parseManualRegistryInput() =>
      parsePracticeRegistryProgressiveInput(
        _manualRegistryNumberCtrl.text,
        selectedYear: _registryYear,
      );

  String? _manualRegistryInlineError() {
    final parsed = _manualRegistryParse;
    if (parsed.errorMessage != null) return parsed.errorMessage;
    final n = parsed.number;
    if (n == null) return null;
    if (_isRegistryNumberReserved(_registryYear, n)) {
      return 'Il numero ${formatPracticeRegistryCode(year: _registryYear, number: n)} '
          'risulta già utilizzato o riservato per l’anno $_registryYear.';
    }
    return null;
  }

  void _onManualRegistryNumberChanged() {
    final parsed = _parseManualRegistryInput();
    final normalized = parsed.normalizedProgressiveText;
    if (normalized != null &&
        normalized != _manualRegistryNumberCtrl.text.trim()) {
      _manualRegistryNumberCtrl.value = TextEditingValue(
        text: normalized,
        selection: TextSelection.collapsed(offset: normalized.length),
      );
      return;
    }
    if (!mounted) return;
    setState(() => _manualRegistryParse = parsed);
  }

  void _refreshManualRegistryParse() {
    setState(() => _manualRegistryParse = _parseManualRegistryInput());
  }

  Future<void> _ensureReservedRegistryNumbersLoaded() async {
    if (_reservedRegistryKeys.isNotEmpty || _reservedRegistryLoading) return;
    _reservedRegistryLoading = true;
    try {
      final items = await widget.repository.listPracticeDossiers();
      if (!mounted) return;
      final keys = <String>{};
      for (final item in items) {
        final y = item.registryYear;
        final n = item.registryNumber;
        if (y != null && n != null) {
          keys.add(_registryReserveKey(y, n));
        }
      }
      setState(() {
        _reservedRegistryKeys
          ..clear()
          ..addAll(keys);
      });
    } catch (e, st) {
      debugPrint('Nuova pratica: soft-check registri non disponibile: $e\n$st');
    } finally {
      _reservedRegistryLoading = false;
    }
  }

  Future<void> _pickBirthDate() async {
    final now = DateTime.now();
    final d = await showDatePicker(
      context: context,
      initialDate: _birthDate ?? DateTime(now.year - 25, now.month, now.day),
      firstDate: DateTime(1920),
      lastDate: now,
    );
    if (!mounted) return;
    if (d != null) {
      setState(() => _birthDate = d);
    }
  }

  Future<void> _pickRegistrationDate() async {
    final now = DateTime.now();
    final d = await showDatePicker(
      context: context,
      initialDate: _registrationDate,
      firstDate: DateTime(2000),
      lastDate: DateTime(now.year + 1, 12, 31),
    );
    if (!mounted) return;
    if (d != null) {
      setState(() => _registrationDate = DateTime(d.year, d.month, d.day));
    }
  }

  void _setFormError(String message) {
    if (!mounted) return;
    setState(() => _formError = message);
  }

  void _clearFormError() {
    if (_formError == null) return;
    setState(() => _formError = null);
  }

  Future<void> _submit() async {
    final err = _validateNewPracticeFields(
      lastName: _lastNameCtrl.text,
      firstName: _firstNameCtrl.text,
      phoneValue: _phoneValue,
      email: _emailAppCtrl.text,
      createAppAccess: _createAppAccess,
      accessPasswordDraft: _passwordTempCtrl.text,
      fiscalCode: _fiscalCtrl.text,
      birthDate: _birthDate,
      birthPlace: _birthPlaceCtrl.text,
      birthProvince: _birthProvinceCtrl.text,
      address: _addressCtrl.text,
      city: _cityCtrl.text,
      province: _provinceCtrl.text,
      cap: _capCtrl.text,
      gender: _gender,
      usesGlasses: _usesGlasses,
      createPracticeDossier: _createPracticeDossierForSubmit,
      registrationDateForRegistry: _registrationDate,
      requiresEnrollmentSelection: _requiresEnrollmentSelection,
      enrolledCoursePath: _enrolledCoursePath,
      enrolledLicenseCategory: _enrolledLicenseCategory,
    );
    if (err != null) {
      _setFormError(err);
      return;
    }
    final emailDraft = _emailAppCtrl.text.trim().toLowerCase();
    if (emailDraft.isNotEmpty && emailDraft.contains('@')) {
      try {
        // Sempre: blocca anagrafica duplicata (anche senza «Crea accesso app»).
        final existing = await runUpdateProtectedMutation(
          () => widget.repository.findStudentProfileByEmail(emailDraft),
        );
        if (!mounted) return;
        if (existing != null) {
          final open = await showStudentAppAccessConflictDialog(
            context,
            message:
                'Esiste già un allievo con questa email '
                '(${existing.firstName} ${existing.lastName}). '
                'Apri quella anagrafica invece di crearne una nuova.',
            openableStudentId: existing.id,
            linkedStudentName:
                '${existing.firstName} ${existing.lastName}'.trim(),
          );
          if (!mounted) return;
          if (open) {
            Navigator.of(context).pop(
              BackofficeNewPracticeResult.openExisting(existing.id),
            );
            return;
          }
          _setFormError(StudentEmailWriteError.userMessage);
          return;
        }
        if (_createAppAccess) {
          final pre = await runUpdateProtectedMutation(
            () => widget.repository.precheckStudentAppAccessEmail(
              email: emailDraft,
            ),
          );
          if (!mounted) return;
          if (!pre.available) {
            final open = await showStudentAppAccessConflictDialog(
              context,
              message: pre.message ??
                  'Questa email non è disponibile per un nuovo accesso app.',
              openableStudentId: pre.openableStudentId,
              linkedStudentName: pre.linkedStudentName,
            );
            if (!mounted) return;
            if (open && pre.openableStudentId != null) {
              Navigator.of(context).pop(
                BackofficeNewPracticeResult.openExisting(pre.openableStudentId!),
              );
              return;
            }
            _setFormError(
              pre.message ??
                  'Email già presente: nessun accesso creato e nessuna email inviata.',
            );
            return;
          }
        }
      } catch (e) {
        if (!mounted) return;
        final detail = e is StateError
            ? e.message.trim()
            : e is ArgumentError
            ? (e.message?.toString().trim() ?? '')
            : '';
        _setFormError(
          detail.isEmpty
              ? 'Impossibile verificare l’email. Riprova.'
              : detail,
        );
        return;
      }
    }

    if (_canAssignRegistryForSubmit &&
        _effectiveRegistryAssignMode == PracticeRegistryAssignMode.manual) {
      final parsed = _parseManualRegistryInput();
      setState(() => _manualRegistryParse = parsed);
      final inline = _manualRegistryInlineError();
      if (!parsed.isValid || inline != null) {
        _setFormError(
          inline ??
              'Inserisci un progressivo valido (1–99999). '
              'Il gestionale compone automaticamente anno e zeri.',
        );
        return;
      }
    }

    setState(() {
      _busy = true;
      _formError = null;
    });
    try {
      final submitResult = await runUpdateProtectedMutation(() async {
        final pathRaw = _enrolledCoursePath?.trim();
        final licenseRaw = _enrolledLicenseCategory?.trim();
        final path = _requiresEnrollmentSelection
            ? pathRaw
            : (pathRaw != null && pathRaw.isNotEmpty ? pathRaw : null);
        final licenseCat = _requiresEnrollmentSelection
            ? licenseRaw
            : (licenseRaw != null && licenseRaw.isNotEmpty ? licenseRaw : null);
        final birthProvince = _birthProvinceCtrl.text.trim().toUpperCase();
        final phone = _phoneValue!;
        final cap = _capCtrl.text.replaceAll(RegExp(r'\s'), '');
        final templateNotes = composeNewPracticeTemplateNotes(
          _selectedTemplate,
        );
        final mergedNotes = _composeInternalNotes(
          operatorNotes: templateNotes,
          usesGlasses: _usesGlasses!,
          categoryReference: _categoryReferenceForNotes(),
          birthProvince: birthProvince,
        );
        final outcome = await widget.repository.createBackofficeStudent(
          firstName: AnagraficaFormat.titleCase(_firstNameCtrl.text),
          lastName: AnagraficaFormat.titleCase(_lastNameCtrl.text),
          phone: phone.e164,
          phoneCountryIso2: phone.countryIso2,
          email: _emailAppCtrl.text.trim().isEmpty
              ? null
              : _emailAppCtrl.text.trim().toLowerCase(),
          fiscalCode: CodiceFiscale.normalizza(_fiscalCtrl.text),
          birthDate: _birthDate,
          birthPlace: AnagraficaFormat.titleCase(_birthPlaceCtrl.text),
          gender: _gender == _StudentGender.male ? 'Maschio' : 'Femmina',
          address: AnagraficaFormat.titleCase(_addressCtrl.text),
          city: AnagraficaFormat.titleCase(_cityCtrl.text),
          province: _provinceCtrl.text.trim().toUpperCase(),
          cap: cap,
          enrolledCoursePath: path,
          enrolledLicenseCategory: licenseCat,
          notes: mergedNotes,
          createPracticeDossier: _createPracticeDossierForSubmit,
          practiceType: _createPracticeDossierForSubmit
              ? _registryPracticeType.dbValue
              : null,
          registrationDate: _createPracticeDossierForSubmit
              ? _registrationDate
              : null,
          assignRegistryNumber:
              _effectiveRegistryAssignMode != PracticeRegistryAssignMode.none,
          registryAssignMode: _canAssignRegistryForSubmit
              ? _effectiveRegistryAssignMode
              : PracticeRegistryAssignMode.none,
          registryYear: _canAssignRegistryForSubmit ? _registryYear : null,
          manualRegistryNumber:
              _effectiveRegistryAssignMode == PracticeRegistryAssignMode.manual
              ? _parseManualRegistryInput().number
              : null,
          registryAssignReason: _historicalImport
              ? 'Inserimento pratica storica $_registryYear'
              : (_effectiveRegistryAssignMode ==
                        PracticeRegistryAssignMode.manual
                    ? 'Assegnazione manuale registro $_registryYear'
                    : null),
          registryConfirmationStatus: _canAssignRegistryForSubmit
              ? _registryConfirmationStatus
              : null,
          isHistoricalImport: _historicalImport,
        );

        final feeCents = _historicalImport
            ? 0
            : (_selectedTemplate?.defaultRegistrationFeeCents ?? 0);
        var feeSetOk = false;
        if (feeCents > 0) {
          try {
            await widget.repository.setStudentRegistrationFeeCents(
              studentId: outcome.profile.id,
              registrationFeeCents: feeCents,
            );
            feeSetOk = true;
          } catch (e) {
            final detail = e is StateError
                ? e.message.trim()
                : e is ArgumentError
                ? (e.message?.toString().trim() ?? '')
                : '';
            if (mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(
                    detail.isEmpty
                        ? 'La pratica è stata creata, ma la quota iscrizione non '
                              'è stata impostata. Puoi impostarla dalla Scheda 360.'
                        : 'La pratica è stata creata, ma la quota iscrizione non '
                              'è stata impostata. Puoi impostarla dalla Scheda 360.\n\n'
                              '$detail',
                  ),
                  behavior: SnackBarBehavior.floating,
                ),
              );
            }
          }
        }

        if (_createAppAccess) {
          try {
            final String? temporaryPassword;
            if (_appAccessDeliveryMode ==
                StudentAppAccessDeliveryMode.temporaryPassword) {
              final draft = _passwordTempCtrl.text.trim();
              temporaryPassword = draft.length >= 8
                  ? draft
                  : generateReadableAppAccessPassword();
            } else {
              temporaryPassword = null;
            }
            final creds = await widget.repository.createStudentAppAccess(
              studentId: outcome.profile.id,
              email: _emailAppCtrl.text.trim(),
              deliveryMode: _appAccessDeliveryMode,
              temporaryPassword: temporaryPassword,
            );
            if (mounted) {
              await showAppAccessCredentialsDialog(context, creds);
            }
          } catch (e) {
            final conflict =
                e is StudentAppAccessConflictException ? e : null;
            final detail = conflict != null
                ? conflict.message.trim()
                : e is StateError
                ? e.message.trim()
                : e is ArgumentError
                ? (e.message?.toString().trim() ?? '')
                : '';
            final inviteMayHaveBeenSent = conflict != null &&
                (conflict.emailSent ||
                    conflict.code ==
                        StudentAppAccessConflictCode.linkFailedAfterInvite);
            if (mounted) {
              final base = inviteMayHaveBeenSent
                  ? 'La pratica è stata salvata. L’invito email potrebbe essere '
                      'già partito, ma il collegamento anagrafica non è completo. '
                      'Non ripetere subito né cancellare l’utente Auth: verifica '
                      'manualmente prima di consegnare le credenziali.'
                  : 'La pratica è stata salvata, ma l’accesso app non è '
                      'stato creato e nessuna email di attivazione risulta '
                      'inviata. Verifica il caso prima di consegnare '
                      'le credenziali all’allievo.';
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(
                    detail.isEmpty ? base : '$base\n\n$detail',
                  ),
                  behavior: SnackBarBehavior.floating,
                ),
              );
            }
          }
        }
        return (outcome: outcome, feeSetOk: feeSetOk, feeCents: feeCents);
      });
      final outcome = submitResult.outcome;
      final feeSetOk = submitResult.feeSetOk;
      final feeCents = submitResult.feeCents;

      if (mounted &&
          _createPracticeDossierForSubmit &&
          outcome.assignedRegistryCode != null) {
        final feePart = feeSetOk
            ? ' Quota iscrizione: ${BackofficeFormatters.moneyEur(feeCents)}.'
            : '';
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Pratica creata. Numero registro: ${outcome.assignedRegistryCode}.$feePart',
            ),
            behavior: SnackBarBehavior.floating,
          ),
        );
      } else if (mounted &&
          _createPracticeDossierForSubmit &&
          outcome.registryAssignmentNote != null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Pratica creata, ma l’assegnazione del numero registro non è andata a buon fine. '
              'Potrai riprovare dalla scheda allievo.\n\n'
              '${outcome.registryAssignmentNote}',
            ),
            behavior: SnackBarBehavior.floating,
          ),
        );
      } else if (mounted &&
          _createPracticeDossierForSubmit &&
          _effectiveRegistryAssignMode == PracticeRegistryAssignMode.none) {
        final feePart = feeSetOk
            ? ' Quota iscrizione: ${BackofficeFormatters.moneyEur(feeCents)}.'
            : '';
        final why = _isRenewalOrDuplicatePractice
            ? 'rinnovo/duplicato'
            : 'numero non assegnato';
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Fascicolo creato senza numero di registro ($why).$feePart',
            ),
            behavior: SnackBarBehavior.floating,
          ),
        );
      } else if (mounted && feeSetOk) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Pratica creata. Quota iscrizione impostata: '
              '${BackofficeFormatters.moneyEur(feeCents)}.',
            ),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }

      if (mounted) {
        Navigator.of(context).pop(BackofficeNewPracticeResult.created(outcome));
      }
    } catch (e, st) {
      debugPrint('Nuova pratica submit error: $e\n$st');
      final raw = e is StateError ? e.message : e.toString();
      final isRegistryConflict = raw.contains('registry_number_already_assigned') ||
          raw.contains('registry_number_blocked_by_ledger');
      if (mounted &&
          isRegistryConflict &&
          _effectiveRegistryAssignMode == PracticeRegistryAssignMode.manual) {
        final n = _parseManualRegistryInput().number;
        if (n != null) {
          _reservedRegistryKeys.add(_registryReserveKey(_registryYear, n));
        }
        setState(() => _manualRegistryParse = _parseManualRegistryInput());
      }
      final msg =
          friendlyStudentWriteError(e) ??
          (isRegistryConflict
              ? (_manualRegistryInlineError() ??
                  'Numero registro già utilizzato o riservato per l’anno selezionato.')
              : (e is ArgumentError
                    ? (e.message?.toString() ?? 'Dati non validi.')
                    : (e is StateError
                          ? e.message
                          : 'Operazione non riuscita. Controlla i campi e riprova.')));
      if (mounted) {
        setState(() {
          _busy = false;
          _formError = msg;
        });
      }
    } finally {
      if (mounted && _busy) {
        setState(() => _busy = false);
      }
    }
  }

  Widget _sectionTitle(String title) {
    return Padding(
      padding: const EdgeInsets.only(top: 6, bottom: 8),
      child: Text(
        title,
        style: Theme.of(context).textTheme.titleSmall?.copyWith(
          color: AppVisual.logoBlueDeep,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.2,
        ),
      ),
    );
  }

  Widget _labeledField(String label, {required Widget child}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: Theme.of(context).textTheme.labelLarge?.copyWith(
            fontWeight: FontWeight.w700,
            color: AppVisual.ink,
          ),
        ),
        const SizedBox(height: 6),
        child,
      ],
    );
  }

  Widget _choiceSegment<T>({
    required T value,
    required T? selectedValue,
    required String label,
    required ValueChanged<T> onSelect,
  }) {
    final selected = selectedValue == value;
    return FilterChip(
      label: Text(label),
      selected: selected,
      showCheckmark: false,
      onSelected: _busy
          ? null
          : (nowSelected) {
              if (nowSelected) {
                onSelect(value);
              }
            },
      selectedColor: AppVisual.logoBlue.withValues(alpha: 0.2),
      checkmarkColor: AppVisual.logoBlue,
      labelStyle: TextStyle(
        color: selected ? AppVisual.logoBlue : AppVisual.ink,
        fontWeight: selected ? FontWeight.w800 : FontWeight.w500,
      ),
      side: BorderSide(color: selected ? AppVisual.logoBlue : AppVisual.border),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Row(
        children: [
          Icon(
            Icons.person_add_alt_1_rounded,
            color: AppVisual.logoBlue,
            size: 26,
          ),
          const SizedBox(width: 10),
          const Expanded(
            child: Text(
              'Nuova pratica',
              style: TextStyle(fontWeight: FontWeight.w800),
            ),
          ),
        ],
      ),
      content: SizedBox(
        width: (MediaQuery.sizeOf(context).width - 48).clamp(280.0, 480.0),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * 0.72,
          ),
          child: SingleChildScrollView(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Scheda pratica segreteria. Per l’accesso app è disponibile l’opzione '
                '«Crea accesso app» (Edge Function server, senza signUp da questo client).',
                style: Theme.of(
                  context,
                ).textTheme.bodySmall?.copyWith(color: AppVisual.inkMuted),
              ),
              if (_formError != null) ...[
                const SizedBox(height: 10),
                Material(
                  key: const ValueKey('new-practice-form-error'),
                  color: Theme.of(context).colorScheme.errorContainer,
                  borderRadius: BorderRadius.circular(8),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(12, 10, 4, 10),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(
                          Icons.error_outline_rounded,
                          color: Theme.of(context).colorScheme.error,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            _formError!,
                            style: Theme.of(context).textTheme.bodyMedium
                                ?.copyWith(
                                  color: Theme.of(
                                    context,
                                  ).colorScheme.onErrorContainer,
                                  height: 1.35,
                                ),
                          ),
                        ),
                        IconButton(
                          tooltip: 'Chiudi messaggio',
                          onPressed: _busy ? null : _clearFormError,
                          icon: const Icon(Icons.close_rounded, size: 20),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
              _sectionTitle('Anagrafica'),
              _labeledField(
                'Cognome *',
                child: TextField(
                  controller: _lastNameCtrl,
                  enabled: !_busy,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(
                    hintText: 'Cognome',
                    border: OutlineInputBorder(),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              _labeledField(
                'Nome *',
                child: TextField(
                  controller: _firstNameCtrl,
                  enabled: !_busy,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(
                    hintText: 'Nome',
                    border: OutlineInputBorder(),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              _labeledField(
                'Sesso *',
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    _choiceSegment<_StudentGender>(
                      value: _StudentGender.male,
                      selectedValue: _gender,
                      label: 'Maschio',
                      onSelect: (v) => setState(() => _gender = v),
                    ),
                    _choiceSegment<_StudentGender>(
                      value: _StudentGender.female,
                      selectedValue: _gender,
                      label: 'Femmina',
                      onSelect: (v) => setState(() => _gender = v),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              _labeledField(
                'Data di nascita *',
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    onPressed: _busy ? null : _pickBirthDate,
                    icon: const Icon(Icons.calendar_month_rounded, size: 20),
                    label: Text(
                      _birthDate == null
                          ? 'Seleziona data'
                          : '${_birthDate!.day.toString().padLeft(2, '0')}/'
                                '${_birthDate!.month.toString().padLeft(2, '0')}/'
                                '${_birthDate!.year}',
                    ),
                    style: TextButton.styleFrom(
                      foregroundColor: AppVisual.logoBlue,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              _labeledField(
                'Luogo di nascita *',
                child: _buildComuneAutocompleteField(
                  controller: _birthPlaceCtrl,
                  selectedComune: _selectedBirthComune,
                  onSelectedComuneChanged: (c) => _selectedBirthComune = c,
                  onComuneSelected: (c) {
                    _birthPlaceCtrl.text = AnagraficaFormat.titleCase(c.nome);
                    _birthProvinceCtrl.text = c.provincia;
                  },
                  hintWithDataset: 'Cerca il Comune italiano',
                  hintWithoutDataset: 'Comune o stato estero',
                ),
              ),
              const SizedBox(height: 12),
              _labeledField(
                'Provincia di nascita *',
                child: TextField(
                  controller: _birthProvinceCtrl,
                  enabled: !_busy,
                  textCapitalization: TextCapitalization.characters,
                  maxLength: 2,
                  inputFormatters: [
                    FilteringTextInputFormatter.allow(RegExp(r'[A-Za-z]')),
                    TextInputFormatter.withFunction((oldValue, newValue) {
                      return newValue.copyWith(
                        text: newValue.text.toUpperCase(),
                        selection: newValue.selection,
                        composing: TextRange.empty,
                      );
                    }),
                  ],
                  decoration: const InputDecoration(
                    hintText: 'Sigla provincia',
                    border: OutlineInputBorder(),
                    counterText: '',
                  ),
                ),
              ),
              const SizedBox(height: 12),
              _labeledField(
                'Codice fiscale *',
                child: TextField(
                  controller: _fiscalCtrl,
                  enabled: !_busy,
                  textCapitalization: TextCapitalization.characters,
                  inputFormatters: [
                    TextInputFormatter.withFunction((oldValue, newValue) {
                      return newValue.copyWith(
                        text: newValue.text.toUpperCase().replaceAll(
                          RegExp(r'\s'),
                          '',
                        ),
                        selection: newValue.selection,
                        composing: TextRange.empty,
                      );
                    }),
                  ],
                  decoration: const InputDecoration(
                    hintText: 'Codice fiscale',
                    border: OutlineInputBorder(),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerLeft,
                child: Tooltip(
                  message: !_comuniDatasetAvailable
                      ? 'Dataset Comuni non disponibile: inserisci il CF a mano.'
                      : _selectedBirthComune == null
                      ? 'Seleziona prima il Comune di nascita dall’elenco.'
                      : 'Calcola il codice fiscale dai dati anagrafici.',
                  child: OutlinedButton.icon(
                    onPressed: _canCalcolaCf ? _calcolaCodiceFiscale : null,
                    icon: const Icon(Icons.calculate_outlined, size: 18),
                    label: const Text('Calcola CF'),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  _comuniDatasetAvailable
                      ? 'Il codice fiscale resta sempre modificabile: verificalo '
                            'dal documento dell’allievo.'
                      : 'Calcolo automatico non disponibile (dataset Comuni '
                            'ufficiale non ancora caricato). Inserisci il codice '
                            'fiscale manualmente, verificandolo dal documento.',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: AppVisual.inkMuted.withValues(alpha: 0.78),
                    height: 1.35,
                  ),
                ),
              ),
              _sectionTitle('Residenza'),
              _labeledField(
                'Indirizzo *',
                child: TextField(
                  controller: _addressCtrl,
                  enabled: !_busy,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: const InputDecoration(
                    hintText: 'Via e numero civico',
                    border: OutlineInputBorder(),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    flex: 2,
                    child: _labeledField(
                      'Città *',
                      child: _buildComuneAutocompleteField(
                        controller: _cityCtrl,
                        selectedComune: _selectedResidenceComune,
                        onSelectedComuneChanged: (c) {
                          _selectedResidenceComune = c;
                          if (c == null) _resetResidenceCapAssist();
                        },
                        onComuneSelected: (c) {
                          _cityCtrl.text = AnagraficaFormat.titleCase(c.nome);
                          _provinceCtrl.text = c.provincia;
                          _applyResidenceCapAssist(c);
                        },
                        hintWithDataset: 'Cerca il Comune italiano',
                        hintWithoutDataset: 'Città',
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _labeledField(
                      'Provincia *',
                      child: TextField(
                        controller: _provinceCtrl,
                        enabled: !_busy,
                        textCapitalization: TextCapitalization.characters,
                        maxLength: 2,
                        inputFormatters: [
                          FilteringTextInputFormatter.allow(
                            RegExp(r'[A-Za-z]'),
                          ),
                          TextInputFormatter.withFunction((oldValue, newValue) {
                            return newValue.copyWith(
                              text: newValue.text.toUpperCase(),
                              selection: newValue.selection,
                              composing: TextRange.empty,
                            );
                          }),
                        ],
                        decoration: const InputDecoration(
                          hintText: 'Prov.',
                          border: OutlineInputBorder(),
                          counterText: '',
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _labeledField(
                      'CAP *',
                      child: TextField(
                        controller: _capCtrl,
                        enabled: !_busy,
                        keyboardType: TextInputType.number,
                        maxLength: 5,
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly,
                        ],
                        onChanged: (_) {
                          if (_capAutoFilled) {
                            setState(() => _capAutoFilled = false);
                          }
                        },
                        decoration: const InputDecoration(
                          hintText: 'CAP',
                          border: OutlineInputBorder(),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              if (_residenceMultiCapHint) ...[
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    'Questo Comune ha più CAP: verifica il CAP in base '
                    'all\'indirizzo.',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: AppVisual.inkMuted.withValues(alpha: 0.85),
                      height: 1.35,
                    ),
                  ),
                ),
              ],
              _sectionTitle('Pratica'),
              if (_templatesLoadError != null) ...[
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(10),
                  margin: const EdgeInsets.only(bottom: 10),
                  decoration: BoxDecoration(
                    color: Colors.orange.shade50,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: Colors.orange.shade200),
                  ),
                  child: Text(
                    _templatesLoadError!,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: AppVisual.inkMuted,
                      height: 1.35,
                    ),
                  ),
                ),
              ],
              _labeledField(
                'Prestazione preimpostata',
                child: _templatesLoading
                    ? const Padding(
                        padding: EdgeInsets.symmetric(vertical: 8),
                        child: LinearProgressIndicator(
                          color: AppVisual.logoBlue,
                          minHeight: 2,
                        ),
                      )
                    : DropdownButtonFormField<String?>(
                        key: ValueKey(
                          'practice-template-${_selectedTemplate?.id}',
                        ),
                        initialValue: _selectedTemplate?.id,
                        isExpanded: true,
                        decoration: const InputDecoration(
                          border: OutlineInputBorder(),
                          hintText: 'Inserimento manuale',
                        ),
                        items: [
                          const DropdownMenuItem<String?>(
                            value: null,
                            child: Text('Inserimento manuale'),
                          ),
                          ..._templates.map(
                            (t) => DropdownMenuItem<String?>(
                              value: t.id,
                              child: Text(t.title),
                            ),
                          ),
                        ],
                        onChanged: _busy
                            ? null
                            : (id) {
                                setState(() {
                                  if (id == null) {
                                    _applyTemplate(null);
                                  } else {
                                    _applyTemplate(
                                      _templates.firstWhere((t) => t.id == id),
                                    );
                                  }
                                });
                              },
                      ),
              ),
              if (_selectedTemplate != null) ...[
                const SizedBox(height: 10),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppVisual.ivoryDeep,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: AppVisual.border),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _selectedTemplate!.title,
                        style: Theme.of(context).textTheme.labelLarge?.copyWith(
                          fontWeight: FontWeight.w800,
                          color: AppVisual.logoBlueDeep,
                        ),
                      ),
                      if (_selectedTemplate!.description?.trim().isNotEmpty ??
                          false) ...[
                        const SizedBox(height: 6),
                        Text(
                          _selectedTemplate!.description!.trim(),
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(
                                color: AppVisual.inkMuted,
                                height: 1.35,
                              ),
                        ),
                      ],
                      const SizedBox(height: 8),
                      Text(
                        'Quota totale attesa: '
                        '${BackofficeFormatters.moneyEur(_selectedTemplate!.defaultRegistrationFeeCents)}',
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      if (_selectedTemplate!.suggestedDepositCents > 0) ...[
                        const SizedBox(height: 4),
                        Text(
                          'Acconto consigliato (informativo): '
                          '${BackofficeFormatters.moneyEur(_selectedTemplate!.suggestedDepositCents)}',
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(color: AppVisual.inkMuted),
                        ),
                      ],
                      if (_enrollmentFromTemplate) ...[
                        const SizedBox(height: 4),
                        Text(
                          'Percorso: ${practiceServiceTemplateEnrollmentLabel(_selectedTemplate!)}',
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(color: AppVisual.inkMuted),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 12),
              _labeledField(
                'Cellulare *',
                child: InternationalPhoneField(
                  enabled: !_busy,
                  requiredField: true,
                  onValidChanged: (value) => _phoneValue = value,
                ),
              ),
              const SizedBox(height: 12),
              if (_enrollmentFromTemplate) ...[
                _labeledField(
                  'Percorso / categoria *',
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: AppVisual.ivoryDeep,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: AppVisual.border),
                    ),
                    child: Text(
                      practiceServiceTemplateEnrollmentLabel(
                        _selectedTemplate!,
                      ),
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              ] else if (_isRenewalOrDuplicatePractice) ...[
                _labeledField(
                  'Percorso patente',
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: AppVisual.ivoryDeep,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: AppVisual.border),
                    ),
                    child: Text(
                      renewalDuplicatePracticePathLabel(
                        template: _selectedTemplate,
                        registryPracticeTypeDb: _createPracticeDossierForSubmit
                            ? _registryPracticeType.dbValue
                            : null,
                      ),
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              ] else ...[
                _labeledField(
                  'Categoria pratica *',
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      Tooltip(
                        message: 'entro_12_miglia_motore',
                        child: _choiceSegment<_BackofficePracticeCategory>(
                          value: _BackofficePracticeCategory.entro12Motore,
                          selectedValue: _categoryChip,
                          label: 'Entro le 12 miglia motore',
                          onSelect: (v) => setState(() {
                            _categoryChip = v;
                            _resolveEnrollmentFromChip(v);
                            _refreshDossierControls();
                          }),
                        ),
                      ),
                      Tooltip(
                        message: 'd1',
                        child: _choiceSegment<_BackofficePracticeCategory>(
                          value: _BackofficePracticeCategory.d1,
                          selectedValue: _categoryChip,
                          label: 'D1',
                          onSelect: (v) => setState(() {
                            _categoryChip = v;
                            _resolveEnrollmentFromChip(v);
                            _refreshDossierControls();
                          }),
                        ),
                      ),
                      Tooltip(
                        message: 'oltre_12_miglia_vela_motore',
                        child: _choiceSegment<_BackofficePracticeCategory>(
                          value: _BackofficePracticeCategory.oltre12VelaMotore,
                          selectedValue: _categoryChip,
                          label: 'Oltre 12 miglia vela e motore',
                          onSelect: (v) => setState(() {
                            _categoryChip = v;
                            _resolveEnrollmentFromChip(v);
                            _refreshDossierControls();
                          }),
                        ),
                      ),
                    ],
                  ),
                ),
                if (_requiresManualCategory && _categoryChip == null) ...[
                  const SizedBox(height: 6),
                  Text(
                    'Seleziona il percorso per proseguire.',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: Colors.orange.shade800,
                    ),
                  ),
                ],
              ],
              const SizedBox(height: 10),
              _labeledField(
                'Occhiali / lenti *',
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    _choiceSegment<bool>(
                      value: false,
                      selectedValue: _usesGlasses,
                      label: 'No',
                      onSelect: (v) => setState(() => _usesGlasses = v),
                    ),
                    _choiceSegment<bool>(
                      value: true,
                      selectedValue: _usesGlasses,
                      label: 'Sì',
                      onSelect: (v) => setState(() => _usesGlasses = v),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              if (_isD1RegistryStandby &&
                  !(_selectedTemplate?.excludesRegistry ?? false)) ...[
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  margin: const EdgeInsets.only(bottom: 8),
                  decoration: BoxDecoration(
                    color: Colors.amber.shade50,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: Colors.amber.shade200),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        Icons.info_outline_rounded,
                        size: 20,
                        color: Colors.amber.shade900,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Registro D1 in stand-by: per questa prestazione non '
                          'viene generato automaticamente il numero di registro.',
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(
                                color: AppVisual.inkMuted,
                                height: 1.35,
                              ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              if (_selectedTemplate?.excludesRegistry ?? false) ...[
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  margin: const EdgeInsets.only(bottom: 8),
                  decoration: BoxDecoration(
                    color: Colors.blue.shade50,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: Colors.blue.shade100),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        Icons.info_outline_rounded,
                        size: 20,
                        color: AppVisual.logoBlue,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Questa prestazione non genera dossier pratica né numero '
                          'registro. L’anagrafica verrà creata senza iscrizione al registro.',
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(
                                color: AppVisual.inkMuted,
                                height: 1.35,
                              ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              Theme(
                data: Theme.of(context).copyWith(
                  colorScheme: Theme.of(
                    context,
                  ).colorScheme.copyWith(primary: AppVisual.logoBlue),
                ),
                child: CheckboxListTile(
                  value: _createDossier,
                  onChanged: _busy || !_dossierCheckboxEnabled
                      ? null
                      : (v) => setState(() => _createDossier = v ?? true),
                  title: const Text('Crea dossier pratica'),
                  subtitle: !_dossierCheckboxEnabled
                      ? Text(
                          _isD1RegistryStandby
                              ? 'Registro D1 in stand-by — numerazione non automatica.'
                              : 'Non disponibile per questa prestazione.',
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(color: AppVisual.inkMuted),
                        )
                      : null,
                  controlAffinity: ListTileControlAffinity.leading,
                  contentPadding: EdgeInsets.zero,
                ),
              ),
              if (_createDossier) ...[
                _sectionTitle('Registro pratica'),
                _labeledField(
                  'Tipo pratica *',
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      _choiceSegment<_RegistryPracticeType>(
                        value: _RegistryPracticeType.newLicense,
                        selectedValue: _registryPracticeType,
                        label: 'Conseguimento patente',
                        onSelect: (v) =>
                            setState(() => _registryPracticeType = v),
                      ),
                      _choiceSegment<_RegistryPracticeType>(
                        value: _RegistryPracticeType.renewal,
                        selectedValue: _registryPracticeType,
                        label: 'Rinnovo patente',
                        onSelect: (v) =>
                            setState(() => _registryPracticeType = v),
                      ),
                      _choiceSegment<_RegistryPracticeType>(
                        value: _RegistryPracticeType.duplicate,
                        selectedValue: _registryPracticeType,
                        label: 'Duplicato patente',
                        onSelect: (v) =>
                            setState(() => _registryPracticeType = v),
                      ),
                    ],
                  ),
                ),
                if (_isRenewalOrDuplicatePractice) ...[
                  const SizedBox(height: 8),
                  Text(
                    'Rinnovo/duplicato: il fascicolo viene creato ma non viene '
                    'assegnato alcun numero di registro.',
                    style: Theme.of(
                      context,
                    ).textTheme.bodySmall?.copyWith(color: AppVisual.inkMuted),
                  ),
                ],
                const SizedBox(height: 12),
                _labeledField(
                  'Data effettiva iscrizione/pratica *',
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      onPressed: _busy ? null : _pickRegistrationDate,
                      icon: const Icon(Icons.calendar_month_rounded, size: 20),
                      label: Text(
                        '${_registrationDate.day.toString().padLeft(2, '0')}/'
                        '${_registrationDate.month.toString().padLeft(2, '0')}/'
                        '${_registrationDate.year}',
                      ),
                      style: TextButton.styleFrom(
                        foregroundColor: AppVisual.logoBlue,
                      ),
                    ),
                  ),
                ),
                if (!_isRenewalOrDuplicatePractice) ...[
                  const SizedBox(height: 8),
                  CheckboxListTile(
                    value: _historicalImport,
                    onChanged: _busy
                        ? null
                        : (v) {
                            setState(() {
                              _historicalImport = v ?? false;
                              if (_historicalImport) {
                                _registryAssignMode =
                                    PracticeRegistryAssignMode.manual;
                                _createAppAccess = false;
                              }
                            });
                            if (_historicalImport) {
                              _ensureReservedRegistryNumbersLoaded();
                              _refreshManualRegistryParse();
                            }
                          },
                    title: const Text('Inserisci pratica storica'),
                    subtitle: const Text(
                      'Import da registro cartaceo 2025/2026. '
                      'Non attiva acquisti né accessi automatici.',
                    ),
                    controlAffinity: ListTileControlAffinity.leading,
                    contentPadding: EdgeInsets.zero,
                  ),
                  _labeledField(
                    'Anno del registro *',
                    child: DropdownButtonFormField<int>(
                      key: const ValueKey('new-practice-registry-year'),
                      // ignore: deprecated_member_use
                      value: _registryYear,
                      isExpanded: true,
                      items: [
                        for (final y in practiceRegistrySelectableYears())
                          DropdownMenuItem(value: y, child: Text('$y')),
                      ],
                      onChanged: _busy
                          ? null
                          : (y) {
                              if (y == null) return;
                              setState(() => _registryYear = y);
                              _refreshManualRegistryParse();
                            },
                      decoration: const InputDecoration(
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  _labeledField(
                    'Modalità assegnazione numero *',
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (final m in PracticeRegistryAssignMode.values)
                          RadioListTile<PracticeRegistryAssignMode>(
                            dense: true,
                            contentPadding: EdgeInsets.zero,
                            title: Text(m.labelIt),
                            value: m,
                            // ignore: deprecated_member_use
                            groupValue: _registryAssignMode,
                            // ignore: deprecated_member_use
                            onChanged: _busy
                                ? null
                                : (v) {
                                    if (v == null) return;
                                    setState(() => _registryAssignMode = v);
                                    if (v ==
                                        PracticeRegistryAssignMode.manual) {
                                      _ensureReservedRegistryNumbersLoaded();
                                      _refreshManualRegistryParse();
                                    }
                                  },
                          ),
                      ],
                    ),
                  ),
                  if (_registryAssignMode ==
                      PracticeRegistryAssignMode.manual) ...[
                    const SizedBox(height: 8),
                    _labeledField(
                      'Numero progressivo *',
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          TextField(
                            key: const ValueKey(
                              'new-practice-manual-registry-number',
                            ),
                            controller: _manualRegistryNumberCtrl,
                            enabled: !_busy,
                            keyboardType: TextInputType.number,
                            textInputAction: TextInputAction.done,
                            inputFormatters: [
                              LengthLimitingTextInputFormatter(11),
                            ],
                            decoration: InputDecoration(
                              hintText: 'Es. 1',
                              helperText:
                                  'Digita solo il progressivo. Anno, barra e zeri '
                                  'sono automatici.',
                              border: const OutlineInputBorder(),
                              errorText: _manualRegistryInlineError(),
                            ),
                          ),
                          if (_manualRegistryParse.isValid &&
                              _manualRegistryInlineError() == null) ...[
                            const SizedBox(height: 8),
                            Text(
                              'Anteprima registro: '
                              '${formatPracticeRegistryCode(year: _registryYear, number: _manualRegistryParse.number!)}',
                              key: const ValueKey(
                                'new-practice-manual-registry-preview',
                              ),
                              style: Theme.of(context)
                                  .textTheme
                                  .bodyMedium
                                  ?.copyWith(fontWeight: FontWeight.w700),
                            ),
                          ],
                          if (_reservedRegistryLoading)
                            const Padding(
                              padding: EdgeInsets.only(top: 6),
                              child: LinearProgressIndicator(minHeight: 2),
                            ),
                        ],
                      ),
                    ),
                  ],
                  if (_registryAssignMode == PracticeRegistryAssignMode.none)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(
                        'Pratica senza numero: potrai assegnarlo dopo dalla Scheda 360.',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: AppVisual.inkMuted,
                        ),
                      ),
                    ),
                  const SizedBox(height: 12),
                  _labeledField(
                    'Classificazione gestionale',
                    child: DropdownButtonFormField<
                        PracticeRegistryConfirmationStatus>(
                      // ignore: deprecated_member_use
                      value: _registryConfirmationStatus,
                      isExpanded: true,
                      items: [
                        for (final s
                            in PracticeRegistryConfirmationStatus.values)
                          DropdownMenuItem(
                            value: s,
                            child: Text(
                              s.labelIt,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                      ],
                      onChanged: _busy
                          ? null
                          : (s) {
                              if (s == null) return;
                              setState(() => _registryConfirmationStatus = s);
                            },
                      decoration: const InputDecoration(
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'L’anno registro è indipendente dalla data di creazione software. '
                    'created_at resta tecnico; la data effettiva è quella impostata sopra. '
                    'Modifica solo gestionale: non aggiorna registri ufficiali esterni.',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: AppVisual.inkMuted,
                      height: 1.35,
                    ),
                  ),
                ],
                const SizedBox(height: 8),
              ],
              _sectionTitle('Accesso app'),
              Text(
                '(nessun signUp dal client). La password non viene mai salvata in anagrafica.',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: AppVisual.inkMuted,
                  height: 1.3,
                ),
              ),
              const SizedBox(height: 6),
              Theme(
                data: Theme.of(context).copyWith(
                  colorScheme: Theme.of(
                    context,
                  ).colorScheme.copyWith(primary: AppVisual.logoBlue),
                ),
                child: CheckboxListTile(
                  value: _createAppAccess,
                  onChanged: _busy
                      ? null
                      : (v) => setState(() {
                          _createAppAccess = v ?? false;
                          if (!_createAppAccess) {
                            _passwordTempCtrl.clear();
                            _appAccessDeliveryMode =
                                StudentAppAccessDeliveryMode.emailInvite;
                          }
                        }),
                  title: const Text('Crea accesso app per l’allievo'),
                  controlAffinity: ListTileControlAffinity.leading,
                  contentPadding: EdgeInsets.zero,
                ),
              ),
              const SizedBox(height: 6),
              _labeledField(
                _createAppAccess
                    ? 'Email (accesso app) *'
                    : 'Email di contatto (opzionale)',
                child: TextField(
                  controller: _emailAppCtrl,
                  enabled: !_busy,
                  keyboardType: TextInputType.emailAddress,
                  decoration: const InputDecoration(
                    hintText: 'email@esempio.it',
                    border: OutlineInputBorder(),
                  ),
                ),
              ),
              if (_createAppAccess) ...[
                const SizedBox(height: 8),
                RadioListTile<StudentAppAccessDeliveryMode>(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  value: StudentAppAccessDeliveryMode.emailInvite,
                  groupValue: _appAccessDeliveryMode,
                  onChanged: _busy
                      ? null
                      : (v) => setState(() {
                          _appAccessDeliveryMode =
                              v ?? StudentAppAccessDeliveryMode.emailInvite;
                          if (_appAccessDeliveryMode ==
                              StudentAppAccessDeliveryMode.emailInvite) {
                            _passwordTempCtrl.clear();
                          }
                        }),
                  title: const Text(
                    'Invia email per impostare la password (consigliato)',
                  ),
                  subtitle: const Text(
                    'Nessuna password in chiaro. Usa il template Auth esistente.',
                  ),
                ),
                RadioListTile<StudentAppAccessDeliveryMode>(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  value: StudentAppAccessDeliveryMode.temporaryPassword,
                  groupValue: _appAccessDeliveryMode,
                  onChanged: _busy
                      ? null
                      : (v) => setState(() {
                          _appAccessDeliveryMode =
                              v ??
                              StudentAppAccessDeliveryMode.temporaryPassword;
                        }),
                  title: const Text('Genera password temporanea (alternativa)'),
                  subtitle: const Text(
                    'Mostrata a schermo dopo la creazione; non inviata via email.',
                  ),
                ),
                if (_appAccessDeliveryMode ==
                    StudentAppAccessDeliveryMode.temporaryPassword) ...[
                  const SizedBox(height: 8),
                  _labeledField(
                    'Password temporanea (min. 8 caratteri, o lascia vuoto per generarla)',
                    child: TextField(
                      controller: _passwordTempCtrl,
                      enabled: !_busy,
                      obscureText: _obscurePassword,
                      decoration: InputDecoration(
                        hintText: 'Almeno 8 caratteri',
                        border: const OutlineInputBorder(),
                        suffixIcon: IconButton(
                          tooltip: _obscurePassword ? 'Mostra' : 'Nascondi',
                          onPressed: _busy
                              ? null
                              : () => setState(
                                  () => _obscurePassword = !_obscurePassword,
                                ),
                          icon: Icon(
                            _obscurePassword
                                ? Icons.visibility_rounded
                                : Icons.visibility_off_rounded,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: OutlinedButton.icon(
                      onPressed: _busy
                          ? null
                          : () {
                              setState(() {
                                _passwordTempCtrl.text =
                                    generateReadableAppAccessPassword();
                              });
                            },
                      icon: const Icon(Icons.key_rounded, size: 20),
                      label: const Text('Genera password'),
                    ),
                  ),
                ],
              ],
            ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.of(context).pop(),
          child: const Text('Annulla'),
        ),
        FilledButton.icon(
          onPressed: _busy ? null : _submit,
          icon: _busy
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
              : const Icon(Icons.check_rounded, size: 20),
          label: Text(_busy ? 'Creazione…' : 'Crea pratica'),
          style: FilledButton.styleFrom(
            backgroundColor: AppVisual.logoBlue,
            foregroundColor: Colors.white,
          ),
        ),
      ],
    );
  }
}
