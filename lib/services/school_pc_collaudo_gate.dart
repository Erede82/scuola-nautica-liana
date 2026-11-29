import '../config/supabase_config.dart';

/// Collaudo postazioni admin — **abbandonato operativamente**.
///
/// Decisione titolare: QR Login universale senza pairing/registrazione PC.
/// Questo gate resta chiuso: UI «Computer della scuola» e kiosk non espongono
/// flussi operativi. Codice/tabelle/Edge restano in repo per eventuale riuso
/// (nessuna cancellazione distruttiva).
abstract final class SchoolPcCollaudoGate {
  /// Sempre false: non riattivare senza nuova decisione esplicita del titolare.
  static const bool collaudoBuildFlag = false;

  static const String stagingProjectRef = 'bpnwxkhtyirivspbyabt';
  static const String productionProjectRef = 'pklzvgpflvvuucdpzsga';

  static bool get isStagingBackend {
    if (!SupabaseConfig.isConfigured) return false;
    final u = SupabaseConfig.url.toLowerCase();
    if (u.contains(productionProjectRef)) return false;
    return u.contains(stagingProjectRef);
  }

  /// Admin postazioni: disabilitato.
  static bool get adminOpsEnabled => false;

  /// UI kiosk/pairing: disabilitata (serve comunque proof server, non usata).
  static bool kioskUiAllowed({required bool hasLocalProof}) => false;

  static bool get featureEnabled => false;

  /// Voce drawer / sezione sperimentale nascosta.
  static bool get adminUiVisible => false;
}
