#!/usr/bin/env bash
# Gate obbligatorio pre-deploy STAGING. Exit ≠0 → deploy vietato.
# NON deploya. NON tocca produzione.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

STAGING_REF="bpnwxkhtyirivspbyabt"
PROD_REF="pklzvgpflvvuucdpzsga"
FAIL=0
REPORT_DIR="${REPORT_DIR:-backups/release_gate_$(date -u +%Y%m%dT%H%M%SZ)}"
mkdir -p "$REPORT_DIR"

log() { echo "$*" | tee -a "$REPORT_DIR/gate.log"; }
fail() { log "FAIL: $*"; FAIL=1; }

log "=== RELEASE GATE STAGING ==="
log "cwd=$ROOT report=$REPORT_DIR"

# 1) Ambiente
if [[ "${LIANA_STAGING_SUPABASE_URL:-}" == *"$PROD_REF"* ]]; then
  fail "SUPABASE_URL punta a produzione"
fi
if [[ -n "${LIANA_STAGING_SUPABASE_URL:-}" && "${LIANA_STAGING_SUPABASE_URL}" != *"$STAGING_REF"* ]]; then
  fail "SUPABASE_URL non staging ($STAGING_REF)"
fi

# 2) Analyze: errori (error •) bloccano; info ok
log "--- flutter analyze ---"
set +e
flutter analyze >"$REPORT_DIR/analyze.out" 2>&1
ANALYZE_RC=$?
set -e
rg -n 'error •' "$REPORT_DIR/analyze.out" >"$REPORT_DIR/analyze_errors.txt" || true
if [[ -s "$REPORT_DIR/analyze_errors.txt" ]]; then
  fail "flutter analyze ha errori"
  head -20 "$REPORT_DIR/analyze_errors.txt" | tee -a "$REPORT_DIR/gate.log"
elif [[ $ANALYZE_RC -ne 0 ]]; then
  # analyze può uscire 1 solo per info; se non ci sono error • continua
  if rg -q 'error •' "$REPORT_DIR/analyze.out"; then
    fail "flutter analyze exit $ANALYZE_RC con errori"
  else
    log "analyze exit=$ANALYZE_RC senza error • → OK (info ammessi)"
  fi
else
  log "analyze OK"
fi

# 3) Test critici anti-regressione
log "--- test critici ---"
CRITICAL_TESTS=(
  test/ios_touch_capri_bugfix_test.dart
  test/ios_status_sentinel_test.dart
  test/ios_pwa_safe_padding_test.dart
  test/anti_regression_layout_nav_test.dart
  test/backoffice_mobile_nav_ui_test.dart
  test/backoffice_section_bar_nav_ui_test.dart
  test/device_login_qr_race_guard_test.dart
  test/device_login_student_access_test.dart
  test/device_login_pc_session_guard_test.dart
  test/accedi_da_pc_page_test.dart
)
set +e
flutter test "${CRITICAL_TESTS[@]}" >"$REPORT_DIR/critical_tests.out" 2>&1
TEST_RC=$?
set -e
if [[ $TEST_RC -ne 0 ]]; then
  fail "test critici falliti (rc=$TEST_RC)"
  tail -40 "$REPORT_DIR/critical_tests.out" | tee -a "$REPORT_DIR/gate.log"
else
  log "test critici PASS"
fi

# 4) Contratti HTML/sorgente (ripetuti dai test, ma espliciti)
if rg -q 'viewport-fit=cover' web/index.html; then
  fail "web/index.html contiene viewport-fit=cover"
fi
if ! rg -q 'top: false' lib/pages/admin_home_page.dart; then
  fail "AdminHome senza SafeArea(top: false)"
fi
if rg -q 'ListenableBuilder' lib/widgets/device_login/school_pc_session_chrome.dart; then
  fail "SchoolPcSessionChrome ha ListenableBuilder (regressione perf)"
fi

# 5) QR E2E reale dispositivi
# Il coordinatore non può completare iPhone→Mac senza hardware titolare.
log "QR_E2E_STATUS=COLLAUDO_MANUALE_PENDENTE"
echo "COLLAUDO_MANUALE_PENDENTE" >"$REPORT_DIR/qr_e2e_status.txt"
if [[ "${ALLOW_STAGING_WITHOUT_QR_E2E:-}" != "1" ]]; then
  fail "QR E2E dispositivi non confermato — impostare ALLOW_STAGING_WITHOUT_QR_E2E=1 solo per publish staging collaudo UI (non prod)"
fi

# 6) Artefatto (se passato)
if [[ -n "${RELEASE_ZIP:-}" ]]; then
  if [[ ! -f "$RELEASE_ZIP" ]]; then
    fail "RELEASE_ZIP mancante: $RELEASE_ZIP"
  else
    SHA_FILE="${RELEASE_ZIP}.sha256"
    if [[ -f "$SHA_FILE" ]]; then
      EXPECT="$(awk '{print $1}' "$SHA_FILE")"
      GOT="$(shasum -a 256 "$RELEASE_ZIP" | awk '{print $1}')"
      if [[ "$EXPECT" != "$GOT" ]]; then
        fail "SHA256 mismatch artefatto"
      else
        log "SHA256 OK $GOT"
      fi
    else
      fail "manca $SHA_FILE"
    fi
    # version.json nel zip
    unzip -p "$RELEASE_ZIP" version.json >"$REPORT_DIR/zip_version.json" 2>/dev/null || fail "version.json assente nello ZIP"
    if [[ -f "$REPORT_DIR/zip_version.json" ]]; then
      REF="$(python3 -c "import json;print(json.load(open('$REPORT_DIR/zip_version.json')).get('supabase_project_ref',''))")"
      BACKEND="$(python3 -c "import json;print(json.load(open('$REPORT_DIR/zip_version.json')).get('backend',''))")"
      if [[ "$REF" == *"$PROD_REF"* || "$BACKEND" == "production" ]]; then
        fail "ZIP punta a produzione — vietato per staging gate"
      fi
      if rg -q 'viewport-fit=cover' <(unzip -p "$RELEASE_ZIP" index.html 2>/dev/null || true); then
        fail "ZIP index.html ha ancora viewport-fit=cover"
      fi
    fi
  fi
fi

if [[ $FAIL -ne 0 ]]; then
  log "GATE_BLOCK — deploy vietato"
  exit 1
fi
log "GATE_PASS"
exit 0
