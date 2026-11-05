import 'ministerial_sheet_reference.dart';

/// Una scheda osservata, con gli id quesito realmente associati.
class ObservedLessonSheet {
  const ObservedLessonSheet({
    required this.licenseCategory,
    required this.topic,
    required this.sheetNumber,
    required this.questionIds,
  });

  final String licenseCategory;
  final int topic;
  final int sheetNumber;
  final List<String> questionIds;
}

/// Piano di import. Senza provenienza ufficiale della membership, l'import
/// va bloccato anche se i conteggi per argomento coincidono.
class SheetImportPlan {
  const SheetImportPlan({
    required this.licenseCategory,
    required this.sheetsByTopic,
    required this.officialMembershipVerified,
  });

  final String licenseCategory;
  final Map<int, int> sheetsByTopic;
  final bool officialMembershipVerified;
}

class SheetIntegrityReport {
  const SheetIntegrityReport(this.anomalies);

  final List<String> anomalies;

  bool get ok => anomalies.isEmpty;

  String format() {
    if (ok) {
      return 'Integrità schede ${MinisterialSheetReference.version}: OK';
    }
    final buffer = StringBuffer(
      'Integrità schede ${MinisterialSheetReference.version}: '
      '${anomalies.length} anomalie\n',
    );
    for (final anomaly in anomalies) {
      buffer.writeln('- $anomaly');
    }
    return buffer.toString().trimRight();
  }
}

/// Confronta un catalogo di conteggi con il riferimento SIDA.
///
/// Non modifica dati e non inventa l'appartenenza dei quesiti alle schede.
SheetIntegrityReport auditSheetCounts({
  required String licenseCategory,
  required Map<int, int> sheetsByTopic,
}) {
  final anomalies = <String>[];
  final expected = MinisterialSheetReference.sheetsByTopic;
  final topics = {...expected.keys, ...sheetsByTopic.keys}.toList()..sort();
  for (final topic in topics) {
    final want = expected[topic];
    final found = sheetsByTopic[topic];
    if (want == null) {
      anomalies.add(
        '$licenseCategory argomento $topic: presente nel catalogo, assente dal riferimento SIDA',
      );
      continue;
    }
    if (found == null) {
      anomalies.add(
        '$licenseCategory argomento $topic: riferimento SIDA $want schede, catalogo assente',
      );
      continue;
    }
    if (found != want) {
      anomalies.add(
        '$licenseCategory argomento $topic: riferimento SIDA $want schede, catalogo $found',
      );
    }
  }
  final total = sheetsByTopic.values.fold<int>(0, (sum, count) => sum + count);
  if (total != MinisterialSheetReference.totalSheets) {
    anomalies.add(
      '$licenseCategory totale schede $total, riferimento SIDA ${MinisterialSheetReference.totalSheets}',
    );
  }
  return SheetIntegrityReport(anomalies);
}

/// Controlla identità, duplicati e conteggio quesiti di schede già osservate.
///
/// Le posizioni vuote SIDA non sono domande: un conteggio atteso, se fornito,
/// riguarda solo la scheda particolare indicata esplicitamente.
SheetIntegrityReport auditObservedSheets({
  required List<ObservedLessonSheet> sheets,
  Map<String, int> particularActiveQuestionsByKey = const {},
}) {
  final anomalies = <String>[];
  final byCategoryTopic = <String, Map<int, Set<int>>>{};
  final seenIdentity = <String>{};

  for (final sheet in sheets) {
    final identity =
        '${sheet.licenseCategory}|${sheet.topic}|${sheet.sheetNumber}';
    if (!seenIdentity.add(identity)) {
      anomalies.add(
        'Scheda duplicata ${sheet.licenseCategory} argomento ${sheet.topic} scheda ${sheet.sheetNumber}',
      );
    }
    byCategoryTopic
        .putIfAbsent(sheet.licenseCategory, () => {})
        .putIfAbsent(sheet.topic, () => {})
        .add(sheet.sheetNumber);

    final ids = sheet.questionIds.where((id) => id.trim().isNotEmpty).toList();
    final unique = ids.toSet();
    if (unique.length != ids.length) {
      anomalies.add(
        'Quesiti duplicati in ${sheet.licenseCategory} argomento ${sheet.topic} scheda ${sheet.sheetNumber}',
      );
    }
    final expectedActive = particularActiveQuestionsByKey[identity];
    if (expectedActive != null && unique.length != expectedActive) {
      anomalies.add(
        'Scheda particolare ${sheet.licenseCategory} argomento ${sheet.topic} '
        'scheda ${sheet.sheetNumber}: attesi $expectedActive quesiti attivi, trovati ${unique.length}',
      );
    }
  }

  for (final entry in byCategoryTopic.entries) {
    final counts = {
      for (final topic in entry.value.entries) topic.key: topic.value.length,
    };
    anomalies.addAll(
      auditSheetCounts(
        licenseCategory: entry.key,
        sheetsByTopic: counts,
      ).anomalies,
    );
  }
  return SheetIntegrityReport(anomalies);
}

/// Blocca un import che ricostruirebbe le schede senza membership ufficiale.
SheetIntegrityReport auditSheetImport(SheetImportPlan plan) {
  final anomalies = <String>[
    ...auditSheetCounts(
      licenseCategory: plan.licenseCategory,
      sheetsByTopic: plan.sheetsByTopic,
    ).anomalies,
  ];
  if (!plan.officialMembershipVerified) {
    anomalies.add(
      '${plan.licenseCategory}: import bloccato, la membership quesito-scheda non proviene da una fonte ufficiale verificata',
    );
  }
  return SheetIntegrityReport(anomalies);
}
