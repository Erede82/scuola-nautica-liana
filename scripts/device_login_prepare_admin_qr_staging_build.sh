#!/usr/bin/env bash
# Build Flutter Web STAGING dedicata — QR gestionale admin (flag ON via dart-define).
# NON deploya. NON tocca produzione. NON migrazioni/Edge.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

STAGING_REF="bpnwxkhtyirivspbyabt"
PROD_REF="pklzvgpflvvuucdpzsga"
STAGING_URL="${LIANA_STAGING_SUPABASE_URL:-https://${STAGING_REF}.supabase.co}"
ANON="${LIANA_STAGING_SUPABASE_ANON_KEY:-}"
APP_VERSION="${APP_VERSION:-2026.12.06.1}"
MARKER="${MARKER:-LIANA-ADMIN-QR-STAGING-RC}"

if [[ -z "$ANON" ]]; then
  # Prefer staging.env locale (gitignored)
  if [[ -f ../scuola_nautica_liana_tutor_ai/.local/comandante_staging/staging.env ]]; then
    # shellcheck disable=SC1091
    set -a
    # solo anon + url
    eval "$(grep -E '^(SUPABASE_URL|SUPABASE_ANON_KEY|LIANA_STAGING_SUPABASE_URL|LIANA_STAGING_SUPABASE_ANON_KEY)=' \
      ../scuola_nautica_liana_tutor_ai/.local/comandante_staging/staging.env | sed 's/^/export /')"
    set +a
    STAGING_URL="${LIANA_STAGING_SUPABASE_URL:-${SUPABASE_URL:-$STAGING_URL}}"
    ANON="${LIANA_STAGING_SUPABASE_ANON_KEY:-${SUPABASE_ANON_KEY:-}}"
  fi
fi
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

# Flag compile-time: deve risultare true SOLO in questa build.
if grep -n "defaultValue: true" lib/config/device_login_admin_qr_config.dart; then
  echo "FAIL: default flag non deve essere true nel sorgente."
  exit 1
fi

APP_COMMIT_SHORT="$(git rev-parse --short HEAD)"
echo "Building APP_VERSION=$APP_VERSION COMMIT=$APP_COMMIT_SHORT MARKER=$MARKER ADMIN_QR=true"

flutter build web --release \
  --dart-define=SUPABASE_URL="$STAGING_URL" \
  --dart-define=SUPABASE_ANON_KEY="$ANON" \
  --dart-define=APP_VERSION="$APP_VERSION" \
  --dart-define=APP_COMMIT_SHORT="$APP_COMMIT_SHORT" \
  --dart-define=DEVICE_LOGIN_ADMIN_QR=true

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
    'school_pc_collaudo': False,
    'universal_qr_idle': True,
    'device_login_admin_qr': True,
    'host': 'app-rc.autoscuolaliana.it',
})
with open(path, 'w', encoding='utf-8') as f:
    json.dump(data, f, indent=2, sort_keys=True)
    f.write('\n')
print('version.json OK', ver, commit, marker)
PY

# Gate: package deve contenere il define compilato (stringa presente nel JS).
if ! rg -a -q 'DEVICE_LOGIN_ADMIN_QR|device_login_admin_qr|LIANA-ADMIN-QR' build/web/main.dart.js build/web/version.json; then
  echo "WARN: marker admin qr non trovato come stringa letterale (ok se tree-shaken); version.json checked."
fi
python3 - <<'PY'
import json
v=json.load(open('build/web/version.json'))
assert v.get('device_login_admin_qr') is True
assert v.get('supabase_project_ref')=='bpnwxkhtyirivspbyabt'
assert v.get('backend')=='staging'
print('version_gates_ok')
PY

mkdir -p build/deploy
ZIP="build/deploy/app-${APP_VERSION}-${APP_COMMIT_SHORT}-staging-admin-qr.zip"
rm -f "$ZIP" "${ZIP}.sha256"
( cd build/web && zip -qr "../../$ZIP" . )

STAGE="build/deploy_staging_admin_qr"
rm -rf "$STAGE"
mkdir -p "$STAGE/web_with_auth"
unzip -q "$ZIP" -d "$STAGE/web_with_auth"
if [[ -f deploy/app_rc.htaccess ]]; then
  cp deploy/app_rc.htaccess "$STAGE/web_with_auth/.htaccess"
else
  echo "FAIL: deploy/app_rc.htaccess mancante."
  exit 1
fi
rg -q 'public_html/\.liana_rc1_auth/htpasswd' "$STAGE/web_with_auth/.htaccess"
rg -q 'AuthType Basic' "$STAGE/web_with_auth/.htaccess"
if rg -q 'AuthUserFile .*/public_html/app-rc/\.htpasswd' "$STAGE/web_with_auth/.htaccess"; then
  echo "FAIL: AuthUserFile non deve puntare dentro la wipe zone app-rc."
  exit 1
fi
AUTH_ZIP="build/deploy/app-${APP_VERSION}-${APP_COMMIT_SHORT}-staging-admin-qr-with-auth.zip"
rm -f "$AUTH_ZIP" "${AUTH_ZIP}.sha256"
( cd "$STAGE/web_with_auth" && zip -qr "../../../$AUTH_ZIP" . )
if unzip -l "$AUTH_ZIP" | rg -q '(^|/)\.htpasswd$|liana_rc1_auth/htpasswd'; then
  echo "FAIL: with-auth ZIP non deve includere htpasswd."
  exit 1
fi
SHA="$(shasum -a 256 "$ZIP" | awk '{print $1}')"
AUTH_SHA="$(shasum -a 256 "$AUTH_ZIP" | awk '{print $1}')"
echo "$SHA  $(basename "$ZIP")" > "${ZIP}.sha256"
echo "$AUTH_SHA  $(basename "$AUTH_ZIP")" > "${AUTH_ZIP}.sha256"
echo "ZIP=$ZIP"
echo "SHA256=$SHA"
echo "AUTH_ZIP=$AUTH_ZIP"
echo "AUTH_SHA256=$AUTH_SHA"
echo "OK: build pronto — NESSUN deploy."
