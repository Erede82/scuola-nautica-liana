import 'package:flutter/foundation.dart';

/// Segnala una registrazione studente in corso.
///
/// Tra `auth.signUp` e `applyStudentSession` la sessione Supabase esiste già
/// ma la riga `students` non è ancora idratata: in quella finestra
/// [AppAuthGate] vedrebbe un utente autenticato "senza studente/staff" e
/// forzerebbe il logout (race condition → ritorno alla Welcome dopo una
/// registrazione in realtà riuscita).
///
/// Il gate consulta questo flag per attendere (loading) invece di sloggare.
final ValueNotifier<bool> registrationInProgress = ValueNotifier<bool>(false);

/// Segnala un QR Login PC in corso (exchange → setSession → idratazione profilo).
///
/// Stessa race della registrazione: il JWT esiste prima di [studentSession].
/// Senza questo flag [AppAuthGate] slogga e mostra la shell Capri blu.
final ValueNotifier<bool> deviceLoginInProgress = ValueNotifier<bool>(false);

/// Sessione recovery Auth (link reset/invito) in corso verso SetNewPasswordPage.
///
/// Evita che [AppAuthGate] forzi il logout mentre l’utente ha JWT recovery
/// ma non ancora profilo studente/staff idratato.
final ValueNotifier<bool> passwordRecoveryInProgress =
    ValueNotifier<bool>(false);
