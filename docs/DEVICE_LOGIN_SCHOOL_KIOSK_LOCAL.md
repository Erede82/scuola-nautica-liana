# PC scuola / timeout — preparazione locale

Stato: **LOCALE ONLY**. `featureEnabled = false`. UI default → Edge client reale.
Codice Edge in `supabase/functions/` **non deployato**. Vedi anche
`DEVICE_LOGIN_SCHOOL_WORKSTATION_STAGING_PREP.md`.

## Flusso previsto

1. Admin crea postazione (Edge) → codice monouso una volta.
2. PC: claim codice → proof locale (hash server-side).
3. AccediDaPc kiosk solo con proof validata da `device-login-create`.
4. Allievo: QR → Home; **Termina sessione**; idle 13/15 + `device-login-touch`.
5. Revoca postazione → soft-revoke sessioni PC + Hook/RLS.

## Refresh HTTP 500

Refresh token PC revocato → GoTrue 500 (Hook 403) → Flutter forceLogout fail-closed.

## Limite touch

Touch Bearer può essere automatizzato fino a `expires_at` (TTL hard). Non è prova umana.
