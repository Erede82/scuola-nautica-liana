# Proposta — QR Login amministratore (solo progettazione)

**Stato:** NON implementato · NON attivato · NON in release.  
**Vincolo:** non riutilizzare la challenge QR studente; non rimuovere il gate che impedisce allo staff di approvare QR allievi.

## Obiettivo

Consentire a un `school_admin` di collegare un computer condiviso via QR, con privilegi admin realmente verificati lato server, senza mescolare il flusso studente.

## Perché non riusare il QR studente

- Challenge/Edge attuali legano `student_user_id` e idratazione allievo.
- Gate frontend+Edge bloccano lo staff sull’approve studente (corretto).
- Miscelare i due percorsi rischia escalation privilegi o sessione PC con claim sbagliati.

## Flusso dedicato proposto

1. **PC admin**: pagina dedicata (es. `AccediDaPcAdmin`) crea challenge `device_login_admin_challenges` (tabella nuova) con `requested_role=school_admin`, TTL breve, fingerprint browser.
2. **iPhone admin**: scanner dedicato o voce admin esplicita; **nessuna** entry nel flusso «Collega un computer» allievo.
3. **Conferma esplicita** su iPhone: mostra ruolo richiesto, fingerprint, timeout; Approve/Deny.
4. **Exchange admin**: Edge nuovo (`device-login-admin-exchange`) verifica:
   - JWT iPhone = `school_admin` (o ruolo staff autorizzato) in `school_user_roles`;
   - challenge non usata / non scaduta;
   - nessun claim studente;
   - emette sessione PC con claim positivi distinti (`liana_admin_pc` / `liana_admin_pc_session_id`), **non** `liana_pc` studente.
5. **Auth Hook**: ramo separato fail-closed per sessioni admin PC; deny se revocata/scaduta/idle.
6. **Timeout**: idle e absolute dedicati (proposta iniziale: idle 10m, absolute ≤ 8–12h; configurabili, non ereditati in silenzio dal percorso studente).
7. **Revoca**: da iPhone admin e/o pannello admin; soft `revoked_at` + audit; iPhone personale indipendente.
8. **Computer condivisi**: una sola sessione admin attiva per workstation; nuova approve revoca la precedente.
9. **Audit**: eventi `admin_pc_challenge_*`, `admin_pc_session_*` separati dal registro studente.

## Controlli anti-escalation

- Staff non-admin non può approve.
- Studente non può vedere/approvare challenge admin.
- Claim admin PC non aprono percorsi studente e viceversa.
- RLS/RPC admin richiedono claim + riga registry attiva (non solo JWT grezzo).
- Nessun service_role nel client.

## Modifiche backend necessarie (future, con autorizzazione)

- Tabelle challenge/session/audit admin (o namespace colonne tipizzate, preferibile tabelle separate).
- Edge create/inspect/approve/exchange/revoke/touch admin.
- Estensione Auth Hook.
- Policy RLS dedicate.
- Nessuna migrazione in questa fase.

## Rischi

| Rischio | Mitigazione |
|--------|-------------|
| Confusione UI allievo/admin | Flussi e copy separati; gate drawer |
| Privilege confusion nei claim | Claim distinti + Hook fail-closed |
| Computer condiviso lasciato aperto | Idle + revoca + sola sessione attiva |
| Bypass tramite QR studente | Gate staff su approve studente invariato |
| Deploy prematuro | Gate feature OFF fino a collaudo dedicato |

## Test minimi prima di qualsiasi attivazione

- Approve admin OK solo con ruolo valido.
- Approve staff non-admin DENY.
- Studente non può exchange admin.
- Admin non può approve challenge studente.
- Revoca admin non tocca iPhone né sessioni studente.
- Timeout/idle Mac admin.
- RLS: oggetti admin/studente isolati.
- Audit completo.

## Decisione

**Hold.** Solo progettazione finché il titolare non autorizza un pacchetto staging dedicato.
