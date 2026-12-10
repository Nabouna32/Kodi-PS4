#!/usr/bin/env bash
set -Eeuo pipefail
SCRIPT_DIR="$(cd -- "$(dirname -- "$0")" && pwd -P)"
ROOT="$(cd -- "$SCRIPT_DIR/../.." && pwd -P)"
NATIVE_LOCK="$ROOT/toolchain/native-tools.lock"
BINARY_LOCK="$ROOT/toolchain/host-binaries.lock"
TOOLS="$ROOT/build/host-tools"
DOWNLOADS="$TOOLS/downloads"
value() { awk -F= -v key="$2" '$1 == key {n++; v=substr($0,index($0,"=")+1)} END {if(n!=1 || v=="") exit 1; print v}' "$1"; }
source /etc/os-release
[[ "$VERSION_ID" == "$(value "$NATIVE_LOCK" ubuntu)" ]] || { echo "Ubuntu 24.04 requis." >&2; exit 1; }
mapfile -t PACKAGES < <(awk -F= '$1 != "ubuntu" && NF == 2 {print $1 "=" $2}' "$NATIVE_LOCK")
if [[ "$EUID" -eq 0 ]]; then apt-get update && apt-get install -y --no-install-recommends "${PACKAGES[@]}"; else sudo apt-get update && sudo apt-get install -y --no-install-recommends "${PACKAGES[@]}"; fi
get() { value "$BINARY_LOCK" "$1"; }
CV="$(get cmake_version)"; CA="$(get cmake_archive)"; CU="$(get cmake_url)"; CH="$(get cmake_sha256)"
NV="$(get ninja_version)"; NA="$(get ninja_archive)"; NU="$(get ninja_url)"; NH="$(get ninja_sha256)"
[[ "$CA" == "cmake-$CV-linux-x86_64.tar.gz" && "$CU" == "https://github.com/Kitware/CMake/releases/download/v$CV/$CA" ]] || { echo "Verrou CMake incohérent." >&2; exit 1; }
[[ "$NA" == "ninja-linux.zip" && "$NU" == "https://github.com/ninja-build/ninja/releases/download/v$NV/$NA" ]] || { echo "Verrou Ninja incohérent." >&2; exit 1; }
mkdir -p "$DOWNLOADS" "$TOOLS"
fetch() {
  local url="$1" path="$2" hash="$3" actual
  if [[ ! -f "$path" ]]; then curl --fail --location --retry 3 --retry-all-errors "$url" --output "$path.part"; mv "$path.part" "$path"; fi
  actual="$(sha256sum "$path" | awk '{print $1}')"
  [[ "$actual" == "$hash" ]] || { echo "SHA-256 incorrect : $path" >&2; exit 1; }
}
fetch "$CU" "$DOWNLOADS/$CA" "$CH"
fetch "$NU" "$DOWNLOADS/$NA" "$NH"
CD="$TOOLS/cmake-$CV-linux-x86_64"; ND="$TOOLS/ninja-$NV"
if [[ ! -x "$CD/bin/cmake" ]]; then [[ ! -e "$CD" ]] || { echo "Répertoire CMake incomplet." >&2; exit 1; }; tar -xzf "$DOWNLOADS/$CA" -C "$TOOLS"; fi
if [[ ! -x "$ND/ninja" ]]; then
  [[ ! -e "$ND" ]] || { echo "Répertoire Ninja incomplet." >&2; exit 1; }
  mkdir -p "$ND"
  python3 - "$DOWNLOADS/$NA" "$ND" <<'PY'
from zipfile import ZipFile
import sys
with ZipFile(sys.argv[1]) as z:
    names=[n for n in z.namelist() if n=="ninja"]
    if len(names)!=1: raise SystemExit(f"Archive Ninja inattendue: {names!r}")
    z.extract(names[0],sys.argv[2])
PY
  chmod 755 "$ND/ninja"
fi
printf 'export PATH="%s:%s:/usr/lib/llvm-18/bin:$PATH"\n' "$CD/bin" "$ND" > "$TOOLS/activate.sh"
if [[ -v GITHUB_PATH ]]; then printf '%s\n' "$CD/bin" "$ND" "/usr/lib/llvm-18/bin" >> "$GITHUB_PATH"; fi
source "$TOOLS/activate.sh"
bash "$SCRIPT_DIR/verify-host-tools.sh"
