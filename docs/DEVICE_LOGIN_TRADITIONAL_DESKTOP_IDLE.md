# Login email/password su PC — timeout e revoca

## Distinzione A / B

| | Significato | Stato |
|---|---|---|
| **A** | Logout browser + clear sessione locale | **Implementabile ora** (guard Flutter desktop web 8/10) |
| **B** | Revoca individuale server-side del JWT tradizionale | **Non soddisfatto** con lo schema attuale |

Sessione email/password **non** crea riga in `device_login_pc_sessions` e **non** riceve claim `liana_pc`. Predicato/Hook QR non la classificano come PC-QR. Quindi non si può dichiarare B PASS.

## Soluzione minima sicura (senza pairing PC)

1. **Client (ora, locale):** su Flutter Web desktop (non iPhone) arma idle 8/10; avviso «Stai ancora studiando?»; Esci / Continua; `signOut` + ritorno al login. Polling automatico non conta come attività umana (solo pointer).
2. **Server (futuro, richiede autorizzazione):** all’`signInWithPassword` su web desktop registrare opzionalmente una riga PC `session_mode=standard` (o `email_password`) con `auth_session_id` + idle/expires, **senza** workstation. Poi riuso di revoke/touch/Hook già collaudati. **Nessuna migrazione in questo pacchetto.**

iPhone resta indipendente: `isDesktopWebIdleTarget` esclude `TargetPlatform.iOS`.
