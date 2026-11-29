# Staging prep — postazioni condivise (NON ESEGUITO)

Target: Supabase `bpnwxkhtyirivspbyabt`. Produzione `pklzvgpflvvuucdpzsga` **vietata**.
`school_kiosk` / `featureEnabled` restano **OFF** finché non autorizzati.

## Preflight (verificato in locale)

| Voce | Stato |
|---|---|
| Tabelle `school_workstations` / `_grants` / `_sessions` | Create da packet **b** staging |
| REVOKE anon/authenticated | Sì (solo service_role) |
| Predicato + Hook + Edge QR | Operativi staging |
| SQL nuovo obbligatorio | **NO** |
| Edge `school-workstation-admin` | Codice in `supabase/functions/` — **non deployato** |
| Edge `device-login-touch` | Codice in `supabase/functions/` — **non deployato** |
| Flutter Edge client | Default UI; gate OFF |

## Deploy controllato (quando autorizzato)

1. Backup Edge: copiare le 4 Edge QR + Hook attuali in `backups/…`.
2. Deploy solo staging: `school-workstation-admin`, `device-login-touch` (`--no-verify-jwt` come le altre device-login; auth interno).
3. Smoke: staff `list` → `create` → `claim` → `revoke`; touch Bearer; claim senza codice → 403.
4. Flutter: solo dopo smoke, build staging; **non** attivare `featureEnabled` senza OK titolare.
5. Non toccare produzione.

## Rollback

1. Disabilitare / rimuovere le due Edge nuove su staging (QR standard resta).
2. Soft-revoke eventuali postazioni create in collaudo (`status=revoked`).
3. Non droppare tabelle (tombstone / packet b).
4. Flutter: lasciare `featureEnabled=false` (già default).

## Limite touch

Touch autenticato può essere automatizzato da client compromesso fino a `expires_at` (TTL kiosk hard, tip. 120 min). Idle 15m non è prova di umanità; il tetto assoluto è `expires_at` + revoca + RLS.
