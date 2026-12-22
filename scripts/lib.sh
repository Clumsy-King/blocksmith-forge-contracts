#!/usr/bin/env bash
# Shared helper functions for blocksmith-forge-contracts scripts.

fail() {
  printf 'Error: %s\n' "$1" >&2
  exit 1
}

# Refuse non-testnet networks unless ALLOW_NON_TESTNET=true is explicitly set.
# Allowed safe networks without override: testnet, futurenet, local.
require_safe_network() {
  local network="${1:-${STELLAR_NETWORK:-testnet}}"
  case "$network" in
    testnet|futurenet|local)
      return 0
      ;;
    *)
      if [[ "${ALLOW_NON_TESTNET:-false}" == "true" ]]; then
        return 0
      fi
      fail "Refusing to run against non-testnet network '$network'. This contract has not undergone an independent audit and is not ready for real value (see SECURITY.md). Set ALLOW_NON_TESTNET=true to explicitly override."
      ;;
  esac
}
