#!/usr/bin/env bash
set -Eeuo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
PROJECT_ROOT="$(cd -- "${SCRIPT_DIR}/../.." && pwd -P)"
BUILD_DIR="${PROJECT_ROOT}/build/kodi"
TARGET="build/cores/dll-loader/exports/CMakeFiles/dllexports.dir/emu_msvcrt.cpp.obj"
OBJECT="${BUILD_DIR}/${TARGET}"

if [[ ! -f "${BUILD_DIR}/build.ninja" ]]; then
  printf 'Erreur : configuration Kodi absente ; exécutez configure-kodi.sh configure.\n' >&2
  exit 1
fi
if ! command -v ninja >/dev/null 2>&1; then
  printf 'Erreur : Ninja est introuvable dans le PATH.\n' >&2
  exit 1
fi

ninja -C "${BUILD_DIR}" "${TARGET}"
if [[ ! -s "${OBJECT}" ]]; then
  printf 'Erreur : objet Orbis MSVCRT absent ou vide : %s\n' "${OBJECT}" >&2
  exit 1
fi
printf 'PASS : emu_msvcrt.cpp compilé pour Orbis (%s octets).\n' "$(stat -c '%s' "${OBJECT}")"
