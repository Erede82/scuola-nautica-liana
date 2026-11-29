# DRAFT — modifiche a `device-login-exchange` (NON DEPLOYARE)

Path live invariato: `supabase/functions/device-login-exchange/`.

## Contratto aggiuntivo (dopo verifyOtp)

1. Se `jwt.session_id` assente → soft-revoke eventuale riga, **nessun token** al client, 500.
2. Insert `device_login_pc_sessions` con `auth_session_id`, `expires_at` (tetto server),
   `idle_expires_at = now() + 15m` per `school_kiosk`, `workstation_id` se presente.
3. **Refresh** della sessione (o secondo verify) finché l’access token contiene
   `liana_pc=true` (hook attivo). Se dopo N tentativi manca il claim → revoke riga +
   DELETE GoTrue session + **nessun token** (fail-closed per kiosk; per `standard`
   valutare flag `REQUIRE_LIANA_PC_CLAIM`).
4. Restituire al PC **solo** i token con claim (o standard senza claim se flag off).
5. Path `standard` (QR personale collaudato) resta disponibile; non richiede postazione.

## Idle server-side

Edge dedicata (futura) `device-login-touch`: Bearer + prova attività UI;
aggiorna `last_seen_at` e `idle_expires_at = now()+15m` **solo** se sessione attiva
e non oltre `expires_at` hard. Heartbeat anonimo senza Bearer → 401.
Senza touch, `idle_expires_at` scade e il predicato nega.
