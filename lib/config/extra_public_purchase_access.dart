import 'package:flutter/foundation.dart';

/// Gate acquisti Extra pubblici (videocorsi / checkout studente).
///
/// Default **OFF**: la vendita Extra non è autorizzata al pubblico.
/// Staff/admin management resta fuori da questo gate (gestione prodotti).
/// Override solo con `--dart-define=EXTRA_PUBLIC_PURCHASES=true` su build autorizzata.
abstract final class ExtraPublicPurchaseAccess {
  static const bool flag = bool.fromEnvironment(
    'EXTRA_PUBLIC_PURCHASES',
    defaultValue: false,
  );

  @visibleForTesting
  static bool? debugForceEnabled;

  @visibleForTesting
  static bool resolveEnabled({required bool defineFlag, bool? force}) {
    if (force != null) return force;
    return defineFlag;
  }

  static bool get isEnabled => resolveEnabled(
        defineFlag: flag,
        force: debugForceEnabled,
      );

  static const String dartDefineName = 'EXTRA_PUBLIC_PURCHASES';

  static const String comingSoonBadge = 'PROSSIMAMENTE';
  static const String comingSoonSubtitle =
      'Videocorsi e contenuti aggiuntivi in arrivo.';
  static const String purchasesDisabledMessage =
      'Acquisti Extra non disponibili. Torneranno disponibili a breve.';
}
