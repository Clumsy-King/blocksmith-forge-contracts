#!/usr/bin/env bash
set -euo pipefail

usage() {
  cat <<'EOF'
Usage: ./scripts/interact-testnet.sh [--help | -h]

Purpose:
  Run a full add-liquidity, swap, and remove-liquidity demo cycle against a
  deployed amm_pool contract on Stellar Testnet.

Required Environment Variables:
  POOL_CONTRACT_ID    Deployed pool contract ID
  TOKEN_A_ADDRESS     Contract address of token_a
  LEDGER_DEADLINE     Near-term ledger sequence number deadline

Optional Environment Variables (with defaults):
  STELLAR_NETWORK     Target Stellar network name (default: testnet; allowed without override: testnet, futurenet, local)
  ALLOW_NON_TESTNET   Set to "true" to allow networks other than testnet, futurenet, or local (default: false; see SECURITY.md)
  STELLAR_ACCOUNT     Stellar CLI identity / source account alias (default: deployer)
  CALLER_ADDRESS      Address used as provider/trader (default: resolved from STELLAR_ACCOUNT)
EOF
}

for arg in "$@"; do
  case "$arg" in
    -h|--help)
      usage
      exit 0
      ;;
  esac
done

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

# shellcheck source=scripts/lib.sh
source "$ROOT_DIR/scripts/lib.sh"

STELLAR_NETWORK="${STELLAR_NETWORK:-testnet}"
require_safe_network "$STELLAR_NETWORK"

STELLAR_ACCOUNT="${STELLAR_ACCOUNT:-deployer}"
POOL_CONTRACT_ID="${POOL_CONTRACT_ID:?Export POOL_CONTRACT_ID.}"
TOKEN_A_ADDRESS="${TOKEN_A_ADDRESS:?Export TOKEN_A_ADDRESS.}"
LEDGER_DEADLINE="${LEDGER_DEADLINE:?Export a near-term LEDGER_DEADLINE.}"

sha256_hex() {
  if command -v sha256sum >/dev/null 2>&1; then
    sha256sum | cut -d ' ' -f1
  elif command -v shasum >/dev/null 2>&1; then
    shasum -a 256 | cut -d ' ' -f1
  else
    fail "Neither 'sha256sum' nor 'shasum' found."
  fi
}

command -v stellar >/dev/null 2>&1 || fail "'stellar' CLI not found; install stellar-cli first."
CALLER_ADDRESS="${CALLER_ADDRESS:-$(stellar keys address "$STELLAR_ACCOUNT")}"
[[ "$POOL_CONTRACT_ID" != TODO_* && "$TOKEN_A_ADDRESS" != TODO_* ]] ||
  fail "Replace TODO placeholders before running the demo."
[[ "$LEDGER_DEADLINE" =~ ^[0-9]+$ ]] || fail "LEDGER_DEADLINE must be a ledger sequence number."

validate_strkey() {
  local label="$1" value="$2" prefix="$3" upper
  [[ -n "$value" ]] || fail "$label is required."
  upper="$(printf '%s' "$value" | tr '[:lower:]' '[:upper:]')"
  case "$upper" in
    TODO*|CHANGEME*|"C..."|"G...") fail "$label contains a placeholder value." ;;
  esac
  if [[ "$prefix" == "C" ]]; then
    [[ "$value" =~ ^C[A-Z2-7]{55}$ ]] || fail "$label must be a valid C... contract address."
  elif [[ "$prefix" == "G" ]]; then
    [[ "$value" =~ ^G[A-Z2-7]{55}$ ]] || fail "$label must be a valid G... account address."
  else
    fail "Unsupported StrKey prefix: $prefix"
  fi
}

fetch_current_ledger() {
  local raw seq
  if raw="$(stellar ledger current --network "$STELLAR_NETWORK" --output json 2>/dev/null)"; then
    seq="$(printf '%s' "$raw" | grep -oE '"sequence"[[:space:]]*:[[:space:]]*[0-9]+' | head -n1 | grep -oE '[0-9]+' || true)"
    [[ -n "$seq" ]] && { printf '%s' "$seq"; return 0; }
  fi
  if raw="$(stellar network info --network "$STELLAR_NETWORK" --output json 2>/dev/null)"; then
    seq="$(printf '%s' "$raw" | grep -oE '"ledger_sequence"[[:space:]]*:[[:space:]]*[0-9]+' | head -n1 | grep -oE '[0-9]+' || true)"
    [[ -n "$seq" ]] && { printf '%s' "$seq"; return 0; }
  fi
  return 1
}

check_token_balance_preflight() {
  local label="$1" token_id="$2" min_needed="$3" raw bal
  [[ "${SKIP_BALANCE_PREFLIGHT:-false}" == "true" ]] && return 0
  if ! raw="$(stellar contract invoke --id "$token_id" --source "$STELLAR_ACCOUNT" --network "$STELLAR_NETWORK" -- balance --id "$CALLER_ADDRESS" 2>/dev/null)"; then
    if [[ "${STRICT_PREFLIGHT_BALANCE:-false}" == "true" ]]; then
      fail "Preflight balance check failed for $label."
    fi
    printf 'Warning: could not verify %s balance read-only; continuing.\n' "$label" >&2
    return 0
  fi
  bal="$(printf '%s' "$raw" | tr -d '"[:space:]')"
  if [[ "$bal" =~ ^[0-9]+$ ]] && (( bal < min_needed )); then
    fail "Insufficient $label balance for demo preflight (required at least $min_needed)."
  fi
}

run_preflight() {
  local current_ledger min_a min_b
  [[ -n "$STELLAR_NETWORK" && "$STELLAR_NETWORK" =~ ^[A-Za-z0-9._-]+$ ]] || fail "STELLAR_NETWORK is invalid."
  [[ -n "$STELLAR_ACCOUNT" && "$STELLAR_ACCOUNT" =~ ^[A-Za-z0-9._-]+$ ]] || fail "STELLAR_ACCOUNT is invalid."
  validate_strkey "POOL_CONTRACT_ID" "$POOL_CONTRACT_ID" "C"
  validate_strkey "TOKEN_A_ADDRESS" "$TOKEN_A_ADDRESS" "C"
  if [[ -n "${TOKEN_B_ADDRESS:-}" ]]; then
    validate_strkey "TOKEN_B_ADDRESS" "$TOKEN_B_ADDRESS" "C"
  fi
  validate_strkey "CALLER_ADDRESS" "$CALLER_ADDRESS" "G"
  [[ "$LEDGER_DEADLINE" =~ ^[0-9]+$ ]] || fail "LEDGER_DEADLINE must be a ledger sequence number."
  if [[ "$LEDGER_DEADLINE" == "4294967295" ]]; then
    printf 'Warning: LEDGER_DEADLINE is u32::MAX; use a near-term ledger sequence.\n' >&2
  fi
  if current_ledger="$(fetch_current_ledger)"; then
    if (( LEDGER_DEADLINE < current_ledger )); then
      fail "LEDGER_DEADLINE ($LEDGER_DEADLINE) has already passed current ledger ($current_ledger)."
    fi
  elif [[ "${STRICT_PREFLIGHT_LEDGER:-false}" == "true" ]]; then
    fail "Could not read current ledger sequence during preflight."
  fi
  printf '==> Preflight: querying pool config (read-only)\n'
  stellar contract invoke --id "$POOL_CONTRACT_ID" --source "$STELLAR_ACCOUNT" --network "$STELLAR_NETWORK" -- get_pool_info >/dev/null || fail "Preflight get_pool_info failed."
  min_a="${PREFLIGHT_MIN_BALANCE_A:-100000}"
  min_b="${PREFLIGHT_MIN_BALANCE_B:-100000}"
  check_token_balance_preflight "TOKEN_A_ADDRESS" "$TOKEN_A_ADDRESS" "$min_a"
  if [[ -n "${TOKEN_B_ADDRESS:-}" ]]; then
    check_token_balance_preflight "TOKEN_B_ADDRESS" "$TOKEN_B_ADDRESS" "$min_b"
  fi
}
run_preflight


pool_key="$(printf '%s:%s' "$STELLAR_NETWORK" "$POOL_CONTRACT_ID" | sha256_hex)"
mkdir -p target
done_file="target/testnet-interact-${pool_key}.done"
started_file="target/testnet-interact-${pool_key}.started"
[[ ! -f "$done_file" ]] || { printf 'Demo already completed for this pool; skipping.\n'; exit 0; }
[[ ! -f "$started_file" ]] || fail "A prior demo attempt stopped partway through. Inspect the ledger and remove $started_file only when safe to retry."
: > "$started_file"
trap 'printf "Demo stopped before completion; inspect the ledger before retrying.\\n" >&2' ERR

printf '==> Querying pool info\n'
stellar contract invoke \
  --id "$POOL_CONTRACT_ID" \
  --source "$STELLAR_ACCOUNT" \
  --network "$STELLAR_NETWORK" \
  -- \
  get_pool_info

printf '==> Adding liquidity\n'
LP_MINTED="$(stellar contract invoke \
  --id "$POOL_CONTRACT_ID" \
  --source "$STELLAR_ACCOUNT" \
  --network "$STELLAR_NETWORK" \
  -- \
  add_liquidity \
  --provider "$CALLER_ADDRESS" \
  --amount_a 100000 \
  --amount_b 100000 \
  --amount_a_min 99000 \
  --amount_b_min 99000 \
  --deadline "$LEDGER_DEADLINE")"
[[ "$LP_MINTED" =~ ^[0-9]+$ ]] || fail "Could not parse minted LP shares returned by stellar-cli."

printf '==> Swapping token A for token B\n'
stellar contract invoke \
  --id "$POOL_CONTRACT_ID" \
  --source "$STELLAR_ACCOUNT" \
  --network "$STELLAR_NETWORK" \
  -- \
  swap_exact_tokens_for_tokens \
  --trader "$CALLER_ADDRESS" \
  --token_in "$TOKEN_A_ADDRESS" \
  --amount_in 1000 \
  --amount_out_min 1 \
  --deadline "$LEDGER_DEADLINE"

printf '==> Removing demo liquidity\n'
stellar contract invoke \
  --id "$POOL_CONTRACT_ID" \
  --source "$STELLAR_ACCOUNT" \
  --network "$STELLAR_NETWORK" \
  -- \
  remove_liquidity \
  --provider "$CALLER_ADDRESS" \
  --lp_token_amount "$LP_MINTED" \
  --amount_a_min 1 \
  --amount_b_min 1 \
  --deadline "$LEDGER_DEADLINE"

mv "$started_file" "$done_file"
trap - ERR
printf 'Demo completed; repeat runs will not submit duplicate transactions.\n'
