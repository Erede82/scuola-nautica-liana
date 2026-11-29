#!/usr/bin/env bash
# Gate post-deploy app-rc: verifica Basic Auth e AuthUserFile stabile.
# Exit 0 solo se:
#   - .htaccess live punta al path stabile fuori dalla wipe zone
#   - no-cred=401, bad-cred=401, good-cred=200
#   - version/marker attesi (se impostati)
# NON stampa password/hash. NON modifica Flutter/Supabase.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
STABLE_MARKER='public_html/.liana_rc1_auth/htpasswd'
EXPECT_VERSION="${EXPECT_VERSION:-}"
EXPECT_MARKER="${EXPECT_MARKER:-}"

echo "=== Post-deploy Basic Auth gate (app-rc) ==="

# 1) AuthUserFile must be stable path (via Hostinger MCP content preferred;
#    fallback: refuse if local canonical deploy/app_rc.htaccess drifted).
HT="$ROOT/deploy/app_rc.htaccess"
test -f "$HT"
rg -q "$STABLE_MARKER" "$HT" || {
  echo "FAIL: deploy/app_rc.htaccess non punta al path stabile ($STABLE_MARKER)"
  exit 1
}
rg -q 'AuthType Basic' "$HT"
rg -q 'Require valid-user' "$HT"
# Must NOT point inside wipe zone as sole AuthUserFile
if rg -q 'AuthUserFile .*/public_html/app-rc/\.htpasswd' "$HT"; then
  echo "FAIL: AuthUserFile ancora dentro app-rc (wipe zone)."
  exit 1
fi
echo "canonical_htaccess=OK"

# 2) HTTP verify (correct / wrong / none)
EXPECT_VERSION="$EXPECT_VERSION" EXPECT_MARKER="$EXPECT_MARKER" \
  "$ROOT/scripts/app_rc_basic_auth_verify.sh"
echo "http_verify=OK"
echo "GATE_PASS"
