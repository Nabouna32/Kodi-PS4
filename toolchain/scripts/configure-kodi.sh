#!/usr/bin/env bash
set -Eeuo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
PROJECT_ROOT="$(cd -- "${SCRIPT_DIR}/../.." && pwd -P)"
LOCK_FILE="${PROJECT_ROOT}/toolchain/kodi-omega-21.3.lock"
SOURCE_DIR="${PROJECT_ROOT}/upstream/kodi"
BUILD_DIR="${PROJECT_ROOT}/build/kodi-configure"
SDK_ROOT="${ORBIS_SDK_BUNDLE:-}"

lock_value() {
  local key="$1"
  awk -F= -v key="$key" '
    $1 == key {
      count++
      value = substr($0, index($0, "=") + 1)
    }
    END {
      if (count != 1 || value == "") exit 1
      print value
    }
  ' "$LOCK_FILE"
}

for key in repository version commit; do
  if ! lock_value "$key" >/dev/null; then
    printf 'Erreur : clé absente, vide ou dupliquée dans %s : %s\n' "$LOCK_FILE" "$key" >&2
    exit 1
  fi
done

KODI_REPOSITORY="$(lock_value repository)"
KODI_VERSION="$(lock_value version)"
KODI_COMMIT="$(lock_value commit)"

if [[ ! "$KODI_COMMIT" =~ ^[[:xdigit:]]{40}$ ]]; then
  printf 'Erreur : commit Kodi invalide dans %s.\n' "$LOCK_FILE" >&2
  exit 1
fi
if [[ "$KODI_REPOSITORY" != "https://github.com/xbmc/xbmc.git" || "$KODI_VERSION" != "21.3" ]]; then
  printf 'Erreur : source Kodi inattendue dans %s.\n' "$LOCK_FILE" >&2
  exit 1
fi
if [[ -z "$SDK_ROOT" ]]; then
  printf 'Erreur : définissez ORBIS_SDK_BUNDLE vers la racine extraite du bundle orbis-sdk-v1.\n' >&2
  exit 2
fi
SDK_ROOT="$(realpath -e -- "$SDK_ROOT")"
if [[ ! -f "$SDK_ROOT/toolchain/orbis-sdk.cmake" ]]; then
  printf 'Erreur : toolchain OrbisSDK introuvable dans %s.\n' "$SDK_ROOT" >&2
  exit 1
fi

for tool in git cmake ninja clang clang++ llvm-ar llvm-ranlib ld.lld; do
  if ! command -v "$tool" >/dev/null 2>&1; then
    printf 'Erreur : outil requis introuvable : %s.\n' "$tool" >&2
    exit 2
  fi
done

printf '%s\n' '=== Outils hôtes ==='
git --version
cmake --version | head -n 1
ninja --version
clang --version | head -n 1
llvm-ar --version | head -n 1
ld.lld --version | head -n 1
printf 'Kodi Omega %s : %s\n' "$KODI_VERSION" "$KODI_COMMIT"
printf 'OrbisSDK : %s\n' "$SDK_ROOT"

if [[ -e "$SOURCE_DIR" ]]; then
  printf 'Erreur : le répertoire source existe déjà ; refus de le réutiliser : %s\n' "$SOURCE_DIR" >&2
  exit 1
fi
if [[ -e "$BUILD_DIR" ]]; then
  printf 'Erreur : le répertoire de build existe déjà ; une configuration vierge est requise : %s\n' "$BUILD_DIR" >&2
  exit 1
fi

mkdir -p "$(dirname -- "$SOURCE_DIR")" "$BUILD_DIR"
git init "$SOURCE_DIR"
git -C "$SOURCE_DIR" remote add origin "$KODI_REPOSITORY"
git -C "$SOURCE_DIR" fetch --depth=1 origin "$KODI_COMMIT"
git -C "$SOURCE_DIR" checkout --detach "$KODI_COMMIT"
ACTUAL_COMMIT="$(git -C "$SOURCE_DIR" rev-parse HEAD)"
if [[ "$ACTUAL_COMMIT" != "$KODI_COMMIT" ]]; then
  printf 'Erreur : commit Kodi obtenu différent du commit verrouillé.\n' >&2
  exit 1
fi

printf '%s\n' '=== Configuration CMake minimale ==='
set -o pipefail
cmake -S "$SOURCE_DIR" -B "$BUILD_DIR" -G Ninja \
  -DCMAKE_TOOLCHAIN_FILE="$PROJECT_ROOT/toolchain/cmake/orbis-sdk-base.cmake" \
  -DORBIS_SDK_BUNDLE_ROOT="$SDK_ROOT" \
  -DENABLE_TESTING=OFF \
  -DENABLE_PYTHON=OFF \
  -DENABLE_DVDCSS=OFF \
  -DENABLE_UPNP=OFF \
  -DENABLE_AIRTUNES=OFF \
  -DENABLE_OPTICAL=OFF \
  2>&1 | tee "$BUILD_DIR/configure.log"

{
  printf 'Kodi version: %s\nKodi commit: %s\n' "$KODI_VERSION" "$ACTUAL_COMMIT"
  printf 'OrbisSDK root: %s\n' "$SDK_ROOT"
  printf 'CMake: %s\n' "$(cmake --version | head -n 1)"
  printf 'Ninja: %s\n' "$(ninja --version)"
  printf 'Configuration: SUCCESS\n'
} > "$BUILD_DIR/summary.txt"

printf 'Configuration réussie. Build directory : %s\n' "$BUILD_DIR"
