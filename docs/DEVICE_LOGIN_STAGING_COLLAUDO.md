# Device Login QR — staging (NON deploy automatico)

Produzione `2026.11.22.11` invariata. Nessun apply/deploy senza autorizzazione titolare.

## Artefatti pronti

| Artefatto | Path |
|-----------|------|
| Migrazione SQL (draft) | `supabase/migrations_draft/20261123_device_login_challenges_READY.sql` |
| Edge create | `supabase/functions/device-login-create/` |
| Edge approve | `supabase/functions/device-login-approve/` |
| Edge exchange | `supabase/functions/device-login-exchange/` |
| Edge revoke | `supabase/functions/device-login-revoke/` |

## Secret `DEVICE_LOGIN_PEPPER`

1. Generare offline: `openssl rand -hex 32`
2. Impostare **solo** come secret Edge sul progetto **staging** (`bpnwxkhtyirivspbyabt`), mai in client / git / report.
3. Stesso pepper su tutte e 4 le functions.
4. Non riusare pepper di altri ambienti.

## Sequenza autorizzata (quando il titolare dice GO)

1. Copiare la draft in `supabase/migrations/` **solo** sul branch/worktree staging, oppure applicare via SQL Editor staging.
2. Verificare `supabase migration list` sul progetto staging (ref staging, non prod).
3. Deploy Edge staging + set secret `DEVICE_LOGIN_PEPPER`.
4. Build PWA staging:

```bash
cd scuola_nautica_liana_integrazione_post_live
flutter build web --release \
  --dart-define=SUPABASE_URL=https://bpnwxkhtyirivspbyabt.supabase.co \
  --dart-define=SUPABASE_ANON_KEY=<ANON_STAGING>
```

5. Deploy PWA **solo** su `app-rc` / staging autorizzato — mai su `app.autoscuolaliana.it` senza GO produzione.

## Collaudo iPhone ↔ PC

1. PC staging: Accedi → Accedi con QR Code → QR + «In attesa».
2. iPhone (Safari e PWA): Account → Collega un computer → Apri scanner.
3. Conferma esplicita con label computer → PC apre Home.
4. Fallback: nega fotocamera → codice manuale.
5. QR scaduto (>90s), annulla, secret/PC sbagliato, doppio exchange.
6. Allievo pending / staff: devono fallire.
7. Revoca dal telefono → PC logout entro ~8s; iPhone resta loggato.
8. Postazione scuola: **DISABILITATA** in UI finché la revoca non invalida le risorse oltre al logout client (JWT può restare valido fino a expiry).
9. Progressi quiz invariati; Instant navigation ok.

## Limiti conosciuti (onesti)

- Revoca: registry + best-effort delete sessione GoTrue; access JWT può restare valido fino a expiry → non dichiarare revoca immediata server-side.
- Modalità «Computer della scuola» non abilitata per collaudo finché non c’è protezione effettiva post-revoca/timeout.
- PWA iOS: possibili freeze fotocamera WebKit; fallback codice obbligatorio.
- `generateLink` Admin non invia email; non usare `signInWithOtp` client-side per questo flusso.
- Basic Auth staging: PC e iPhone devono superare il gate; fotocamera richiede HTTPS + permesso Safari/PWA.
