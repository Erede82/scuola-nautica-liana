# Piano staging — QR login gestionale admin

**Stato:** implementazione locale pronta · **NON** applicare/deploy senza autorizzazione.

## Prerequisiti

1. Backup schema `device_login_*` + Auth Hook + Edge student attuali.
2. MFA TOTP già enrollato sull’account `school_admin` di test (nessun PIN condiviso).
3. Feature flag Flutter `DeviceLoginAdminQrConfig.enabled` ancora OFF fino a collaudo FE.
4. Migration draft: `supabase/migrations_draft/20261206_device_login_admin_audience_READY.sql`.

## Ordine apply (staging)

1. SQL audience/XOR/admin_user_id (solo staging).
2. Deploy Edge student patched (create/approve/exchange/touch/revoke) — gate `audience=student`.
3. Deploy Auth Hook con ramo `liana_admin_pc`.
4. Deploy Edge admin: create/approve/exchange/touch/revoke.
5. Smoke student QR invariato.
6. Accendere flag FE solo su build staging dedicata.
7. Test escalation (checklist sotto).
8. Solo dopo PASS → valutare prod (autorizzazione separata).

## Checklist sicurezza (obbligatoria)

| # | Caso | Atteso |
|---|------|--------|
| 1 | Studente approve challenge admin | DENY |
| 2 | Studente exchange admin / body role=admin | DENY |
| 3 | Staff/instructor approve admin | DENY |
| 4 | school_admin senza MFA aal2/totp | DENY |
| 5 | school_admin MFA TOTP fresca | ALLOW → claim `liana_admin_pc` |
| 6 | QR scaduto / già consumed | DENY |
| 7 | Replay / exchange concorrente | un solo successo |
| 8 | Revoca sessione admin | DENY refresh/touch |
| 9 | Revoca ruolo school_admin post-approve | exchange/touch DENY |
| 10 | Idle 5m senza touch | DENY |
| 11 | Sessione studente → route/API admin | DENY (`is_school_staff`) |
| 12 | Sessione admin → claim `liana_pc` | assente |
| 13 | Flusso QR allievo regressione | PASS |

## GO staging FE

- Tutti i 13 casi PASS.
- Audit events `admin_*` presenti, nessun secret/PIN in log.
- Rollback documentato pronto.
