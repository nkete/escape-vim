#!/usr/bin/env bash
# Runs the headless solve-through test in a throwaway state directory.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

export ESCAPE_VIM_STATE_DIR="$TMP/state"
export ESCAPE_VIM_TEST_OUT="$TMP/results.txt"

status=0
NVIM_APPNAME=escape-vim-test nvim --headless --clean -u "$ROOT/tests/run.lua" >/dev/null 2>&1 || status=$?
if [[ -f "$ESCAPE_VIM_TEST_OUT" ]]; then
  cat "$ESCAPE_VIM_TEST_OUT"
else
  echo "no results written (nvim exited with $status)"
  status=1
fi
exit "$status"
