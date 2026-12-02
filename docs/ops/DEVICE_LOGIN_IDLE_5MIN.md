# Idle sessione PC QR: 10m → 5m (avviso a 4m)

## Regola

| Ambito | Valore |
|--------|--------|
| Idle PC QR | **5 minuti** |
| Avviso UI | **4 minuti** di inattività |
| Logout obbligatorio | allo scadere dei **5 minuti** |
| Rientro | solo nuovo QR (nessun auto-rejoin) |
| Tetto assoluto PC | **12 ore** (invariato) |
| Sessione iPhone | **nessun** idle 5m; standby non logout |
| Login email/password **desktop web** | stesso idle locale 4/5 (solo browser; senza riga PC / senza touch Edge) |

## Definizione di attività (prolunga idle)

**Contano** (client → `noteActivity` → Edge `device-login-touch`):
- `onPointerDown` / `onPointerSignal` su `SchoolPcSessionChrome`
- conferma «Continua a studiare» sull’avviso

**Non contano** (non chiamano touch / non riprogrammano idle da soli):
- poll revoca (`device-login-revoke` status, ogni 8s)
- refresh JWT / `refreshSession`
- heartbeat o timer Flutter
- autosave / polling risposte quiz
- semplice permanenza della pagina aperta
- richieste background senza interazione utente

Touch server richiede JWT con claim `liana_pc`, match `auth_session_id`, ownership e sessione non scaduta/revocata. Rate limit ~20–25s. Un client compromesso può ancora simulare touch fino al tetto 12h: la mitigazione resta absolute TTL + revoca + fail-closed NULL expiry.

## Componenti patchati (locale)

- `supabase/functions/device-login-exchange` — `idle_expires_at` iniziale 5m
- `supabase/functions/device-login-touch` — `IDLE_MS` 5m
- `lib/services/device_login_pc_session_guard.dart` — default 5m / warning 1m → avviso 4m
- `lib/pages/collega_computer_page.dart` — testo hint
- test contratto / guard / dialog / collega

**Non modificati:** Auth Hook body, SQL/RLS, create/approve/revoke (salvo idle letto da DB), login iPhone, Quiz ministeriali, Contabilità.

## Piano deploy STAGING (solo dopo autorizzazione)

1. Backup Edge live exchange+touch (download) in `backups/staging_idle_5min_<UTC>/`.
2. Assert target `bpnwxkhtyirivspbyabt`.
3. `./scripts/staging_redeploy_device_login_idle_5min.sh --i-authorize-staging-only`
4. Smoke: exchange crea `idle_expires_at` ≈ now+5m; touch estende di 5m capped a 12h.
5. Collaudo iPhone→Mac: avviso ~4m, logout ~5m, iPhone resta loggato, refresh PC non rientra.
6. Solo dopo GO: piano produzione separato (non in questo documento operativo senza nuova auth).

## Rollback

Rideployare da backup i file Edge exchange+touch con idle 10m; FE hint opzionale con package successivo. Nessuna migrazione DB da invertire.

## Frontend

Il package Flutter deve includere timer 4/5 e testo 5m. Deploy FE è **separato** e richiede autorizzazione esplicita (qui solo predisposizione locale).
