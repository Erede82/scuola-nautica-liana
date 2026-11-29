# QR universale + logout 8/10 (locale)

Decisione titolare: **niente pairing/postazioni** nel percorso utente.

## Flutter (questa fase)

- AccediDaPc → sempre standard, copy «qualsiasi computer».
- Idle 8/10 + Esci su ogni sessione QR-PC armata.
- Drawer «Computer della scuola» nascosto (`featureEnabled=false`).
- Nessun deploy.

## Server (draft, non applicato)

- Predicato già OK: workstation solo se `school_kiosk`.
- Manca: `idle_expires_at` su exchange **standard** + touch standard.
- Vedi `UNIVERSAL_IDLE_PATCH_DRAFT.md` e `UNIVERSAL_TOUCH_PATCH_DRAFT.md`.

## Login email/password su PC

- Nessuna riga `device_login_pc_sessions` → niente revoke Edge QR.
- Logout idle QR non li tocca. Limite: senza idle client dedicato restano
  vivi fino a scadenza JWT / signOut manuale (documentato; non allargato ora).

## iPhone

Indipendente: revoke/soft-idle solo sulla sessione PC con `liana_pc`.

## Anomalia residua (non bloccante QR)

Staging iPhone: in un percorso mostrato a video l’UI termina su
«Recupera password». Nessuna modifica grafica/navigazione in questa fase;
non blocca il flusso QR Accedi → QR → conferma se l’app telefono è già autenticata.
