# Pipeline release — Sviluppo → Staging → Produzione

Processo definitivo riutilizzabile. I PASS di una release **non** sostituiscono i test della successiva.

## Flusso

```
SVILUPPO → STAGING BUILD → DEPLOY app-rc → TEST/COLLAUDO →
FREEZE → BUILD PRODUZIONE → DEPLOY app → COLLAUDO PRODUZIONE
```

Domini (invariati):

| Ambiente | Dominio | Backend |
|----------|---------|---------|
| Staging | `app-rc.autoscuolaliana.it` | Supabase staging |
| Produzione | `app.autoscuolaliana.it` | Supabase produzione |

Mai pubblicare Flutter su `autoscuolaliana.it` (marketing).  
Mai pubblicare marketing su `app` / `app-rc`.

## Checklist per ogni release

### A. Identità

- [ ] Diff limitato alle modifiche autorizzate
- [ ] Commit locale riproducibile (push solo se autorizzato)
- [ ] `APP_VERSION` nuova (mai riutilizzare ZIP/SHA di un’altra release)
- [ ] `marker` univoco
- [ ] `commit` allineato al package
- [ ] Backend/ref Supabase coerenti con l’ambiente
- [ ] Produzione congelata non rietichettata come se contenesse fix successive

### B. Sicurezza e sessioni

- [ ] Login iPhone / sessione personale dopo standby
- [ ] Logout volontario iPhone: semantica approvata (nessuna revoca PC automatica non richiesta)
- [ ] QR studente: create → approve → exchange
- [ ] Timeout PC idle 5m (avviso 4m) e absolute 12h
- [ ] Uscita Mac dopo timeout; nessun rientro senza auth
- [ ] Revoca PC da iPhone; iPhone resta connesso
- [ ] Elenco «Computer collegati» solo sessioni effettivamente attive
- [ ] Auth Hook / RLS / isolamento ruoli invariati (o collaudati se toccati)
- [ ] Nessuna escalation privilegi

### C. Didattica e UI

- [ ] Quiz: progressi salvati; standby non avvia nuova simulazione
- [ ] Agenda (mobile 3 giorni / desktop settimana; festività se rilevanti)
- [ ] Navigazione admin, header, SafeArea, drawer
- [ ] Performance percepita accettabile
- [ ] Nessuna regressione tastiera/login iOS

### D. PWA / aggiornamento

- [ ] `AppUpdateCoordinator` preservato
- [ ] Nessun force-update durante Quiz o operazioni non salvate
- [ ] Pubblicare una nuova versione **non** cancella sessioni allievi Auth
- [ ] Service worker / soft refresh verificati su iPhone e desktop

### E. Deploy

- [ ] Backup release precedente conservato
- [ ] Target dominio corretto
- [ ] Staging: Basic Auth 401/401/200
- [ ] Live `version.json` = package (version + marker + commit)
- [ ] Smoke post-deploy
- [ ] Rollback disponibile
- [ ] Produzione solo con GO esplicito del titolare

### F. Gate automatico

```bash
ALLOW_STAGING_WITHOUT_QR_E2E=1 \
  bash scripts/release_gate_staging.sh
```

I test automatici **non** sostituiscono il collaudo hardware.

## Note operative

- Report in italiano; niente password/token nei log.
- Migrazioni / Edge / Auth Hook: solo con autorizzazione separata.
- QR admin: vedi `docs/DEVICE_LOGIN_ADMIN_QR_PROPOSAL.md` (hold).
