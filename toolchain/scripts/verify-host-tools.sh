#!/usr/bin/env bash
set -Eeuo pipefail
SCRIPT_DIR="$(cd -- "$(dirname -- "$0")" && pwd -P)"
ROOT="$(cd -- "$SCRIPT_DIR/../.." && pwd -P)"
NATIVE_LOCK="$ROOT/toolchain/native-tools.lock"
BINARY_LOCK="$ROOT/toolchain/host-binaries.lock"
TOOLS="$ROOT/build/host-tools"
value() { awk -F= -v key="$2" '$1 == key {n++; v=substr($0,index($0,"=")+1)} END {if(n!=1 || v=="") exit 1; print v}' "$1"; }
source /etc/os-release
[[ "$VERSION_ID" == "$(value "$NATIVE_LOCK" ubuntu)" ]] || { echo "Ubuntu 24.04 requis." >&2; exit 1; }
while IFS='=' read -r package expected; do
  [[ -n "$package" && "$package" != ubuntu ]] || continue
  actual="$(dpkg-query -W -f='${Version}' "$package" 2>/dev/null || true)"
  [[ "$actual" == "$expected" ]] || { echo "Paquet $package attendu $expected, installé $actual." >&2; exit 1; }
done < "$NATIVE_LOCK"
CV="$(value "$BINARY_LOCK" cmake_version)"; NV="$(value "$BINARY_LOCK" ninja_version)"
[[ "$(realpath -e "$(command -v cmake)")" == "$TOOLS/cmake-$CV-linux-x86_64/bin/cmake" ]] || { echo "CMake hors verrou." >&2; exit 1; }
[[ "$(realpath -e "$(command -v ninja)")" == "$TOOLS/ninja-$NV/ninja" ]] || { echo "Ninja hors verrou." >&2; exit 1; }
[[ "$(realpath -e "$(command -v clang)")" == "/usr/lib/llvm-18/bin/clang" ]] || { echo "Clang hors verrou." >&2; exit 1; }
check() { [[ "$3" == "$2" ]] || { echo "$1 attendu $2, trouvé $3." >&2; exit 1; }; printf '%-12s %s\n' "$1" "$3"; }
check cmake "$CV" "$(cmake --version | awk 'NR==1 {print $3}')"
check ninja "$NV" "$(ninja --version)"
check make "$(value "$BINARY_LOCK" make_version)" "$(make --version | awk 'NR==1 {print $3}')"
check clang "$(value "$BINARY_LOCK" clang_version)" "$(clang --version | grep -oE "[0-9]+[.][0-9]+[.][0-9]+" | head -1)"
check meson "$(value "$BINARY_LOCK" meson_version)" "$(meson --version)"
check pkg-config "$(value "$BINARY_LOCK" pkg_config_version)" "$(pkg-config --version)"
check python3 "$(value "$BINARY_LOCK" python_version)" "$(python3 --version | awk '{print $2}')"
printf 'Ubuntu       %s\nEnvironnement hôte conforme.\n' "$(value "$NATIVE_LOCK" ubuntu)"
