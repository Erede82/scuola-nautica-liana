# Inbox registrazioni — piano rilascio (NON eseguito in FASE 1)

## Backup

1. Snapshot SQL staging: dump schema+dati `admin_inbox_events` (vuota) + definizione live `register_student_app_e164`.
2. Prima di apply prod: stesso dump su progetto produzione + ZIP FE live (`version.json` baseline).
3. Conservare file migrazione draft SHA e commit FE.

## Apply SQL (solo con autorizzazione)

1. Staging: applicare `20261203150000_admin_inbox_registration_events_READY.sql`.
2. Verificare: tabella + RLS + UNIQUE + GRANT; RPC contiene INSERT inbox `ON CONFLICT DO NOTHING`.
3. Smoke: registrazione test → 1 riga inbox; seconda chiamata RPC stesso user → `student_already_registered` (nessun duplicato).
4. Staff SELECT ok; JWT studente SELECT → 0/errore RLS; INSERT diretto studente → negato.
5. Nessun backfill: `count(*)` inbox = sole registrazioni post-apply.

## Frontend staging

1. Build package con versione successiva (non 2026.12.03.4).
2. Deploy solo `app-rc` / staging Hostinger — mai marketing root.
3. Collaudo iPhone sotto.

## Rollback

1. FE: ripristinare ZIP precedente su document root staging/prod.
2. SQL: `CREATE OR REPLACE` della RPC dal dump pre-apply (senza INSERT inbox); opzionale `DROP TABLE admin_inbox_events` solo se vuota/autorizzato.
3. Non cancellare `students` né pratiche.

## Collaudo iPhone (checklist)

- [ ] Nuova registrazione → badge admin +1
- [ ] Logout/login admin → notifica ancora presente
- [ ] Apertura notifica → stato Letta; badge invariato se non gestita
- [ ] Scheda 360 apre il cliente corretto
- [ ] Segna gestita → badge −1; Riapri ripristina badge
- [ ] Account studente: nessuna campanella / inbox
- [ ] Nessuna pratica creata; nessun numero registro
- [ ] QR active + idle 5m invariati
