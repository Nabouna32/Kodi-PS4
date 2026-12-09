#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
TMP_DIR="$(mktemp -d)"
cleanup() {
  rm -rf -- "$TMP_DIR"
}
trap cleanup EXIT

VERSION_OUTPUT="$("$SCRIPT_DIR/pkgtool.sh" version)"
grep -q "PkgTool version 0.2.0.0" <<< "$VERSION_OUTPUT"

SFO_FILE="$TMP_DIR/param.sfo"
"$SCRIPT_DIR/pkgtool.sh" sfo_new "$SFO_FILE"
"$SCRIPT_DIR/pkgtool.sh" sfo_setentry "$SFO_FILE" APP_TYPE \
  --type Integer --maxsize 4 --value 1

SFO_OUTPUT="$("$SCRIPT_DIR/pkgtool.sh" sfo_listentries "$SFO_FILE")"
grep -q "APP_TYPE" <<< "$SFO_OUTPUT"
grep -q "0x00000001" <<< "$SFO_OUTPUT"

echo "Tests PkgTool.Core réussis (version et création/lecture SFO)."
