#!/usr/bin/env bash
# Redeploy STAGING exchange+touch con idle PC QR 5 minuti.
# NON tocca produzione. NON deploya Flutter. NON applica SQL.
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
bash "$ASSERT" "$STAGING_REF"
if [[ "${SUPABASE_PROJECT_REF:-$STAGING_REF}" == "$PROD_REF" ]]; then
  echo "ABORT: produzione"
  exit 12
fi

# Preflight: body deve già essere 5m in source locale
grep -q 'IDLE_MS = 5 \* 60_000' supabase/functions/device-login-touch/index.ts
grep -q 'Date.now() + 5 \* 60_000' supabase/functions/device-login-exchange/index.ts
grep -q '12 \* 60 \* 60_000' supabase/functions/device-login-exchange/index.ts

TS="$(date -u +%Y%m%dT%H%M%SZ)"
BK="$ROOT/backups/staging_idle_5min_${TS}"
mkdir -p "$BK/edge_source_local"
cp -a supabase/functions/device-login-touch "$BK/edge_source_local/"
cp -a supabase/functions/device-login-exchange "$BK/edge_source_local/"
supabase functions list --project-ref "$STAGING_REF" | tee "$BK/functions_list_pre.txt"
cat > "$BK/ROLLBACK.md" <<EOF
# Rollback idle 5m → 10m (staging only)
1. Ripristinare body idle 10m su exchange+touch (da backup pre-change o git).
2. supabase functions deploy device-login-exchange --project-ref $STAGING_REF
3. supabase functions deploy device-login-touch --project-ref $STAGING_REF
EOF
echo "backup_dir=$BK" | tee "$BK/PREFLIGHT.txt"

echo "Deploy device-login-exchange + device-login-touch → $STAGING_REF"
supabase functions deploy device-login-exchange --project-ref "$STAGING_REF"
supabase functions deploy device-login-touch --project-ref "$STAGING_REF"

supabase functions list --project-ref "$STAGING_REF" | tee "$BK/functions_list_post.txt"
echo "OK: idle 5m Edge staging. Frontend package separato. Auth Hook / SQL non toccati."
echo "POST-CHECK: idle_expires_at ~5m su nuovo exchange; collaudo avviso 4m / logout 5m."
