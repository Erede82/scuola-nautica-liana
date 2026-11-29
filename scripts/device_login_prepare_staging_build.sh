#!/usr/bin/env bash
# Prepara build Flutter Web per collaudo QR Login su STAGING.
# NON applica migrazioni, NON deploya Edge, NON deploya PWA.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

STAGING_REF="bpnwxkhtyirivspbyabt"
STAGING_URL="${LIANA_STAGING_SUPABASE_URL:-https://${STAGING_REF}.supabase.co}"
ANON="${LIANA_STAGING_SUPABASE_ANON_KEY:-}"

if [[ -z "$ANON" ]]; then
  echo "FAIL: impostare LIANA_STAGING_SUPABASE_ANON_KEY (anon staging, non service_role)."
  exit 1
fi

if [[ "$STAGING_URL" == *"pklzvgpflvvuucdpzsga"* ]]; then
  echo "FAIL: URL punta a produzione — ABORT."
  exit 1
fi

echo "Preflight: migration draft presente?"
test -f supabase/migrations_draft/20261123_device_login_challenges_READY.sql
echo "Preflight: Edge functions presenti?"
test -d supabase/functions/device-login-create
test -d supabase/functions/device-login-approve
test -d supabase/functions/device-login-exchange
test -d supabase/functions/device-login-revoke

echo "Test locali device-login..."
flutter test test/device_login_challenge_memory_test.dart test/device_login_security_contract_test.dart

echo "Build web staging (nessun upload)..."
flutter build web --release \
  --dart-define=SUPABASE_URL="$STAGING_URL" \
  --dart-define=SUPABASE_ANON_KEY="$ANON"

echo "OK: build in build/web — deploy solo con autorizzazione titolare."
echo "Ricorda: applicare migrazione + Edge + DEVICE_LOGIN_PEPPER PRIMA del collaudo live."
