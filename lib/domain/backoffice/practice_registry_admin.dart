import 'ids.dart';

/// Modalità assegnazione numero registro in creazione / assegnazione successiva.
enum PracticeRegistryAssignMode {
  /// Prossimo progressivo disponibile nell'anno selezionato (RPC auto).
  automatic,

  /// Numero cartaceo/storico esplicito (RPC manuale admin).
  manual,

  /// Fascicolo senza numero (provvisorio).
  none,
}

extension PracticeRegistryAssignModeLabels on PracticeRegistryAssignMode {
  String get labelIt {
    switch (this) {
      case PracticeRegistryAssignMode.automatic:
        return 'Automatica (prossimo progressivo)';
      case PracticeRegistryAssignMode.manual:
        return 'Manuale (numero del registro scuola)';
      case PracticeRegistryAssignMode.none:
        return 'Non assegnare ancora';
    }
  }
}

/// Anni registro disponibili in UI (estendibile).
List<int> practiceRegistrySelectableYears({DateTime? now}) {
  final y = (now ?? DateTime.now()).year;
  final start = 2025;
  final end = y + 1;
  return [for (var i = start; i <= end; i++) i];
}

/// Classificazione gestionale della pratica rispetto al registro.
///
/// Non modifica registration_status, Studio, quiz, progressi o Comandante.
/// Non sostituisce il registro ufficiale esterno della scuola.
enum PracticeRegistryConfirmationStatus {
  collaudo,
  provvisorio,
  confermatoUfficiale,
}

extension PracticeRegistryConfirmationStatusCodec
    on PracticeRegistryConfirmationStatus {
  String get dbValue {
    switch (this) {
      case PracticeRegistryConfirmationStatus.collaudo:
        return 'collaudo';
      case PracticeRegistryConfirmationStatus.provvisorio:
        return 'provvisorio';
      case PracticeRegistryConfirmationStatus.confermatoUfficiale:
        return 'confermato_ufficiale';
    }
  }

  String get labelIt {
    switch (this) {
      case PracticeRegistryConfirmationStatus.collaudo:
        return 'Collaudo';
      case PracticeRegistryConfirmationStatus.provvisorio:
        return 'Provvisorio';
      case PracticeRegistryConfirmationStatus.confermatoUfficiale:
        return 'Confermato ufficiale';
    }
  }

  static PracticeRegistryConfirmationStatus fromDb(String? raw) {
    switch ((raw ?? '').trim().toLowerCase()) {
      case 'collaudo':
        return PracticeRegistryConfirmationStatus.collaudo;
      case 'confermato_ufficiale':
        return PracticeRegistryConfirmationStatus.confermatoUfficiale;
      case 'provvisorio':
      default:
        return PracticeRegistryConfirmationStatus.provvisorio;
    }
  }
}

/// Esito RPC [rectify_practice_registry_number].
class PracticeRegistryRectification {
  const PracticeRegistryRectification({
    required this.practiceDossierId,
    required this.studentId,
    required this.oldRegistryYear,
    required this.oldRegistryNumber,
    required this.oldRegistryCode,
    required this.registryYear,
    required this.registryNumber,
    required this.registryCode,
    required this.reason,
    this.disclaimer,
  });

  final PracticeDossierId practiceDossierId;
  final StudentId studentId;
  final int oldRegistryYear;
  final int oldRegistryNumber;
  final String? oldRegistryCode;
  final int registryYear;
  final int registryNumber;
  final String registryCode;
  final String reason;
  final String? disclaimer;

  factory PracticeRegistryRectification.fromRpc(dynamic raw) {
    if (raw is! Map) {
      throw StateError('Risposta RPC rettifica registro non valida.');
    }
    final m = Map<String, dynamic>.from(raw);
    int requireInt(String key) {
      final v = m[key];
      if (v is int) return v;
      if (v is num) return v.toInt();
      throw StateError('Risposta RPC rettifica: $key mancante.');
    }

    final dossierId = m['practice_dossier_id'] as String?;
    final studentId = m['student_id'] as String?;
    final code = m['registry_code'] as String?;
    final reason = m['reason'] as String?;
    if (dossierId == null ||
        studentId == null ||
        code == null ||
        reason == null) {
      throw StateError('Risposta RPC rettifica incompleta.');
    }
    return PracticeRegistryRectification(
      practiceDossierId: dossierId,
      studentId: studentId,
      oldRegistryYear: requireInt('old_registry_year'),
      oldRegistryNumber: requireInt('old_registry_number'),
      oldRegistryCode: m['old_registry_code'] as String?,
      registryYear: requireInt('registry_year'),
      registryNumber: requireInt('registry_number'),
      registryCode: code,
      reason: reason,
      disclaimer: m['disclaimer'] as String?,
    );
  }
}

/// Validazione formato numero registro lato client (la RPC resta autoritativa).
bool isValidPracticeRegistryNumberInput(int? value) =>
    value != null && value >= 1 && value <= 99999;

String formatPracticeRegistryCode({
  required int year,
  required int number,
}) =>
    '$year/${number.toString().padLeft(5, '0')}';

/// Esito parsing del solo progressivo (o di un codice completo incollato).
///
/// L'UI chiede all'operatore solo il progressivo; anno e padding restano
/// responsabilità del gestionale. La RPC riceve sempre [number] intero.
class PracticeRegistryProgressiveParse {
  const PracticeRegistryProgressiveParse({
    this.number,
    this.errorMessage,
    this.normalizedProgressiveText,
    this.fromPastedFullCode = false,
  });

  /// Progressivo valido 1–99999, oppure `null` se incompleto/errato.
  final int? number;

  /// Messaggio inline per l'operatore; `null` se ok o campo vuoto.
  final String? errorMessage;

  /// Testo da mostrare nel campo (solo cifre del progressivo, senza zeri inutili
  /// se derivato da codice completo). `null` se non va riscritto.
  final String? normalizedProgressiveText;

  /// True se l'input era nel formato `AAAA/NNNNN`.
  final bool fromPastedFullCode;

  bool get isValid =>
      number != null && errorMessage == null && isValidPracticeRegistryNumberInput(number);

  bool get isEmpty =>
      number == null && errorMessage == null && normalizedProgressiveText == null;
}

final RegExp _registryFullCodeRe = RegExp(r'^(\d{4})/(\d{1,5})$');
final RegExp _registryProgressiveRe = RegExp(r'^(\d{1,5})$');

/// Interpreta l'input manuale del progressivo per l'anno [selectedYear].
///
/// Accetta:
/// - solo progressivo (`1`, `25`, `00150`);
/// - codice completo `AAAA/NNNNN` **solo** se `AAAA == selectedYear`
///   (altrimenti errore esplicito, mai cambio anno silenzioso).
PracticeRegistryProgressiveParse parsePracticeRegistryProgressiveInput(
  String raw, {
  required int selectedYear,
}) {
  final text = raw.trim();
  if (text.isEmpty) {
    return const PracticeRegistryProgressiveParse();
  }

  final full = _registryFullCodeRe.firstMatch(text);
  if (full != null) {
    final pastedYear = int.parse(full.group(1)!);
    final pastedNumber = int.parse(full.group(2)!);
    if (pastedYear != selectedYear) {
      return PracticeRegistryProgressiveParse(
        fromPastedFullCode: true,
        errorMessage:
            'L’anno nel testo ($pastedYear) non coincide con l’anno '
            'selezionato ($selectedYear). Digita solo il progressivo '
            '(es. 1), oppure allinea prima «Anno del registro».',
      );
    }
    if (!isValidPracticeRegistryNumberInput(pastedNumber)) {
      return const PracticeRegistryProgressiveParse(
        fromPastedFullCode: true,
        errorMessage: 'Il progressivo deve essere un numero da 1 a 99999.',
      );
    }
    return PracticeRegistryProgressiveParse(
      number: pastedNumber,
      normalizedProgressiveText: '$pastedNumber',
      fromPastedFullCode: true,
    );
  }

  if (text.contains('/') || RegExp(r'[^0-9]').hasMatch(text)) {
    return const PracticeRegistryProgressiveParse(
      errorMessage:
          'Digita solo il progressivo numerico (es. 1). '
          'Anno, barra e zeri sono composti automaticamente.',
    );
  }

  if (RegExp(r'^\d+$').hasMatch(text) && text.length > 5) {
    return const PracticeRegistryProgressiveParse(
      errorMessage: 'Il progressivo non può superare 99999.',
    );
  }

  final progressive = _registryProgressiveRe.firstMatch(text);
  if (progressive == null) {
    return const PracticeRegistryProgressiveParse(
      errorMessage: 'Digita solo il progressivo numerico (es. 1).',
    );
  }

  final n = int.parse(progressive.group(1)!);
  if (n <= 0) {
    return const PracticeRegistryProgressiveParse(
      errorMessage: 'Il progressivo deve essere almeno 1.',
    );
  }
  if (n > 99999) {
    return const PracticeRegistryProgressiveParse(
      errorMessage: 'Il progressivo non può superare 99999.',
    );
  }
  return PracticeRegistryProgressiveParse(number: n);
}

/// Eligibility UI: numero già assegnato + conseguimento.
bool canRectifyPracticeRegistryNumber({
  required String? practiceType,
  required bool hasRegistryNumberAssigned,
}) =>
    practiceType == 'new_license' && hasRegistryNumberAssigned;
