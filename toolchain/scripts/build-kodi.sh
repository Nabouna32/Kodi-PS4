#!/usr/bin/env bash
set -Eeuo pipefail
source "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)/host-tools-env.sh"

PROJECT_ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../.." && pwd -P)"
BUILD_DIR="${PROJECT_ROOT}/build/kodi"

if [[ ! -s "$BUILD_DIR/CMakeCache.txt" || ! -s "$BUILD_DIR/build.ninja" ]]; then
  printf 'Erreur : configuration CMake/Ninja Kodi absente ou incomplète dans %s. Lancez configure-kodi.sh configure en premier.\n' "$BUILD_DIR" >&2
  exit 1
fi
if ! grep -Fxq "KODI_HOST_TOOLCHAIN_ID:INTERNAL=$HOST_TOOLCHAIN_ID" "$BUILD_DIR/CMakeCache.txt"; then
  printf 'Erreur : le cache Kodi ne correspond pas à la toolchain hôte active (%s). Relancez la configuration.\n' "$HOST_TOOLCHAIN_ID" >&2
  exit 1
fi
if ! grep -Fxq 'CMAKE_GENERATOR:INTERNAL=Ninja' "$BUILD_DIR/CMakeCache.txt"; then
  printf 'Erreur : le cache Kodi n’utilise pas le générateur Ninja : %s\n' "$BUILD_DIR/CMakeCache.txt" >&2
  exit 1
fi

printf '=== Compilation Kodi avec Ninja : %s ===\n' "$BUILD_DIR"
set -o pipefail
ninja -C "$BUILD_DIR" -j "$(nproc)" 2>&1 | tee "$BUILD_DIR/build.log"
printf 'Compilation Ninja terminée avec succès.\n'
