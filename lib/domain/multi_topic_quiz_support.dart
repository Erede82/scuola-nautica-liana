import '../models/license_models.dart';
import 'quiz_license_category.dart';

/// Categorie supportate da Multischeda: solo Motore (A12) e D1.
bool isMultiTopicCategorySupported(LicenseCategoryId categoryId) {
  return dbLicenseCategoryFor(categoryId) != null;
}

/// True se la lezione è selezionabile in Multischeda.
///
/// Gate: categoria supportata + pool domande progressive + unlock.
/// Le schede residue progressive possono essere 0 (percorso completato):
/// la lezione resta visibile/selezionabile, ma Start resta bloccato finché
/// l'unione selezionata non ha domande residue.
///
/// [availableSheetCount] è mantenuto per compatibilità call-site e non è un
/// gate (era il conteggio catalogo `quiz_sets`).
bool isLessonEligibleForMultiTopic({
  required LicenseCategoryId categoryId,
  required bool hasQuestionPool,
  required bool isUnlocked,
  int availableSheetCount = 0,
}) {
  // ignore: avoid_unused_constructor_parameters, unused_local_variable
  final _ = availableSheetCount;
  return isMultiTopicCategorySupported(categoryId) &&
      hasQuestionPool &&
      isUnlocked;
}
