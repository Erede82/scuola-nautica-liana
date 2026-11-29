# QR Login — PC condivisi (school_kiosk) — design sicurezza

Stato: **DESIGN LOCALE CORRETTO**. `school_kiosk` resta **OFF**.  
Staging app: `2026.11.27.5`. Produzione `2026.11.22.11` invariata.  
Nessuna migrazione/deploy in questo documento.

## Correzione rispetto al draft precedente

**VIETATO** usare la sola assenza di riga in `device_login_pc_sessions` come prova
che la sessione sia un iPhone, se quella riga poteva essere stata cancellata.

Soluzione:

1. **Tombstone**: hard DELETE bloccato; solo `revoked_at`.
2. **Claim positivo** `liana_pc=true` (+ `liana_pc_session_id`) via Auth Hook su
   ogni emissione token quando esiste riga PC viva per `session_id`.
3. **Predicato** (`20261127b_…CORRECTED_DRAFT.sql`):
   - `liana_pc=true` senza riga valida → **DENY**;
   - match `session_id` su riga revocata/scaduta/idle/postazione morta → **DENY**;
   - senza claim e senza riga → personale/iPhone → autorizzazioni **esistenti**
     (`is_own_student` / `auth.uid()`), non TRUE universale;
   - PC vivo → ALLOW solo sulle risorse già autorizzate (AND, non OR).

## Session ID Auth

`device-login-exchange` già legge `session_id` dal JWT GoTrue e lo salva in
`auth_session_id`. Draft: fail-closed se assente; refresh finché compare `liana_pc`.

## Timeout

- Client: 15 min idle, avviso 13 min, Continua / Termina (guard + dialog).
- Server: `idle_expires_at` aggiornato solo da Edge autenticata; heartbeat non
  autenticato non allunga; predicato nega a scadenza anche con JWT firmato.

## Draft pronti (NON APPLICATI)

| File | Ruolo |
|---|---|
| `supabase/migrations_draft/20261127b_device_login_server_side_kill_CORRECTED_DRAFT.sql` | predicato + postazioni + anti hard-delete |
| `supabase/migrations_draft/20261127b_device_login_rls_rpc_wiring_DRAFT.sql` | AND su RLS/RPC |
| `supabase/functions_draft/auth-access-token-liana-pc/` | Auth Hook claim |
| `supabase/functions_draft/device-login-*/` | contratti create/exchange |
| `docs/DEVICE_LOGIN_PROTECTED_OBJECTS_MATRIX.md` | inventario deny/allow |
| UI dialog + admin page stub | `featureEnabled=false` |

Draft precedente `20261127_device_login_session_kill_workstations_DRAFT.sql`:
**SUPERSEDED** (fail-open).

## GO/NO-GO

**NO-GO** kiosk e **NO-GO** test remoti finché non c’è autorizzazione esplicita a
applicare SQL+Hook+Edge su staging e a eseguire la matrice API con account tecnici.
