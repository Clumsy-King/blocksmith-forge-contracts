#!/usr/bin/env bash
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
DEPLOY_SCRIPT="${REPO_ROOT}/scripts/deploy.sh"
INTERACT_SCRIPT="${REPO_ROOT}/scripts/interact.sh"

PASS_COUNT=0
FAIL_COUNT=0

# Scoped temp root cleaned up even if a test or assertion fails.
TMP_ROOT="$(mktemp -d)"
trap 'rm -rf "$TMP_ROOT"' EXIT

setup_sandbox() {
  local name="$1"
  local dir="${TMP_ROOT}/${name}"
  mkdir -p "${dir}/bin" "${dir}/state"
  : > "${dir}/stellar.log"

  cat > "${dir}/bin/stellar" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
echo "$*" >> "${MOCK_STELLAR_LOG:?}"

if [[ -n "${MOCK_STELLAR_FAIL_ON:-}" && "$*" == *"${MOCK_STELLAR_FAIL_ON}"* ]]; then
  echo "mock error: forced failure on ${MOCK_STELLAR_FAIL_ON}" >&2
  exit "${MOCK_STELLAR_EXIT_CODE:-1}"
fi

case "${1:-} ${2:-}" in
  "contract deploy")
    echo "${MOCK_CONTRACT_ID:-CAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAD2KM}"
    ;;
  "contract invoke")
    echo "${MOCK_INVOKE_OUTPUT:-ok}"
    ;;
  *)
    echo "mock-ok"
    ;;
esac
EOF
  chmod +x "${dir}/bin/stellar"
  echo "$dir"
}

assert_eq() {
  local expected="$1" actual="$2" msg="$3"
  if [[ "$expected" != "$actual" ]]; then
    echo "FAIL: ${msg} (expected='${expected}', actual='${actual}')" >&2
    FAIL_COUNT=$((FAIL_COUNT + 1))
    return 1
  fi
}

assert_file_contains() {
  local file="$1" pattern="$2" msg="$3"
  if ! grep -Fq "$pattern" "$file"; then
    echo "FAIL: ${msg} (missing '${pattern}' in ${file})" >&2
    FAIL_COUNT=$((FAIL_COUNT + 1))
    return 1
  fi
}

assert_file_exists() {
  local file="$1" msg="$2"
  if [[ ! -f "$file" ]]; then
    echo "FAIL: ${msg} (file not found: ${file})" >&2
    FAIL_COUNT=$((FAIL_COUNT + 1))
    return 1
  fi
}

run_test() {
  local name="$1"
  shift
  if "$@"; then
    echo "PASS: ${name}"
    PASS_COUNT=$((PASS_COUNT + 1))
  else
    echo "FAIL: ${name}" >&2
    FAIL_COUNT=$((FAIL_COUNT + 1))
  fi
}

test_missing_configuration() {
  local sb
  sb="$(setup_sandbox missing_config)"
  set +e
  PATH="${sb}/bin:${PATH}" \
    MOCK_STELLAR_LOG="${sb}/stellar.log" \
    STATE_DIR="${sb}/state" \
    bash "$DEPLOY_SCRIPT" >/dev/null 2>&1
  local rc=$?
  set -e

  [[ "$rc" -ne 0 ]]
  assert_eq "0" "$(wc -l < "${sb}/stellar.log" | tr -d ' ')" "stellar must not be called when config is missing"
}

test_todo_placeholders_rejected() {
  local sb
  sb="$(setup_sandbox todo_placeholder)"
  set +e
  PATH="${sb}/bin:${PATH}" \
    MOCK_STELLAR_LOG="${sb}/stellar.log" \
    STATE_DIR="${sb}/state" \
    STELLAR_NETWORK="testnet" \
    STELLAR_SOURCE="TODO_REPLACE_WITH_KEY" \
    CONTRACT_WASM="${sb}/contract.wasm" \
    bash "$DEPLOY_SCRIPT" >/dev/null 2>&1
  local rc=$?
  set -e

  [[ "$rc" -ne 0 ]]
  assert_eq "0" "$(wc -l < "${sb}/stellar.log" | tr -d ' ')" "stellar must not be called with TODO placeholders"
}

test_deploy_saves_id_and_markers() {
  local sb
  sb="$(setup_sandbox deploy_ok)"
  touch "${sb}/contract.wasm"

  PATH="${sb}/bin:${PATH}" \
    MOCK_STELLAR_LOG="${sb}/stellar.log" \
    MOCK_CONTRACT_ID="CTESTCONTRACT123" \
    STATE_DIR="${sb}/state" \
    STELLAR_NETWORK="testnet" \
    STELLAR_SOURCE="mock-identity" \
    CONTRACT_WASM="${sb}/contract.wasm" \
    bash "$DEPLOY_SCRIPT" >/dev/null 2>&1

  assert_file_contains "${sb}/stellar.log" "contract deploy" "deploy invokes stellar contract deploy"
  assert_file_exists "${sb}/state/contract_id" "saved contract ID file created"
  assert_file_contains "${sb}/state/contract_id" "CTESTCONTRACT123" "saved contract ID matches mock output"
  assert_file_exists "${sb}/state/initialized.marker" "initialized marker created"
  assert_file_exists "${sb}/state/done.marker" "done marker created"
}

test_failed_command_blocks_done_marker() {
  local sb
  sb="$(setup_sandbox deploy_fail)"
  touch "${sb}/contract.wasm"

  set +e
  PATH="${sb}/bin:${PATH}" \
    MOCK_STELLAR_LOG="${sb}/stellar.log" \
    MOCK_STELLAR_FAIL_ON="contract deploy" \
    MOCK_STELLAR_EXIT_CODE=42 \
    STATE_DIR="${sb}/state" \
    STELLAR_NETWORK="testnet" \
    STELLAR_SOURCE="mock-identity" \
    CONTRACT_WASM="${sb}/contract.wasm" \
    bash "$DEPLOY_SCRIPT" >/dev/null 2>&1
  local rc=$?
  set -e

  [[ "$rc" -ne 0 ]]
  [[ ! -f "${sb}/state/done.marker" ]]
}

test_partial_run_refusal() {
  local sb
  sb="$(setup_sandbox partial_refusal)"
  touch "${sb}/contract.wasm"
  # Simulate a prior partial run: initialized exists, done does not.
  touch "${sb}/state/initialized.marker"

  set +e
  PATH="${sb}/bin:${PATH}" \
    MOCK_STELLAR_LOG="${sb}/stellar.log" \
    STATE_DIR="${sb}/state" \
    STELLAR_NETWORK="testnet" \
    STELLAR_SOURCE="mock-identity" \
    CONTRACT_WASM="${sb}/contract.wasm" \
    bash "$DEPLOY_SCRIPT" >/dev/null 2>&1
  local rc=$?
  set -e

  [[ "$rc" -ne 0 ]]
  assert_eq "0" "$(wc -l < "${sb}/stellar.log" | tr -d ' ')" "partial run must refuse before invoking stellar"
}

test_interact_uses_saved_id() {
  local sb
  sb="$(setup_sandbox interact_ok)"
  echo "CTESTCONTRACT123" > "${sb}/state/contract_id"
  touch "${sb}/state/initialized.marker" "${sb}/state/done.marker"

  PATH="${sb}/bin:${PATH}" \
    MOCK_STELLAR_LOG="${sb}/stellar.log" \
    STATE_DIR="${sb}/state" \
    STELLAR_NETWORK="testnet" \
    STELLAR_SOURCE="mock-identity" \
    bash "$INTERACT_SCRIPT" >/dev/null 2>&1

  assert_file_contains "${sb}/stellar.log" "contract invoke" "interact invokes stellar contract invoke"
  assert_file_contains "${sb}/stellar.log" "CTESTCONTRACT123" "interact passes saved contract ID"
}

run_test "missing configuration fails cleanly" test_missing_configuration
run_test "TODO placeholders rejected before CLI calls" test_todo_placeholders_rejected
run_test "deploy saves contract ID and creates initialized/done markers" test_deploy_saves_id_and_markers
run_test "failed stellar command exits non-zero without done marker" test_failed_command_blocks_done_marker
run_test "partial run is refused without duplicate CLI calls" test_partial_run_refusal
run_test "interact uses saved contract ID" test_interact_uses_saved_id

echo "Summary: ${PASS_COUNT} passed, ${FAIL_COUNT} failed"
[[ "$FAIL_COUNT" -eq 0 ]]
