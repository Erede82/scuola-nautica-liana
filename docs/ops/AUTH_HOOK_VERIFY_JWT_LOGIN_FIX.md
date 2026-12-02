# Fix login staging — Hook requires authorization token

## Causa esatta (evidenza)

1. Custom Access Token Hook = Edge `auth-access-token-liana-pc`.
2. GoTrue lo invoca con **firma Standard Webhooks** (`AUTH_HOOK_SECRET`), **senza** `Authorization: Bearer` utente.
3. Il 02/12 il redeploy fail-closed è stato fatto **senza** `--no-verify-jwt`.
4. Con `verify_jwt=true` (default CLI) il gateway Edge richiede Authorization → Auth riceve fallimento Hook → client: `unexpected_failure` / `Hook requires authorization token`.
5. Probe staging: POST senza Authorization → `401 UNAUTHORIZED_NO_AUTH_HEADER`. Con Bearer anon si arriva al codice Hook (`invalid_hook_signature`), quindi il blocco è **prima** della logica fail-closed.
6. Storia: activate 27/11 usava esplicitamente `--no-verify-jwt` (`backups/staging_device_login_hook_edge_20261127T200244Z/APPLY_REPORT.md`).

**Non** è la logica NULL-expiry a bloccare il login iPhone: senza riga PC l’Hook restituisce i claims ordinari. Il login non raggiunge quel ramo.

## Correzione minima

- Redeploy **solo staging** della stessa function body (fail-closed invariato) con:
  `supabase functions deploy auth-access-token-liana-pc --project-ref bpnwxkhtyirivspbyabt --no-verify-jwt`
- Script pronto: `scripts/staging_redeploy_auth_hook_no_verify_jwt.sh --i-authorize-staging-only`
- `supabase/config.toml` documenta `verify_jwt = false` per questa function.

Non disabilitare l’Hook. Non ripristinare la vulnerabilità NULL-expiry. Non toccare produzione.

## Controlli QR preservati

Il body fail-closed (revoked / missing expiry / expired / idle expired → deny) resta nel source; il fix è solo il flag gateway.

## Rotazione credenziale tecnica staging

Account fittizio `.invalid` esposto accidentalmente: **non** stampare password.  
Procedura (solo dopo autorizzazione separata):

```bash
# TTY, password non echo / non nei log chat
python3 ../scuola_nautica_liana_tutor_ai/.local/comandante_staging/ensure_staging_student_login.py --set-password-stdin
```

Aggiorna solo `fake_users.json` locale + Auth staging. Nessun account cliente reale.
