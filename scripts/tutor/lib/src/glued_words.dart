import 'italian_lexicon.dart';
import 'text_diagnostics.dart';

// Deterministic spacing repairs, and leftovers that must not be rewritten.
//
// A whole token that is a lexicon word, or a word taken from the official
// question, is never split. A possible decomposition into two dictionary
// words is not proof of a missing space: `eventi` is not `e venti`.
// Those unknown tokens stay intact and fail validation.
//
// A space is inserted only for a deterministic pattern: an explicit known
// join, a closed-class suffix, a word followed by è, a number boundary,
// or a proven split such as `interv allo`.

final RegExp _tokenBoundaryBefore = RegExp(r'(?<![0-9A-Za-zÀ-ÿ])');

/// Observed pilot joins with one safe spacing. Longest keys are applied first.
const _explicitGluedRepairs = <String, String>{
  "superficiedell'acqua": "superficie dell'acqua",
  'superficiedell’acqua': 'superficie dell’acqua',
  'elettricaalimentata': 'elettrica alimentata',
  'imbarcazionedovuto': 'imbarcazione dovuto',
  'condizioniindicate': 'condizioni indicate',
  'Lacaratteristica': 'La caratteristica',
  'lacaratteristica': 'la caratteristica',
  'quellogenerato': 'quello generato',
  'consideratouso': 'considerato uso',
  'carburantenel': 'carburante nel',
  'distanzache': 'distanza che',
  'dellalinea': 'della linea',
  'gialloalla': 'giallo alla',
  'periododi': 'periodo di',
  'nondevono': 'non devono',
  'Laregola': 'La regola',
  'laregola': 'la regola',
  'quelladi': 'quella di',
  'siavvia': 'si avvia',
  'labrezza': 'la brezza',
  'laterra': 'la terra',
  'labarca': 'la barca',
  'vadalla': 'va dalla',
  'seusato': 'se usato',
  'èla': 'è la',
};

const _closedSuffixes = [
  'negli',
  'nella',
  'nelle',
  'nello',
  'della',
  'dello',
  'delle',
  'degli',
  'sulla',
  'sullo',
  'sulle',
  'sugli',
  'dalla',
  'dallo',
  'dalle',
  'dagli',
  'alla',
  'allo',
  'alle',
  'agli',
  'nel',
];

final RegExp _demonstrativeGlue = RegExp(
  r'(?<![A-Za-zÀ-ÿ])(quello|quella|quelli|quelle)(?=[a-zàèéìòù]{4,})',
);

final RegExp _nonGlue = RegExp(r'(?<![A-Za-zÀ-ÿ])(non|Non)(?=[a-zàèéìòù]{5,})');

final RegExp _accentedEGlue = RegExp(r"(?<![A-Za-zÀ-ÿ])(è)(?=[a-zàèéìòù]{2,})");

final List<String> _closedSuffixesLongestFirst = List<String>.of(
  _closedSuffixes,
)..sort((a, b) => b.length.compareTo(a.length));

final RegExp _letterRun = RegExp(r'[A-Za-zÀ-ÿ]+');

final RegExp _sourceWord = RegExp(r"[A-Za-zÀ-ÿ]+(?:['’][A-Za-zÀ-ÿ]+)*");

bool tutorNormalizationSplitsLexeme(TutorNormalizationChange change) {
  final folded = _fold(change.originalFragment);
  return tutorItalianLexemes.contains(folded) &&
      change.normalizedFragment.contains(' ') &&
      change.normalizedFragment != change.originalFragment;
}

/// Whole words from the official prompt and options.
///
/// Folding is lowercase with straight apostrophes. Numbers are not words.
/// The function does not invent split variants of a compound.
Set<String> sourceProtectedLexemes({
  required String prompt,
  required String optionA,
  required String optionB,
  required String optionC,
}) {
  final found = <String>{};
  final text = '$prompt\n$optionA\n$optionB\n$optionC';
  for (final match in _sourceWord.allMatches(text)) {
    final folded = _fold(match.group(0)!);
    if (folded.length < 2 || RegExp(r'[0-9]').hasMatch(folded)) continue;
    found.add(folded);
  }
  return found;
}

bool _isWholeWord(String folded, Set<String> protected) {
  return protected.contains(folded) ||
      _isLexeme(folded) ||
      _accentedWholes.contains(folded);
}

void _recordChange(
  List<TutorNormalizationChange>? changes,
  String field,
  String rule,
  String original,
  String normalized,
) {
  if (changes == null || original == normalized) return;
  changes.add(
    TutorNormalizationChange(
      field: field,
      rule: rule,
      originalFragment: original,
      normalizedFragment: normalized,
    ),
  );
}

String _fullLetterToken(String input, int start) {
  var end = start;
  while (end < input.length && _letterRun.hasMatch(input[end])) {
    end++;
  }
  return input.substring(start, end);
}

String repairTutorGluedWords(
  String text, {
  Set<String> protected = const {},
  List<TutorNormalizationChange>? changes,
  String field = '',
}) {
  var next = text;
  final keys = _explicitGluedRepairs.keys.toList()
    ..sort((a, b) => b.length.compareTo(a.length));
  for (final glued in keys) {
    if (_isWholeWord(_fold(glued), protected)) continue;
    final pattern = RegExp(
      '${_tokenBoundaryBefore.pattern}${RegExp.escape(glued)}(?![A-Za-zÀ-ÿ])',
    );
    next = next.replaceAllMapped(pattern, (match) {
      final replacement = _explicitGluedRepairs[glued]!;
      _recordChange(
        changes,
        field,
        'explicit_glued_repair',
        glued,
        replacement,
      );
      return replacement;
    });
  }
  next = next.replaceAllMapped(_demonstrativeGlue, (match) {
    final whole = _fullLetterToken(match.input, match.start);
    if (_isWholeWord(_fold(whole), protected)) return match.group(0)!;
    final replacement = '${match.group(1)} ';
    _recordChange(
      changes,
      field,
      'demonstrative_boundary',
      match.group(0)!,
      replacement.trimRight(),
    );
    return replacement;
  });
  next = next.replaceAllMapped(_nonGlue, (match) {
    final following = match.input.substring(match.end);
    if (following.startsWith('ostante') || following.startsWith('dimeno')) {
      return match.group(0)!;
    }
    final whole = _fullLetterToken(match.input, match.start);
    if (_isWholeWord(_fold(whole), protected)) return match.group(0)!;
    final replacement = '${match.group(1)} ';
    _recordChange(
      changes,
      field,
      'non_boundary',
      match.group(0)!,
      replacement.trimRight(),
    );
    return replacement;
  });
  next = _repairLongestClosedSuffix(
    next,
    protected: protected,
    changes: changes,
    field: field,
  );
  next = next.replaceAllMapped(_accentedEGlue, (match) {
    final whole = _fullLetterToken(match.input, match.start);
    if (_isWholeWord(_fold(whole), protected)) return match.group(0)!;
    final replacement = '${match.group(1)} ';
    _recordChange(changes, field, 'accented_e_prefix', match.group(0)!, 'è');
    return replacement;
  });
  next = _repairUnknownJoins(
    next,
    protected: protected,
    changes: changes,
    field: field,
  );
  next = _repairSplitWords(
    next,
    protected: protected,
    changes: changes,
    field: field,
  );
  return next;
}

/// Tokens that remain suspicious after [repairTutorGluedWords].
List<String> tutorUncertainGluedTokens(
  String text, {
  Set<String> protected = const {},
}) {
  final found = <String>[];
  for (final match in _spacingToken.allMatches(text)) {
    final decision = _decideToken(match.group(0)!, protected);
    if (decision.action != _SpacingAction.unchanged) {
      found.add(match.group(0)!);
    }
  }
  return found;
}

/// Adjacent repeated words such as `sia sia`. The text is not rewritten.
List<String> tutorAdjacentDuplicateWords(String text) {
  final found = <String>[];
  final tokens = _sourceWord.allMatches(text).toList();
  for (var index = 1; index < tokens.length; index++) {
    final previous = tokens[index - 1];
    final current = tokens[index];
    final between = text.substring(previous.end, current.start);
    if (!RegExp(r'^[ \t]+$').hasMatch(between)) continue;
    final left = _fold(previous.group(0)!);
    final right = _fold(current.group(0)!);
    if (left.length < 2 || left != right) continue;
    found.add(current.group(0)!);
  }
  return found;
}

/// Report-only inventory. Does not rewrite [text].
List<TutorSpacingFinding> tutorSpacingFindings(
  String text, {
  Set<String> protected = const {},
}) {
  final findings = <TutorSpacingFinding>[];
  for (final match in _spacingToken.allMatches(text)) {
    final token = match.group(0)!;
    final decision = _decideToken(token, protected);
    if (decision.action == _SpacingAction.unchanged) continue;
    findings.add(
      TutorSpacingFinding(
        token: token,
        replacement: decision.replacement,
        context: _context(text, match.start, match.end),
        reason: decision.reason,
        severity: 'high',
        action: decision.action == _SpacingAction.fixed
            ? 'AUTO_FIXED'
            : 'REJECTED_FOR_REVIEW',
        start: match.start,
      ),
    );
  }
  for (final match in _splitWord.allMatches(text)) {
    final token = match.group(0)!;
    final joined = _joinSplitWord(match.group(1)!, match.group(2)!, protected);
    if (joined == null) continue;
    findings.add(
      TutorSpacingFinding(
        token: token,
        replacement: joined,
        context: _context(text, match.start, match.end),
        reason: 'split_word',
        severity: 'high',
        action: 'AUTO_FIXED',
        start: match.start,
      ),
    );
  }
  return findings;
}

class TutorSpacingFinding {
  const TutorSpacingFinding({
    required this.token,
    required this.replacement,
    required this.context,
    required this.reason,
    required this.severity,
    required this.action,
    required this.start,
  });

  final String token;
  final String replacement;
  final String context;
  final String reason;
  final String severity;
  final String action;
  final int start;

  Map<String, Object?> toJson() => {
    'token': token,
    'replacement': replacement,
    'context': context,
    'reason': reason,
    'severity': severity,
    'action': action,
    'start': start,
  };
}

enum _SpacingAction { unchanged, fixed, uncertain }

class _TokenDecision {
  const _TokenDecision(this.action, this.replacement, this.reason);

  final _SpacingAction action;
  final String replacement;
  final String reason;
}

const _unchangedToken = _TokenDecision(_SpacingAction.unchanged, '', '');

const _apostropheClitics = [
  "dall'",
  "dell'",
  "nell'",
  "sull'",
  "all'",
  "quell'",
  "un'",
  "l'",
];

const _beforeDigits = {
  'ai',
  'al',
  'col',
  'con',
  'da',
  'dal',
  'del',
  'di',
  'fra',
  'gli',
  'ha',
  'ho',
  'il',
  'la',
  'le',
  'lo',
  'nel',
  'per',
  'piu',
  'più',
  'si',
  'sul',
  'tra',
  'un',
  'una',
  'uno',
};

const _shortClitics = {
  'ci',
  'gli',
  'la',
  'le',
  'li',
  'lo',
  'mi',
  'ne',
  'si',
  'ti',
  'vi',
};

const _accentedWholes = {
  'affinché',
  'affinchè',
  'benché',
  'benchè',
  'caffè',
  'cioè',
  'cosicché',
  'è',
  'finché',
  'finchè',
  'giacché',
  'giacchè',
  'mosè',
  'né',
  'nè',
  'nonché',
  'perché',
  'perchè',
  'piè',
  'poiché',
  'poichè',
  'purché',
  'purchè',
  'sicché',
  'tè',
};

final RegExp _spacingToken = RegExp(
  r"[A-Za-zÀ-ÿ]+(?:['’][A-Za-zÀ-ÿ]+)+|[A-Za-zÀ-ÿ]+[0-9]+°?|[A-Za-zÀ-ÿ]+",
);

final RegExp _degreeGlue = RegExp(r'^([A-Za-zÀ-ÿ]{2,})([0-9]+°)$');

final RegExp _wordThenDigits = RegExp(r'^([A-Za-zÀ-ÿ]{2,})([0-9]+)$');

final RegExp _splitWord = RegExp(
  r'(?<![A-Za-zÀ-ÿ])([A-Za-zÀ-ÿ]{5,10}) ([A-Za-zÀ-ÿ]{3,5})(?![A-Za-zÀ-ÿ])',
);

final List<String> _longClosed =
    tutorClosedClassWords
        .where((word) => word.length >= 4 && !word.contains("'"))
        .toList()
      ..sort((a, b) => b.length.compareTo(a.length));

String _fold(String value) =>
    value.replaceAll('’', "'").replaceAll('‘', "'").toLowerCase();

bool _isLexeme(String foldedLower) {
  if (tutorItalianLexemes.contains(foldedLower)) return true;
  for (final clitic in _apostropheClitics) {
    if (!foldedLower.startsWith(clitic)) continue;
    final tail = foldedLower.substring(clitic.length);
    if (tail.isNotEmpty && tutorItalianLexemes.contains(tail)) return true;
  }
  return false;
}

_TokenDecision _fixed(String replacement, String reason) =>
    _TokenDecision(_SpacingAction.fixed, replacement, reason);

_TokenDecision _uncertain(String reason) =>
    _TokenDecision(_SpacingAction.uncertain, '', reason);

_TokenDecision _decideToken(String token, Set<String> protected) {
  final folded = _fold(token);
  // `mail` is both `ma` + `il` and an English word. Do not guess a space.
  if (folded == 'mail' && !protected.contains(folded)) {
    return _uncertain('uncertain_mail');
  }
  if (_isWholeWord(folded, protected)) {
    return _unchangedToken;
  }
  final degree = _degreeGlue.firstMatch(token);
  if (degree != null) {
    return _fixed('${degree.group(1)} ${degree.group(2)}', 'degree_number');
  }
  final wordDigits = _wordThenDigits.firstMatch(token);
  if (wordDigits != null &&
      _beforeDigits.contains(_fold(wordDigits.group(1)!))) {
    return _fixed(
      '${wordDigits.group(1)} ${wordDigits.group(2)}',
      'word_number',
    );
  }
  if ((token.endsWith('è') || token.endsWith('È')) && token.length >= 5) {
    final left = token.substring(0, token.length - 1);
    if (_isLexeme(_fold(left))) {
      return _fixed('$left è', 'word_e');
    }
  }
  if (folded.contains("'")) {
    final apostrophe = _decideApostrophe(token, folded);
    if (apostrophe != null) return apostrophe;
  }
  final splits = _contentSplits(folded);
  // Two dictionary pieces are not proof of a missing space. Keep the token
  // and let validation reject it.
  if (splits.length == 1) {
    return _uncertain(_splitReason(folded, splits.single));
  }
  if (splits.length > 1) return _uncertain('ambiguous_split');
  if (_unresolvedClosedBoundary(folded, protected)) {
    return _uncertain('unresolved_closed_boundary');
  }
  return _unchangedToken;
}

String _splitReason(String folded, int index) {
  final left = folded.substring(0, index);
  final right = folded.substring(index);
  if (tutorClosedClassWords.contains(left) ||
      tutorClosedClassWords.contains(right)) {
    return 'closed_class_boundary';
  }
  return 'content_lexemes';
}

bool _validSplit(String left, String right) {
  if (!_isLexeme(left) || !_isLexeme(right)) return false;
  final leftClosed = tutorClosedClassWords.contains(left);
  final rightClosed = tutorClosedClassWords.contains(right);
  if (leftClosed || rightClosed) {
    if (left.length == 1 && left != 'e' && left != 'è') return false;
    if (right.length == 1 && right != 'e' && right != 'è') return false;
    if (left.length == 1 && !rightClosed && right.length < 4) return false;
    if (right.length == 1 && left.length < 6) return false;
    if (_shortClitics.contains(right) && left.length < 8) return false;
    // `vedi` is `ve` + `di`, and `invia` is `in` + `via`. A one- or
    // two-letter function word may join only another function word, or a
    // content word of at least four letters.
    if ((leftClosed && left.length <= 2) ||
        (rightClosed && right.length <= 2)) {
      final contentIsLeft = rightClosed && right.length <= 2;
      final content = contentIsLeft ? left : right;
      final contentClosed = contentIsLeft ? leftClosed : rightClosed;
      if (!contentClosed && content.length < 4) return false;
    }
    return true;
  }
  if (right.contains("'") && left.length >= 4 && _isLexeme(right)) {
    return true;
  }
  return left.length >= 4 &&
      right.length >= 4 &&
      !left.contains("'") &&
      !right.contains("'") &&
      left.length + right.length >= 10;
}

List<int> _contentSplits(String folded) {
  if (folded.contains("'") || RegExp(r'[0-9]').hasMatch(folded)) {
    return const [];
  }
  final hits = <int>[];
  for (var index = 1; index < folded.length; index++) {
    if (_validSplit(folded.substring(0, index), folded.substring(index))) {
      hits.add(index);
    }
  }
  return hits;
}

_TokenDecision? _decideApostrophe(String token, String folded) {
  for (final clitic in _apostropheClitics) {
    final index = folded.indexOf(clitic);
    if (index < 0) continue;
    final left = folded.substring(0, index);
    final rest = folded.substring(index + clitic.length);
    if (left.isEmpty) {
      if (tutorItalianLexemes.contains(rest)) return _unchangedToken;
      final tails = _tailSplits(rest);
      if (tails.length == 1) {
        final cut = clitic.length + tails.single;
        return _fixed(
          '${token.substring(0, cut)} ${token.substring(cut)}',
          'apostrophe_tail',
        );
      }
      if (tails.length > 1) return _uncertain('ambiguous_apostrophe_tail');
      continue;
    }
    if (!tutorItalianLexemes.contains(left) &&
        !tutorClosedClassWords.contains(left)) {
      continue;
    }
    if (tutorItalianLexemes.contains(rest)) {
      return _fixed(
        '${token.substring(0, index)} ${token.substring(index)}',
        'apostrophe_prefix',
      );
    }
    final tails = _tailSplits(rest);
    if (tails.length == 1) {
      final cut = index + clitic.length + tails.single;
      return _fixed(
        '${token.substring(0, index)} ${token.substring(index, cut)} ${token.substring(cut)}',
        'apostrophe_tail',
      );
    }
    if (tails.length > 1) return _uncertain('ambiguous_apostrophe_tail');
  }
  return null;
}

List<int> _tailSplits(String rest) {
  final hits = <int>[];
  for (var index = 3; index < rest.length - 1; index++) {
    final left = rest.substring(0, index);
    final right = rest.substring(index);
    if (tutorItalianLexemes.contains(left) &&
        tutorClosedClassWords.contains(right) &&
        right.length >= 2) {
      hits.add(index);
    }
  }
  return hits;
}

bool _unresolvedClosedBoundary(String folded, Set<String> protected) {
  if (_isWholeWord(folded, protected) || folded.contains("'")) return false;
  for (final closed in _longClosed) {
    final index = folded.indexOf(closed);
    if (index < 0) continue;
    final before = index;
    final after = folded.length - (index + closed.length);
    if (before >= 4 && after >= 3) return true;
    if (before == 0 &&
        after >= 4 &&
        !_isLexeme(folded.substring(closed.length))) {
      return true;
    }
    if (after == 0 && before >= 4 && !_isLexeme(folded.substring(0, before))) {
      return true;
    }
  }
  return false;
}

String _repairLongestClosedSuffix(
  String text, {
  required Set<String> protected,
  List<TutorNormalizationChange>? changes,
  required String field,
}) {
  return text.replaceAllMapped(_letterRun, (match) {
    final token = match.group(0)!;
    final folded = _fold(token);
    if (_isWholeWord(folded, protected)) return token;
    for (final suffix in _closedSuffixesLongestFirst) {
      if (!folded.endsWith(suffix)) continue;
      final stemLength = token.length - suffix.length;
      // MEDIUM residual, kept on purpose. A token that is neither a lexicon
      // word nor a source-protected word, and whose stem is at least six
      // letters, can still be rewritten. Synthetic example: quadernella
      // becomes "quader nella". Do not lower this threshold to chase that
      // case; Pilot 4 should collect real evidence first.
      if (stemLength < 6) continue;
      final replacement =
          '${token.substring(0, stemLength)} ${token.substring(stemLength)}';
      _recordChange(changes, field, 'closed_suffix', token, replacement);
      return replacement;
    }
    return token;
  });
}

String _repairUnknownJoins(
  String text, {
  required Set<String> protected,
  List<TutorNormalizationChange>? changes,
  required String field,
}) {
  return text.replaceAllMapped(_spacingToken, (match) {
    final token = match.group(0)!;
    final decision = _decideToken(token, protected);
    if (decision.action != _SpacingAction.fixed) return token;
    _recordChange(changes, field, decision.reason, token, decision.replacement);
    return decision.replacement;
  });
}

String? _joinSplitWord(String left, String right, Set<String> protected) {
  final foldedLeft = _fold(left);
  if (foldedLeft.length < 5) return null;
  if (_isWholeWord(foldedLeft, protected) ||
      tutorClosedClassWords.contains(foldedLeft)) {
    return null;
  }
  final joined = _fold('$left$right');
  if (!tutorItalianLexemes.contains(joined)) return null;
  return '$left$right';
}

String _repairSplitWords(
  String text, {
  required Set<String> protected,
  List<TutorNormalizationChange>? changes,
  required String field,
}) {
  return text.replaceAllMapped(_splitWord, (match) {
    final joined = _joinSplitWord(match.group(1)!, match.group(2)!, protected);
    if (joined == null) return match.group(0)!;
    _recordChange(changes, field, 'split_word', match.group(0)!, joined);
    return joined;
  });
}

String _context(String text, int start, int end) {
  final left = start < 24 ? 0 : start - 24;
  final right = end + 24 > text.length ? text.length : end + 24;
  return text.substring(left, right).replaceAll('\n', ' ');
}
