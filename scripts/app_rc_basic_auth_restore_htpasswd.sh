#!/usr/bin/env bash
# Ripristina htpasswd STABILE fuori dalla document root di app-rc (no regen password).
# Destinazione: public_html/.liana_rc1_auth/htpasswd
# Richiede TUS sul dominio autoscuolaliana.it (non app-rc):
#   LIANA_TUS_URL / LIANA_TUS_AUTH / LIANA_TUS_REST
# NON stampa segreti.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
GATE_DIR="${LIANA_RC1_GATE_DIR:-/Users/vincentlomiento/scuola_nautica_liana/scuola_nautica_liana_integrazione_post_live/.local_fase12g/rc1_hostinger}"
LINE="$GATE_DIR/htpasswd_line.txt"
test -f "$LINE"
# Relative to autoscuolaliana.it document root (public_html)
DEST="${LIANA_HTPASSWD_DEST:-.liana_rc1_auth/htpasswd}"
DENY_HTACCESS_DEST=".liana_rc1_auth/.htaccess"

if [[ -z "${LIANA_TUS_URL:-}" || -z "${LIANA_TUS_AUTH:-}" || -z "${LIANA_TUS_REST:-}" ]]; then
  echo "FAIL: impostare LIANA_TUS_URL / LIANA_TUS_AUTH / LIANA_TUS_REST"
  echo "NOTE: usare generate-upload-url per domain=autoscuolaliana.it (percorso stabile)."
  exit 1
fi

# Guard: URL deve puntare al sito principale (public_html), non solo app-rc.
if [[ "$LIANA_TUS_URL" != *"/public_html"* && "${LIANA_TUS_ALLOW_APP_RC:-}" != "1" ]]; then
  echo "FAIL: TUS URL non sembra relativo a public_html del dominio principale."
  echo "Usare hosting_files_generate-upload-url domain=autoscuolaliana.it"
  exit 1
fi

TMP=$(mktemp)
DENY=$(mktemp)
umask 077
python3 - "$LINE" "$TMP" "$DENY" <<'PY'
from pathlib import Path
import sys
line = Path(sys.argv[1]).read_text().strip() + "\n"
Path(sys.argv[2]).write_text(line)
assert line.split(":", 1)[0] == "rc1-collaudo"
Path(sys.argv[3]).write_text("Require all denied\n")
print("payload_bytes", len(line.encode()))
PY

tus_put() {
  local FILE="$1" DEST_PATH="$2"
  local SIZE
  SIZE=$(stat -f%z "$FILE" 2>/dev/null || stat -c%s "$FILE")
  curl --http1.1 -sS -o /dev/null -X POST "${LIANA_TUS_URL}/${DEST_PATH}?override=true" \
    -H "X-Auth: ${LIANA_TUS_AUTH}" \
    -H "X-Auth-Rest: ${LIANA_TUS_REST}" \
    -H "Tus-Resumable: 1.0.0" \
    -H "Upload-Length: ${SIZE}" \
    -H "Upload-Offset: 0"
  curl --http1.1 -sS -D /tmp/liana_htpasswd_patch.hdr -o /dev/null -X PATCH "${LIANA_TUS_URL}/${DEST_PATH}?override=true" \
    -H "X-Auth: ${LIANA_TUS_AUTH}" \
    -H "X-Auth-Rest: ${LIANA_TUS_REST}" \
    -H "Tus-Resumable: 1.0.0" \
    -H "Content-Type: application/offset+octet-stream" \
    -H "Upload-Offset: 0" \
    --data-binary @"${FILE}"
  local OFF
  OFF=$(rg -i '^Upload-Offset:' /tmp/liana_htpasswd_patch.hdr | tail -1 | awk '{print $2}' | tr -d '\r')
  test "$OFF" = "$SIZE"
}

tus_put "$TMP" "$DEST"
tus_put "$DENY" "$DENY_HTACCESS_DEST"
rm -f "$TMP" "$DENY"
echo "OK: htpasswd stabile ripristinato ($DEST). Eseguire scripts/app_rc_basic_auth_verify.sh"
