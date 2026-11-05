import 'glued_words.dart';
import 'text_diagnostics.dart';
import 'validation.dart';

/// Inserts a missing space after comma, semicolon, or colon when both sides
/// are letters. Digits, URLs, and compact technical notation are left as-is.
final RegExp _missingPunctuationSpace = RegExp(
  '(?<=[A-Za-z\u00C0-\u00FF])([,;:])(?=[A-Za-z\u00C0-\u00FF])',
);

/// A sentence period: a lowercase letter, a dot, then a new capitalized word.
///
/// `costa.Il` becomes `costa. Il`. `Fl.Y.3s4M` stays, because `Y` is not the
/// start of a lowercase word. Digits and URLs are outside this pattern.
final RegExp _missingSentenceSpace = RegExp(
  r'(?<=[a-zàèéìòù])\.(?=[A-ZÀÈÉÌÒÙ][a-zàèéìòù])',
);

const _unitsAfterNumber =
    'chilometri|chilometro|litri|litro|miglia|miglio|minuti|minuto|secondi|secondo|metri|metro|gradi|grado|nodi|nodo|ore|ora';

final RegExp _numberUnitGlue = RegExp(
  '(?<![0-9A-Za-zÀ-ÿ])([0-9]+)($_unitsAfterNumber)(?![0-9A-Za-zÀ-ÿ])',
  caseSensitive: false,
);

const _wordsBeforeNumber =
    'circa|quasi|oltre|sotto|sopra|entro|dopo|prima|ogni';

final RegExp _wordNumberGlue = RegExp(
  '(?<![0-9A-Za-zÀ-ÿ])($_wordsBeforeNumber)(?=[0-9])',
  caseSensitive: false,
);

final RegExp _urlOrEmail = RegExp(
  r'https?://\S+|(?<![0-9A-Za-zÀ-ÿ])[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}',
  caseSensitive: false,
);

String normalizeTutorTypographyText(
  String text, {
  Set<String> protected = const {},
}) {
  return normalizeTutorTypographyDetailed(text, protected: protected).text;
}

class TutorTextNormalization {
  const TutorTextNormalization({required this.text, required this.changes});

  final String text;
  final List<TutorNormalizationChange> changes;
}

TutorTextNormalization normalizeTutorTypographyDetailed(
  String text, {
  Set<String> protected = const {},
  String field = '',
}) {
  final changes = <TutorNormalizationChange>[];
  final protectedSpans = _urlOrEmail.allMatches(text).toList();
  var next = text.replaceAllMapped(_missingPunctuationSpace, (match) {
    if (_inside(protectedSpans, match.start)) return match.group(0)!;
    final original = match.group(0)!;
    final normalized = '${match.group(1)} ';
    changes.add(
      TutorNormalizationChange(
        field: field,
        rule: 'punctuation_spacing',
        originalFragment: original,
        normalizedFragment: normalized.trimRight(),
      ),
    );
    return normalized;
  });
  next = next.replaceAllMapped(_missingSentenceSpace, (match) {
    if (_inside(protectedSpans, match.start)) return match.group(0)!;
    changes.add(
      TutorNormalizationChange(
        field: field,
        rule: 'sentence_spacing',
        originalFragment: '.',
        normalizedFragment: '. ',
      ),
    );
    return '. ';
  });
  next = next.replaceAllMapped(_numberUnitGlue, (match) {
    final original = match.group(0)!;
    final normalized = '${match.group(1)} ${match.group(2)}';
    changes.add(
      TutorNormalizationChange(
        field: field,
        rule: 'number_unit_spacing',
        originalFragment: original,
        normalizedFragment: normalized,
      ),
    );
    return normalized;
  });
  next = next.replaceAllMapped(_wordNumberGlue, (match) {
    final word = match.group(0)!;
    final tail = RegExp(
      r'^[0-9]+°?',
    ).firstMatch(match.input.substring(match.end));
    final digits = tail?.group(0) ?? '';
    changes.add(
      TutorNormalizationChange(
        field: field,
        rule: 'word_number_spacing',
        originalFragment: '$word$digits',
        normalizedFragment: '$word $digits',
      ),
    );
    return '$word ';
  });
  next = repairTutorGluedWords(
    next,
    protected: protected,
    changes: changes,
    field: field,
  );
  return TutorTextNormalization(text: next, changes: changes);
}

bool _inside(List<RegExpMatch> spans, int index) {
  for (final span in spans) {
    if (index >= span.start && index < span.end) return true;
  }
  return false;
}

TutorParsedOutput normalizeTutorTypographyOutput(
  TutorParsedOutput output, {
  Set<String> protected = const {},
  List<TutorNormalizationChange>? changes,
}) {
  final explanation = normalizeTutorTypographyDetailed(
    output.explanation,
    protected: protected,
    field: 'explanation',
  );
  final simple = normalizeTutorTypographyDetailed(
    output.simpleExplanation,
    protected: protected,
    field: 'simple_explanation',
  );
  final memory = normalizeTutorTypographyDetailed(
    output.memoryExample,
    protected: protected,
    field: 'memory_example',
  );
  changes
    ?..addAll(explanation.changes)
    ..addAll(simple.changes)
    ..addAll(memory.changes);
  return TutorParsedOutput(
    explanation: explanation.text,
    simpleExplanation: simple.text,
    memoryExample: memory.text,
    needsReview: output.needsReview,
    reviewReason: output.reviewReason,
  );
}

bool tutorTypographyChanged({
  required String beforeExplanation,
  required String beforeSimple,
  required String beforeMemory,
  required String afterExplanation,
  required String afterSimple,
  required String afterMemory,
}) {
  return beforeExplanation != afterExplanation ||
      beforeSimple != afterSimple ||
      beforeMemory != afterMemory;
}
