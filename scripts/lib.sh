#!/usr/bin/env bash
set -euo pipefail

SCRIPTS_LIB_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "${SCRIPTS_LIB_DIR}/.." && pwd)"

fail() {
  printf 'Error: %s\n' "$1" >&2
  exit 1
}

sha256_hex() {
  if command -v sha256sum >/dev/null 2>&1; then
    sha256sum | cut -d ' ' -f1
  elif command -v shasum >/dev/null 2>&1; then
    shasum -a 256 | cut -d ' ' -f1
  else
    fail "Neither 'sha256sum' nor 'shasum' was found."
  fi
}

sha256_file() {
  local file_path="$1"
  if command -v sha256sum >/dev/null 2>&1; then
    sha256sum "$file_path" | cut -d ' ' -f1
  elif command -v shasum >/dev/null 2>&1; then
    shasum -a 256 "$file_path" | cut -d ' ' -f1
  else
    fail "Neither 'sha256sum' nor 'shasum' was found."
  fi
}

require_stellar_cli() {
  command -v stellar >/dev/null 2>&1 || fail "'stellar' CLI not found; install stellar-cli first."
}

reject_todo_placeholders() {
  local message="$1"
  shift
  local val
  for val in "$@"; do
    [[ "$val" != TODO_* ]] || fail "$message"
  done
}

pool_storage_key() {
  local network="$1"
  local pool_id="$2"
  printf '%s:%s' "$network" "$pool_id" | sha256_hex
}

touch_marker_file() {
  local marker_path="$1"
  mkdir -p "$(dirname "$marker_path")"
  : > "$marker_path"
}
