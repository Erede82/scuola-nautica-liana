/// Riferimento comparativo SIDA delle schede ministeriali.
///
/// Versione comunicata il 2026-11-05. I campi assenti in quella comunicazione
/// restano null: non vanno dedotti. Le posizioni vuote non sono quesiti.
class MinisterialSheetTopic {
  const MinisterialSheetTopic({
    required this.topic,
    required this.sheets,
    this.activeQuestionsInParticularSheet,
    this.emptyPositionsInParticularSheet,
  });

  final int topic;
  final int sheets;
  final int? activeQuestionsInParticularSheet;
  final int? emptyPositionsInParticularSheet;

  /// Quesiti attivi della scheda particolare, solo quando SIDA li ha indicati.
  int? get particularActiveQuestions {
    final active = activeQuestionsInParticularSheet;
    final empty = emptyPositionsInParticularSheet;
    if (active == null || empty == null) return null;
    return active;
  }
}

abstract final class MinisterialSheetReference {
  static const String version = 'sida-2026-11-05';
  static const String source =
      'Distribuzione SIDA comunicata, usata come riferimento comparativo.';

  static const List<MinisterialSheetTopic> topics = [
    MinisterialSheetTopic(topic: 1, sheets: 6),
    MinisterialSheetTopic(
      topic: 2,
      sheets: 6,
      activeQuestionsInParticularSheet: 17,
      emptyPositionsInParticularSheet: 3,
    ),
    MinisterialSheetTopic(
      topic: 3,
      sheets: 6,
      activeQuestionsInParticularSheet: 5,
      emptyPositionsInParticularSheet: 15,
    ),
    MinisterialSheetTopic(
      topic: 4,
      sheets: 7,
      activeQuestionsInParticularSheet: 16,
      emptyPositionsInParticularSheet: 4,
    ),
    MinisterialSheetTopic(
      topic: 5,
      sheets: 5,
      activeQuestionsInParticularSheet: 17,
      emptyPositionsInParticularSheet: 3,
    ),
    MinisterialSheetTopic(
      topic: 6,
      sheets: 5,
      activeQuestionsInParticularSheet: 18,
      emptyPositionsInParticularSheet: 2,
    ),
    MinisterialSheetTopic(
      topic: 7,
      sheets: 9,
      activeQuestionsInParticularSheet: 15,
      emptyPositionsInParticularSheet: 5,
    ),
    MinisterialSheetTopic(topic: 8, sheets: 5),
    MinisterialSheetTopic(topic: 9, sheets: 5),
    MinisterialSheetTopic(
      topic: 10,
      sheets: 4,
      activeQuestionsInParticularSheet: 18,
      emptyPositionsInParticularSheet: 2,
    ),
    MinisterialSheetTopic(
      topic: 11,
      sheets: 7,
      activeQuestionsInParticularSheet: 17,
      emptyPositionsInParticularSheet: 3,
    ),
    MinisterialSheetTopic(
      topic: 12,
      sheets: 4,
      activeQuestionsInParticularSheet: 19,
      emptyPositionsInParticularSheet: 1,
    ),
    MinisterialSheetTopic(
      topic: 13,
      sheets: 4,
      activeQuestionsInParticularSheet: 18,
      emptyPositionsInParticularSheet: 2,
    ),
    MinisterialSheetTopic(
      topic: 14,
      sheets: 9,
      activeQuestionsInParticularSheet: 19,
      emptyPositionsInParticularSheet: 1,
    ),
  ];

  static const int totalSheets = 82;

  static MinisterialSheetTopic topic(int number) {
    return topics.firstWhere((item) => item.topic == number);
  }

  static Map<int, int> get sheetsByTopic => {
    for (final item in topics) item.topic: item.sheets,
  };
}
