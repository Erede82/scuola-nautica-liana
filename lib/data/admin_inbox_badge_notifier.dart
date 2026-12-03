import 'package:flutter/foundation.dart';

import '../repositories/admin_inbox/admin_inbox_registry.dart';

/// Badge “da gestire” (handled_at IS NULL) nell’area amministrativa.
abstract final class AdminInboxBadgeNotifier {
  static final ValueNotifier<int> openCount = ValueNotifier(0);

  static Future<void> refresh() async {
    try {
      openCount.value = await adminInboxRepository.countOpen();
    } catch (_) {
      // RLS / rete: non azzerare silenziosamente un valore utile se già caricato.
    }
  }

  static void setLocal(int count) {
    openCount.value = count < 0 ? 0 : count;
  }
}
