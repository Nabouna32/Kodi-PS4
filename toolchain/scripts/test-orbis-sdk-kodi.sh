#!/usr/bin/env bash
set -Eeuo pipefail
source "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)/host-tools-env.sh"

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
PROJECT_ROOT="$(cd -- "${SCRIPT_DIR}/../.." && pwd -P)"
SDK_ROOT="${ORBIS_SDK_BUNDLE:-${ORBIS_SDK_BUNDLE_ROOT:-}}"
DEPS_PREFIX="${ORBIS_DEPS_PREFIX:-${PROJECT_ROOT}/build/deps-orbis}"

if [[ -z "$SDK_ROOT" ]]; then
  printf 'Erreur : définissez ORBIS_SDK_BUNDLE vers la racine du bundle orbis-sdk-v1.\n' >&2
  exit 2
fi
SDK_ROOT="$(realpath -e -- "$SDK_ROOT")"
for tool in cmake ninja clang clang++ llvm-ar llvm-ranlib llvm-strip ld.lld readelf pkg-config python3 sha256sum; do
  if ! command -v "$tool" >/dev/null 2>&1; then
    printf 'Erreur : outil requis introuvable : %s (vérifiez le PATH et LLVM).\n' "$tool" >&2
    exit 2
  fi
done

export ORBIS_DEPS_PREFIX="$DEPS_PREFIX"
bash "$PROJECT_ROOT/toolchain/scripts/prepare-orbis-deps.sh"
export PKG_CONFIG="$DEPS_PREFIX/bin/orbis-pkg-config"
export PKG_CONFIG_LIBDIR="$DEPS_PREFIX/lib/pkgconfig"
unset PKG_CONFIG_PATH PKG_CONFIG_SYSROOT_DIR

BUILD_DIR="${ORBIS_SDK_KODI_SMOKE_DIR:-$PROJECT_ROOT/build/experiments/orbis-sdk-kodi-abi-smoke-base}"
mkdir -p "$BUILD_DIR"
cmake -S "$PROJECT_ROOT/toolchain/tests/orbis-sdk-kodi-smoke" -B "$BUILD_DIR/build" -G Ninja \
  -DCMAKE_TOOLCHAIN_FILE="$PROJECT_ROOT/toolchain/cmake/orbis-sdk-base.cmake" \
  -DORBIS_SDK_BUNDLE_ROOT="$SDK_ROOT" \
  -DORBIS_DEPS_PREFIX="$DEPS_PREFIX" 2>&1 | tee "$BUILD_DIR/configure.log"
cmake --build "$BUILD_DIR/build" --verbose 2>&1 | tee "$BUILD_DIR/build.log"

artifact="$BUILD_DIR/build/orbis-sdk-kodi-abi-smoke"
readelf -h "$artifact" | grep -Eq 'Type:.*DYN.*Position-Independent Executable file'
readelf -d "$artifact" | grep -Fq '[libkernel.so]'
grep -Fq -- '-fshort-wchar' "$BUILD_DIR/build/CMakeCache.txt"
printf 'Succès : C++ compilé et lié avec wchar_t sur 16 bits.\n'
printf 'ELF : %s\nJournaux : %s/configure.log et %s/build.log\n' "$artifact" "$BUILD_DIR" "$BUILD_DIR"
printf 'Limite : l’exécutable n’a pas été lancé sur une PS4.\n'
