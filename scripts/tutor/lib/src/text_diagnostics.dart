/// A deterministic rewrite the normalizer actually applied.
class TutorNormalizationChange {
  const TutorNormalizationChange({
    required this.field,
    required this.rule,
    required this.originalFragment,
    required this.normalizedFragment,
  });

  final String field;
  final String rule;
  final String originalFragment;
  final String normalizedFragment;

  TutorNormalizationChange inField(String field) {
    return TutorNormalizationChange(
      field: field,
      rule: rule,
      originalFragment: originalFragment,
      normalizedFragment: normalizedFragment,
    );
  }

  Map<String, Object?> toJson() => {
    'field': field,
    'rule': rule,
    'original_fragment': originalFragment,
    'normalized_fragment': normalizedFragment,
  };
}

/// A validator rejection that names the fragment a person can inspect.
class TutorRejectionDetail {
  const TutorRejectionDetail({
    required this.field,
    required this.reason,
    required this.offendingTokenOrFragment,
  });

  final String field;
  final String reason;
  final String offendingTokenOrFragment;

  Map<String, Object?> toJson() => {
    'field': field,
    'reason': reason,
    'offending_token_or_fragment': offendingTokenOrFragment,
  };
}
