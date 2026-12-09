#!/usr/bin/env bash
set -Eeuo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
PROJECT_ROOT="$(cd -- "${SCRIPT_DIR}/../.." && pwd -P)"
SDK_ROOT="${ORBIS_SDK_BUNDLE:-${ORBIS_SDK_BUNDLE_ROOT:-}}"

if [[ -z "$SDK_ROOT" ]]; then
  printf 'Erreur : définissez ORBIS_SDK_BUNDLE vers la racine du bundle orbis-sdk-v1.\n' >&2
  exit 2
fi
SDK_ROOT="$(realpath -e -- "$SDK_ROOT")"
for tool in cmake ninja clang++ llvm-ar llvm-ranlib ld.lld readelf; do
  if ! command -v "$tool" >/dev/null 2>&1; then
    printf 'Erreur : outil requis introuvable : %s (vérifiez le PATH et LLVM).\n' "$tool" >&2
    exit 2
  fi
done

BUILD_DIR="$PROJECT_ROOT/build/experiments/orbis-sdk-kodi-abi-smoke-base"
mkdir -p "$BUILD_DIR"
cmake -S "$PROJECT_ROOT/toolchain/tests/orbis-sdk-kodi-smoke" -B "$BUILD_DIR/build" -G Ninja \
  -DCMAKE_TOOLCHAIN_FILE="$PROJECT_ROOT/toolchain/cmake/orbis-sdk-base.cmake" \
  -DORBIS_SDK_BUNDLE_ROOT="$SDK_ROOT" 2>&1 | tee "$BUILD_DIR/configure.log"
cmake --build "$BUILD_DIR/build" --verbose 2>&1 | tee "$BUILD_DIR/build.log"

artifact="$BUILD_DIR/build/orbis-sdk-kodi-abi-smoke"
readelf -h "$artifact" | grep -Eq 'Type:.*DYN.*Position-Independent Executable file'
readelf -d "$artifact" | grep -Fq '[libkernel.so]'
grep -Fq -- '-fshort-wchar' "$BUILD_DIR/build/CMakeCache.txt"
printf 'Succès : C++ compilé et lié avec wchar_t sur 16 bits.\n'
printf 'ELF : %s\nJournaux : %s/configure.log et %s/build.log\n' "$artifact" "$BUILD_DIR" "$BUILD_DIR"
printf 'Limite : l’exécutable n’a pas été lancé sur une PS4.\n'
