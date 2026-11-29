#!/usr/bin/env bash
# Build Flutter Web STAGING per collaudo PC condivisi.
# NON deploya. NON tocca produzione. NON migrazioni/Edge.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

STAGING_REF="bpnwxkhtyirivspbyabt"
PROD_REF="pklzvgpflvvuucdpzsga"
STAGING_URL="${LIANA_STAGING_SUPABASE_URL:-https://${STAGING_REF}.supabase.co}"
ANON="${LIANA_STAGING_SUPABASE_ANON_KEY:-}"
APP_VERSION="${APP_VERSION:-2026.11.27.6}"
MARKER="${MARKER:-LIANA-SCHOOL-PC-COLLAUDO-PREP}"

if [[ -z "$ANON" ]]; then
  echo "FAIL: impostare LIANA_STAGING_SUPABASE_ANON_KEY (anon staging)."
  exit 1
fi
if [[ "$STAGING_URL" == *"$PROD_REF"* ]]; then
  echo "FAIL: URL produzione — ABORT."
  exit 1
fi
if [[ "$STAGING_URL" != *"$STAGING_REF"* ]]; then
  echo "FAIL: URL non staging ($STAGING_REF) — ABORT."
  exit 1
fi

APP_COMMIT_SHORT="$(git rev-parse --short HEAD)"
echo "Building staging collaudo APP_VERSION=$APP_VERSION COMMIT=$APP_COMMIT_SHORT MARKER=$MARKER"

flutter build web --release \
  --dart-define=SUPABASE_URL="$STAGING_URL" \
  --dart-define=SUPABASE_ANON_KEY="$ANON" \
  --dart-define=SCHOOL_PC_COLLAUDO=true \
  --dart-define=APP_VERSION="$APP_VERSION" \
  --dart-define=APP_COMMIT_SHORT="$APP_COMMIT_SHORT"

VERSION_JSON="$ROOT/build/web/version.json"
BUILT_AT="$(date -u +"%Y-%m-%dT%H:%M:%SZ")"
python3 - "$VERSION_JSON" "$APP_VERSION" "$APP_COMMIT_SHORT" "$BUILT_AT" "$MARKER" "$STAGING_REF" <<'PY'
import json, sys
path, ver, commit, built_at, marker, ref = sys.argv[1:7]
with open(path, encoding='utf-8') as f:
    data = json.load(f)
data.update({
    'app_version': ver,
    'commit': commit,
    'built_at': built_at,
    'marker': marker,
    'backend': 'staging',
    'supabase_project_ref': ref,
    'school_pc_collaudo': True,
    'host': 'app-rc.autoscuolaliana.it',
})
with open(path, 'w', encoding='utf-8') as f:
    json.dump(data, f, indent=2, sort_keys=True)
    f.write('\n')
print('version.json OK', ver, commit, marker)
PY

mkdir -p build/deploy
ZIP="build/deploy/app-${APP_VERSION}-${APP_COMMIT_SHORT}.zip"
rm -f "$ZIP" "${ZIP}.sha256"
( cd build/web && zip -qr "../../$ZIP" . )
SHA="$(shasum -a 256 "$ZIP" | awk '{print $1}')"
echo "$SHA  $(basename "$ZIP")" > "${ZIP}.sha256"
echo "ZIP=$ZIP"
echo "SHA256=$SHA"
echo "OK: build pronto — NESSUN deploy eseguito."
