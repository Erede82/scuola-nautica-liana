#!/usr/bin/env bash
# Build Flutter Web STAGING — QR universale + idle 8/10.
# NON deploya. NON tocca produzione. NON migrazioni/Edge.
# school_kiosk / SCHOOL_PC_COLLAUDO: OFF (gate permanente false).
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

STAGING_REF="bpnwxkhtyirivspbyabt"
PROD_REF="pklzvgpflvvuucdpzsga"
STAGING_URL="${LIANA_STAGING_SUPABASE_URL:-https://${STAGING_REF}.supabase.co}"
ANON="${LIANA_STAGING_SUPABASE_ANON_KEY:-}"
APP_VERSION="${APP_VERSION:-2026.11.27.7}"
MARKER="${MARKER:-LIANA-UNIVERSAL-QR-IDLE-STAGING-RC}"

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
echo "Building APP_VERSION=$APP_VERSION COMMIT=$APP_COMMIT_SHORT MARKER=$MARKER"

flutter build web --release \
  --dart-define=SUPABASE_URL="$STAGING_URL" \
  --dart-define=SUPABASE_ANON_KEY="$ANON" \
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
    'school_pc_collaudo': False,
    'universal_qr_idle': True,
    'host': 'app-rc.autoscuolaliana.it',
})
with open(path, 'w', encoding='utf-8') as f:
    json.dump(data, f, indent=2, sort_keys=True)
    f.write('\n')
print('version.json OK', ver, commit, marker)
PY

mkdir -p build/deploy
ZIP="build/deploy/app-${APP_VERSION}-${APP_COMMIT_SHORT}-staging-universal-qr-idle.zip"
rm -f "$ZIP" "${ZIP}.sha256"
( cd build/web && zip -qr "../../$ZIP" . )
# Basic Auth: htpasswd NON nello ZIP. AuthUserFile stabile FUORI da app-rc:
#   /home/.../public_html/.liana_rc1_auth/htpasswd
# Overlay with-auth = deploy/app_rc.htaccess (punta al path stabile) + build.
STAGE="build/deploy_staging_universal_qr_idle"
rm -rf "$STAGE"
mkdir -p "$STAGE/web_with_auth"
unzip -q "$ZIP" -d "$STAGE/web_with_auth"
if [[ -f deploy/app_rc.htaccess ]]; then
  cp deploy/app_rc.htaccess "$STAGE/web_with_auth/.htaccess"
else
  echo "FAIL: deploy/app_rc.htaccess mancante (AuthUserFile stabile)."
  exit 1
fi
# Gate: AuthUserFile stabile; .htpasswd NON nel package
rg -q 'public_html/\.liana_rc1_auth/htpasswd' "$STAGE/web_with_auth/.htaccess"
rg -q 'AuthType Basic' "$STAGE/web_with_auth/.htaccess"
if rg -q 'AuthUserFile .*/public_html/app-rc/\.htpasswd' "$STAGE/web_with_auth/.htaccess"; then
  echo "FAIL: AuthUserFile non deve puntare dentro la wipe zone app-rc."
  exit 1
fi
if unzip -l "$ZIP" | rg -q '\.htpasswd|liana_rc1_auth'; then
  echo "FAIL: lo ZIP pubblico non deve contenere htpasswd/secrets."
  exit 1
fi
AUTH_ZIP="build/deploy/app-${APP_VERSION}-${APP_COMMIT_SHORT}-staging-universal-qr-idle-with-auth.zip"
rm -f "$AUTH_ZIP" "${AUTH_ZIP}.sha256"
( cd "$STAGE/web_with_auth" && zip -qr "../../../$AUTH_ZIP" . )
if unzip -l "$AUTH_ZIP" | rg -q '(^|/)\.htpasswd$|liana_rc1_auth/htpasswd'; then
  echo "FAIL: with-auth ZIP non deve includere il file htpasswd."
  exit 1
fi
test -f "$STAGE/web_with_auth/.htaccess"
SHA="$(shasum -a 256 "$ZIP" | awk '{print $1}')"
AUTH_SHA="$(shasum -a 256 "$AUTH_ZIP" | awk '{print $1}')"
echo "$SHA  $(basename "$ZIP")" > "${ZIP}.sha256"
echo "$AUTH_SHA  $(basename "$AUTH_ZIP")" > "${AUTH_ZIP}.sha256"
echo "ZIP=$ZIP"
echo "SHA256=$SHA"
echo "AUTH_ZIP=$AUTH_ZIP"
echo "AUTH_SHA256=$AUTH_SHA"
echo "OK: build pronto — NESSUN deploy."
echo "NOTE: htpasswd stabile fuori wipe zone; post-deploy obbligatorio:"
echo "  scripts/app_rc_post_deploy_basic_auth_gate.sh"
echo "  (se FAIL: ripristinare via scripts/app_rc_basic_auth_restore_htpasswd.sh su dominio autoscuolaliana.it)"
