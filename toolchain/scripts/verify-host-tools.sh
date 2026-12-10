#!/usr/bin/env bash
set -Eeuo pipefail
SCRIPT_DIR="$(cd -- "$(dirname -- "$0")" && pwd -P)"
ROOT="$(cd -- "$SCRIPT_DIR/../.." && pwd -P)"
NATIVE_LOCK="$ROOT/toolchain/native-tools.lock"
BINARY_LOCK="$ROOT/toolchain/host-binaries.lock"
TOOLS="$ROOT/build/host-tools"
value() { awk -F= -v key="$2" '$1 == key {n++; v=substr($0,index($0,"=")+1)} END {if(n!=1 || v=="") exit 1; print v}' "$1"; }
source /etc/os-release
EXPECTED_UBUNTU="$(value "$NATIVE_LOCK" ubuntu)"
[[ "$VERSION_ID" == "$EXPECTED_UBUNTU" ]] || { echo "Ubuntu $EXPECTED_UBUNTU required, found $VERSION_ID." >&2; exit 1; }
while IFS='=' read -r package expected; do
  [[ -n "$package" && "$package" != ubuntu ]] || continue
  actual="$(dpkg-query -W -f='${Version}' "$package" 2>/dev/null || true)"
  [[ "$actual" == "$expected" ]] || { echo "Package $package expected $expected, installed $actual." >&2; exit 1; }
done < "$NATIVE_LOCK"
CV="$(value "$BINARY_LOCK" cmake_version)"
CA="$(value "$BINARY_LOCK" cmake_archive)"
CH="$(value "$BINARY_LOCK" cmake_sha256)"
ARCHIVE="$TOOLS/downloads/$CA"
[[ -s "$ARCHIVE" && "$(sha256sum "$ARCHIVE" | awk '{print $1}')" == "$CH" ]] || { echo "CMake archive missing or SHA-256 mismatch." >&2; exit 1; }
AUTOTOOLS_LOCK_ID="$(printf '%s' "$(value "$NATIVE_LOCK" autoconf)|$(value "$NATIVE_LOCK" automake)|$(value "$NATIVE_LOCK" gettext)|$(value "$NATIVE_LOCK" libtool)|$(value "$NATIVE_LOCK" libtool-bin)" | sha256sum | cut -c1-12)"
EXPECTED_HOST_TOOLCHAIN_ID="ubuntu-$EXPECTED_UBUNTU-clang-$(value "$BINARY_LOCK" clang_version)-cmake-$CV-meson-$(value "$BINARY_LOCK" meson_version)-ninja-$(value "$BINARY_LOCK" ninja_version)-pkg-$(value "$BINARY_LOCK" pkg_config_version)-python-$(value "$BINARY_LOCK" python_version)-make-$(value "$BINARY_LOCK" make_version)-nasm-$(value "$NATIVE_LOCK" nasm)-autotools-$AUTOTOOLS_LOCK_ID"
[[ -v HOST_TOOLCHAIN_ID && "$HOST_TOOLCHAIN_ID" == "$EXPECTED_HOST_TOOLCHAIN_ID" ]] || { echo "Host toolchain identity is missing or stale." >&2; exit 1; }
[[ "$(realpath -e "$(command -v cmake)")" == "$TOOLS/cmake-$CV-linux-x86_64/bin/cmake" ]] || { echo "CMake outside lock." >&2; exit 1; }
[[ "$(realpath -e "$(command -v ninja)")" == "/usr/bin/ninja" ]] || { echo "Ninja outside lock." >&2; exit 1; }
[[ "$(realpath -e "$(command -v clang)")" == "/usr/lib/llvm-22/bin/clang" ]] || { echo "Clang outside lock." >&2; exit 1; }
[[ "$(realpath -e "$(command -v clang++)")" == "/usr/lib/llvm-22/bin/clang" ]] || { echo "Clang++ outside lock." >&2; exit 1; }
[[ "$(realpath -e "$(command -v llvm-ar)")" == "/usr/lib/llvm-22/bin/llvm-ar" ]] || { echo "llvm-ar outside lock." >&2; exit 1; }
[[ "$(realpath -e "$(command -v llvm-ranlib)")" == "/usr/lib/llvm-22/bin/llvm-ar" ]] || { echo "llvm-ranlib outside lock." >&2; exit 1; }
[[ "$(realpath -e "$(command -v ld.lld)")" == "/usr/lib/llvm-22/bin/lld" ]] || { echo "LLD outside lock." >&2; exit 1; }
check() { [[ "$3" == "$2" ]] || { echo "$1 expected $2, found $3." >&2; exit 1; }; printf '%-12s %s\n' "$1" "$3"; }
check cmake "$(value "$BINARY_LOCK" cmake_version)" "$(cmake --version | awk 'NR==1 {print $3}')"
check ninja "$(value "$BINARY_LOCK" ninja_version)" "$(ninja --version)"
check clang "$(value "$BINARY_LOCK" clang_version)" "$(clang --version | grep -oE '[0-9]+[.][0-9]+[.][0-9]+' | head -1)"
check lld "$(value "$BINARY_LOCK" lld_version)" "$(ld.lld --version | grep -oE '[0-9]+[.][0-9]+[.][0-9]+' | head -1)"
check meson "$(value "$BINARY_LOCK" meson_version)" "$(meson --version)"
check pkg-config "$(value "$BINARY_LOCK" pkg_config_version)" "$(pkg-config --version)"
check python3 "$(value "$BINARY_LOCK" python_version)" "$(python3 --version | awk '{print $2}')"
check make "$(value "$BINARY_LOCK" make_version)" "$(make --version | awk 'NR==1 {print $3}')"
printf 'Ubuntu       %s\nHost environment verified.\n' "$EXPECTED_UBUNTU"
