#!/bin/bash
# Compile with the self-test switch on and run the list-editing and notes-store checks.
set -euo pipefail
cd "$(dirname "$0")/.."
OUT="$(mktemp -d)/selftest"
swiftc -DSELFTEST Sources/*.swift -o "$OUT"
"$OUT"
