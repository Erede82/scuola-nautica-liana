# `device-login-touch` — contratto (codice in `supabase/functions/`)

**NON DEPLOYATO.**

1. Bearer obbligatorio; RPC `device_login_access_allowed` deve essere true.
2. Solo `session_mode=school_kiosk` del chiamante.
3. Rifiuta revoked / expired / idle già scaduto (no riapertura).
4. `idle_expires_at = min(now+15m, expires_at)`.
5. Throttle 20s server-side.
6. **Limite:** client compromesso può toccare fino a `expires_at` (TTL hard). Non è prova di umanità.
