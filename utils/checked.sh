#!/bin/bash
set -euo pipefail

if [ $# -eq 0 ]; then
  exit 0
fi

# Make sure the failure list file exists.
RESULTS="$(dirname "${BASH_SOURCE[0]}")/../results"
mkdir -p "$RESULTS"
touch "$RESULTS/failures.txt"

# Run the command with a 1h timeout.
status=0
timeout --kill-after=1m 1h "$@" || status=$?

# Append failures to the list. Timeouts have exit code 124.
if [ $status -ne 0 ]; then
  reason="exit code $status"
  if [ $status -eq 124 ]; then
    reason="timeout"
  fi
  echo "error: command failed: $* ($reason)" >&2
  echo "$* ($reason)" >> "$RESULTS/failures.txt"
fi
