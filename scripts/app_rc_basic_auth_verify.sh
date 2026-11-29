#!/usr/bin/env bash
# Verifica Basic Auth su app-rc SENZA stampare password/hash.
# Exit 0 solo se: no-cred=401, bad=401, good=200, version/marker attesi (opz.).
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
GATE_DIR="${LIANA_RC1_GATE_DIR:-$ROOT/../scuola_nautica_liana_integrazione_post_live/.local_fase12g/rc1_hostinger}"
# Fallback se repo sibling path differs
if [[ ! -f "$GATE_DIR/gate_password.txt" ]]; then
  GATE_DIR="/Users/vincentlomiento/scuola_nautica_liana/scuola_nautica_liana_integrazione_post_live/.local_fase12g/rc1_hostinger"
fi
URL="${LIANA_APP_RC_URL:-https://app-rc.autoscuolaliana.it}"
EXPECT_VERSION="${EXPECT_VERSION:-}"
EXPECT_MARKER="${EXPECT_MARKER:-}"

python3 - "$GATE_DIR" "$URL" "$EXPECT_VERSION" "$EXPECT_MARKER" <<'PY'
import base64, json, sys, urllib.request
from pathlib import Path
gate, url, exp_ver, exp_marker = sys.argv[1:5]
user = (Path(gate) / "gate_user.txt").read_text().strip()
pw = (Path(gate) / "gate_password.txt").read_text().rstrip("\n")

def probe(path, password=None):
    headers = {}
    if password is not None:
        token = base64.b64encode(f"{user}:{password}".encode()).decode()
        headers["Authorization"] = f"Basic {token}"
    req = urllib.request.Request(url.rstrip("/") + path, headers=headers)
    try:
        with urllib.request.urlopen(req, timeout=25) as r:
            return r.status, r.read().decode()
    except Exception as e:
        body = e.read().decode() if hasattr(e, "read") else ""
        return getattr(e, "code", 0), body

c0, _ = probe("/version.json")
c1, _ = probe("/version.json", "definitely-wrong")
c2, body = probe("/version.json", pw)
print(f"no_cred={c0} bad_cred={c1} good_cred={c2}")
ok = c0 == 401 and c1 == 401 and c2 == 200
if c2 == 200:
    v = json.loads(body)
    print(f"live_version={v.get('app_version')} marker={v.get('marker')}")
    if exp_ver and v.get("app_version") != exp_ver:
        ok = False
        print("FAIL version mismatch")
    if exp_marker and v.get("marker") != exp_marker:
        ok = False
        print("FAIL marker mismatch")
raise SystemExit(0 if ok else 1)
PY
