/// Filtro elenco Allievi: ordinaria / test / tutti.
///
/// Default operativo: [ordinary] — gli account `is_test_account` non compaiono
/// tra gli allievi ordinari. Il filtro va applicato nella query repository
/// (e coerentemente in UI), non solo su una pagina già tronca.
enum StudentListAccountFilter {
  /// Solo allievi non TEST (default).
  ordinary,

  /// Solo account di collaudo (`is_test_account = true`).
  test,

  /// Ordinari + TEST.
  all,
}

extension StudentListAccountFilterX on StudentListAccountFilter {
  String get labelIt {
    switch (this) {
      case StudentListAccountFilter.ordinary:
        return 'Ordinari';
      case StudentListAccountFilter.test:
        return 'Test';
      case StudentListAccountFilter.all:
        return 'Tutti';
    }
  }

  /// Predicato locale allineato alla query Supabase.
  bool matches({required bool isTestAccount}) {
    switch (this) {
      case StudentListAccountFilter.ordinary:
        return !isTestAccount;
      case StudentListAccountFilter.test:
        return isTestAccount;
      case StudentListAccountFilter.all:
        return true;
    }
  }
}
