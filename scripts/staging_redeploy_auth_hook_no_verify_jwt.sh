#!/usr/bin/env bash
# Redeploy Auth Hook staging CON --no-verify-jwt, preservando fail-closed QR.
# NON tocca produzione. NON deploya Flutter.
# Eseguire SOLO con autorizzazione esplicita del titolare.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"
STAGING_REF="bpnwxkhtyirivspbyabt"
PROD_REF="pklzvgpflvvuucdpzsga"
ASSERT="$ROOT/../scuola_nautica_liana_tutor_ai/.local/comandante_staging/assert_staging_target.sh"

if [[ "${1:-}" != "--i-authorize-staging-only" ]]; then
  echo "ABORT: passare --i-authorize-staging-only dopo autorizzazione titolare."
  exit 2
fi
if [[ ! -x "$ASSERT" && -f "$ASSERT" ]]; then
  chmod +x "$ASSERT" || true
fi
bash "$ASSERT" "$STAGING_REF"

# Guardia hard: rifiuta se qualcuno passa ref produzione
if [[ "${SUPABASE_PROJECT_REF:-$STAGING_REF}" == "$PROD_REF" ]]; then
  echo "ABORT: produzione"
  exit 12
fi

echo "Deploy auth-access-token-liana-pc → $STAGING_REF (--no-verify-jwt)"
supabase functions deploy auth-access-token-liana-pc \
  --project-ref "$STAGING_REF" \
  --no-verify-jwt

echo "OK: Hook redeployed with verify_jwt disabled; fail-closed body invariato nel source."
echo "POST-CHECK: login email/password staging; probe senza Authorization non deve essere UNAUTHORIZED_NO_AUTH_HEADER."
