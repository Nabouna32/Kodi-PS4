#!/usr/bin/env bash
set -Eeuo pipefail
SCRIPT_DIR="$(cd -- "$(dirname -- "$0")" && pwd -P)"
ROOT="$(cd -- "$SCRIPT_DIR/../.." && pwd -P)"
NATIVE_LOCK="$ROOT/toolchain/native-tools.lock"
BINARY_LOCK="$ROOT/toolchain/host-binaries.lock"
TOOLS="$ROOT/build/host-tools"
CMAKE_ROOT="${KODI_HOST_TOOLS_ROOT:-/opt/kodi-host-tools}"
value() { awk -F= -v key="$2" '{sub(/\r$/, "")} $1 == key {n++; v=substr($0,index($0,"=")+1)} END {if(n!=1 || v=="") exit 1; print v}' "$1"; }
source /etc/os-release
EXPECTED_UBUNTU="$(value "$NATIVE_LOCK" ubuntu)"
[[ "$VERSION_ID" == "$EXPECTED_UBUNTU" ]] || { echo "Ubuntu $EXPECTED_UBUNTU required, found $VERSION_ID." >&2; exit 1; }
mapfile -t PACKAGES < <(awk -F= '{sub(/\r$/, "")} $1 != "ubuntu" && NF == 2 {print $1 "=" $2}' "$NATIVE_LOCK")
if [[ "$EUID" -eq 0 ]]; then apt-get update; apt-get install -y --no-install-recommends "${PACKAGES[@]}"; else sudo apt-get update; sudo apt-get install -y --no-install-recommends "${PACKAGES[@]}"; fi
CV="$(value "$BINARY_LOCK" cmake_version)"
CA="$(value "$BINARY_LOCK" cmake_archive)"
CU="$(value "$BINARY_LOCK" cmake_url)"
CH="$(value "$BINARY_LOCK" cmake_sha256)"
[[ "$CA" == "cmake-$CV-linux-x86_64.tar.gz" && "$CU" == "https://github.com/Kitware/CMake/releases/download/v$CV/$CA" ]] || { echo "Inconsistent CMake lock." >&2; exit 1; }
CMAKE_DIR="$CMAKE_ROOT/cmake-$CV-linux-x86_64"
if [[ ! -x "$CMAKE_DIR/bin/cmake" ]]; then
  [[ ! -e "$CMAKE_DIR" ]] || { echo "Incomplete CMake installation: $CMAKE_DIR" >&2; exit 1; }
  TMP_DIR="$(mktemp -d)"
  trap 'rm -rf "$TMP_DIR"' EXIT
  ARCHIVE="$TMP_DIR/$CA"
  curl --fail --location --retry 3 --retry-all-errors "$CU" --output "$ARCHIVE"
  ACTUAL_SHA256="$(sha256sum "$ARCHIVE" | awk '{print $1}')"
  [[ "$ACTUAL_SHA256" == "$CH" ]] || { echo "CMake SHA-256 mismatch: expected $CH, got $ACTUAL_SHA256." >&2; exit 1; }
  tar -xzf "$ARCHIVE" -C "$TMP_DIR"
  if [[ "$EUID" -eq 0 ]]; then install -d "$CMAKE_DIR"; cp -a "$TMP_DIR/cmake-$CV-linux-x86_64/." "$CMAKE_DIR/"; else sudo install -d "$CMAKE_DIR"; sudo cp -a "$TMP_DIR/cmake-$CV-linux-x86_64/." "$CMAKE_DIR/"; fi
  rm -rf "$TMP_DIR"
  trap - EXIT
fi
AUTOTOOLS_LOCK_ID="$(printf '%s' "$(value "$NATIVE_LOCK" autoconf)|$(value "$NATIVE_LOCK" automake)|$(value "$NATIVE_LOCK" gettext)|$(value "$NATIVE_LOCK" libtool)|$(value "$NATIVE_LOCK" libtool-bin)" | sha256sum | cut -c1-12)"
HOST_TOOLCHAIN_ID="ubuntu-$EXPECTED_UBUNTU-clang-$(value "$BINARY_LOCK" clang_version)-cmake-$CV-meson-$(value "$BINARY_LOCK" meson_version)-ninja-$(value "$BINARY_LOCK" ninja_version)-pkg-$(value "$BINARY_LOCK" pkg_config_version)-python-$(value "$BINARY_LOCK" python_version)-make-$(value "$BINARY_LOCK" make_version)-nasm-$(value "$NATIVE_LOCK" nasm)-autotools-$AUTOTOOLS_LOCK_ID"
mkdir -p "$TOOLS"
printf 'export HOST_TOOLCHAIN_ID="%s"\nexport PATH="%s:/usr/lib/llvm-22/bin:/usr/bin:/bin:$PATH"\n' "$HOST_TOOLCHAIN_ID" "$CMAKE_DIR/bin" > "$TOOLS/activate.sh"
if [[ -v GITHUB_PATH ]]; then printf '%s\n' "$CMAKE_DIR/bin" "/usr/lib/llvm-22/bin" "/usr/bin" "/bin" >> "$GITHUB_PATH"; fi
source "$TOOLS/activate.sh"
bash "$SCRIPT_DIR/verify-host-tools.sh"
