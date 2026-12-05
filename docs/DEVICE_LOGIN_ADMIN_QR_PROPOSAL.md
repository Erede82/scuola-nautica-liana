# Proposta / stato — QR Login amministratore

**Stato:** implementazione **locale** preparata · **NON** attivata · **NON** in release · feature flag OFF.  
**Vincolo:** non riutilizzare la challenge QR studente; gate staff su approve studente **invariato e rafforzato** (`audience`).

## Obiettivo

Consentire a un `school_admin` di collegare un computer via QR gestionale, con MFA TOTP e privilegi verificati lato server, senza mescolare il flusso studente.

## Architettura locale (2026-12-06)

- Stesse tabelle `device_login_*` con colonna **`audience`** (`student`|`admin`) + `admin_user_id`.
- Edge **separate** `device-login-admin-{create,approve,exchange,touch,revoke}`.
- Edge studente gated: rifiutano `audience=admin`.
- Auth Hook: `audience=admin` → claim `liana_admin_pc` / `liana_admin_pc_session_id` (mai `liana_pc`).
- Ruoli: solo `school_user_roles.role = school_admin` (nessuna `profiles.role`).
- MFA: JWT `aal2` + `amr` totp recente (≤5m), verificato in Edge approve — non trust client.
- Flutter: `AccediDaPcAdminPage` / `CollegaComputerAdminPage`, flag `DeviceLoginAdminQrConfig.enabled=false`.
- Idle 5m + monouso + pc_secret_hash + pepper invariati nel pattern.

## Documenti ops

- Piano staging: `docs/ops/DEVICE_LOGIN_ADMIN_QR_STAGING_PLAN.md`
- Rollback: `docs/ops/DEVICE_LOGIN_ADMIN_QR_ROLLBACK.md`
- Migration draft: `supabase/migrations_draft/20261206_device_login_admin_audience_READY.sql`

## Controlli anti-escalation

- Staff non-admin / studente: DENY approve admin.
- Challenge admin non approvabile dal flusso studente.
- Claim admin PC non aprono percorsi studente (`liana_pc` assente).
- Revoca ruolo post-approve: exchange/touch DENY.
- Nessun service_role nel client; nessun PIN statico.

## Decisione

**Hold deploy.** Applicazione staging solo con autorizzazione titolare esplicita dopo checklist sicurezza PASS.
