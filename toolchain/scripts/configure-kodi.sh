#!/usr/bin/env bash
set -Eeuo pipefail
source "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)/host-tools-env.sh"

MODE="${1:-configure}"
case "$MODE" in
  configure|--prepare-only) ;;
  *)
    printf 'Usage: %s [--prepare-only]\n' "$0" >&2
    exit 2
    ;;
esac

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
PROJECT_ROOT="$(cd -- "${SCRIPT_DIR}/../.." && pwd -P)"
LOCK_FILE="${PROJECT_ROOT}/toolchain/kodi-omega-21.3.lock"
PATCH_FILE="${PROJECT_ROOT}/toolchain/patches/kodi-omega-21.3-orbis.patch"
FFMPEG_PATCH_FILE="${PROJECT_ROOT}/toolchain/patches/kodi-omega-21.3-ffmpeg-link-flags.patch"
XBTFREADER_PATCH_FILE="$PROJECT_ROOT/toolchain/patches/kodi-omega-21.3-xbtfreader-orbis.patch"
STATFS_PATCH_FILE="$PROJECT_ROOT/toolchain/patches/kodi-omega-21.3-filesystem-statfs-orbis.patch"
FFMPEG_PKG_CONFIG_PATCH_FILE="${PROJECT_ROOT}/toolchain/patches/kodi-omega-21.3-ffmpeg-pkg-config.patch"
SOURCE_DIR="${PROJECT_ROOT}/upstream/kodi"
BUILD_DIR="${PROJECT_ROOT}/build/kodi"
HOST_TOOLS_DIR="${PROJECT_ROOT}/build/kodi-host-tools"
DEPS_PREFIX="${ORBIS_DEPS_PREFIX:-${PROJECT_ROOT}/build/deps-orbis}"
TEXTUREPACKER_BUILD_DIR="${HOST_TOOLS_DIR}/texturepacker"
TEXTUREPACKER_EXECUTABLE="${HOST_TOOLS_DIR}/bin/TexturePacker"
JSONSCHEMABUILDER_BUILD_DIR="${HOST_TOOLS_DIR}/jsonschemabuilder"
JSONSCHEMABUILDER_EXECUTABLE="${HOST_TOOLS_DIR}/bin/JsonSchemaBuilder"
SDK_ROOT="${ORBIS_SDK_BUNDLE:-}"

lock_value() {
  local key="$1"
  awk -F= -v key="$key" '
    { sub(/\r$/, "") }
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
for patch_file in "$PATCH_FILE" "$FFMPEG_PATCH_FILE" "$XBTFREADER_PATCH_FILE" "$STATFS_PATCH_FILE" "$FFMPEG_PKG_CONFIG_PATCH_FILE"; do
  if [[ ! -f "$patch_file" ]]; then
    printf 'Erreur : patch Kodi introuvable : %s\n' "$patch_file" >&2
    exit 1
  fi
done

for tool in git cmake ninja clang clang++ llvm-ar llvm-ranlib llvm-strip ld.lld pkg-config python3 meson sha256sum; do
  if ! command -v "$tool" >/dev/null 2>&1; then
    printf 'Erreur : outil requis introuvable : %s.\n' "$tool" >&2
    exit 2
  fi
done

export ORBIS_DEPS_PREFIX="$DEPS_PREFIX"
bash "$PROJECT_ROOT/toolchain/scripts/prepare-orbis-deps.sh"
export PKG_CONFIG_LIBDIR="$DEPS_PREFIX/lib/pkgconfig"
unset PKG_CONFIG_PATH PKG_CONFIG_SYSROOT_DIR

printf '%s\n' '=== Outils hôtes ==='
git --version
cmake --version | head -n 1
ninja --version
clang --version | head -n 1
llvm-ar --version | head -n 1
llvm-strip --version | head -n 1
ld.lld --version | head -n 1
meson --version
pkg-config --version
printf 'Kodi Omega %s : %s\n' "$KODI_VERSION" "$KODI_COMMIT"
printf 'OrbisSDK : %s\n' "$SDK_ROOT"
printf 'Préfixe Orbis : %s\n' "$DEPS_PREFIX"
printf 'Kodi Orbis patch SHA-256 : %s\n' "$(sha256sum "$PATCH_FILE" | awk '{print $1}')"
printf 'Kodi FFmpeg patch SHA-256 : %s\n' "$(sha256sum "$FFMPEG_PATCH_FILE" | awk '{print $1}')"
printf 'Kodi XBTFReader patch SHA-256 : %s\n' "$(sha256sum "$XBTFREADER_PATCH_FILE" | awk '{print $1}')"
printf 'Kodi Filesystem statfs patch SHA-256 : %s\n' "$(sha256sum "$STATFS_PATCH_FILE" | awk '{print $1}')"
printf 'Kodi FFmpeg pkg-config patch SHA-256 : %s\n' "$(sha256sum "$FFMPEG_PKG_CONFIG_PATCH_FILE" | awk '{print $1}')"

mkdir -p "$(dirname -- "$SOURCE_DIR")" "$HOST_TOOLS_DIR"
if [[ ! -e "$SOURCE_DIR" ]]; then
  git init "$SOURCE_DIR"
  git -C "$SOURCE_DIR" remote add origin "$KODI_REPOSITORY"
  git -C "$SOURCE_DIR" fetch --depth=1 origin "$KODI_COMMIT"
  git -C "$SOURCE_DIR" checkout --detach "$KODI_COMMIT"
fi
if [[ ! -d "$SOURCE_DIR/.git" ]]; then
  printf 'Erreur : le checkout Kodi existe mais ne contient pas de dépôt Git : %s\n' "$SOURCE_DIR" >&2
  exit 1
fi
ACTUAL_COMMIT="$(git -C "$SOURCE_DIR" rev-parse HEAD)"
ACTUAL_REMOTE="$(git -C "$SOURCE_DIR" remote get-url origin)"
if [[ "$ACTUAL_COMMIT" != "$KODI_COMMIT" || "$ACTUAL_REMOTE" != "$KODI_REPOSITORY" ]]; then
  printf 'Erreur : checkout Kodi divergent (commit=%s, remote=%s). Attendu commit=%s, remote=%s.\n' \
    "$ACTUAL_COMMIT" "$ACTUAL_REMOTE" "$KODI_COMMIT" "$KODI_REPOSITORY" >&2
  exit 1
fi

normalize_kodi_checkout() {
  local status
  status="$(git -C "$SOURCE_DIR" status --porcelain --untracked-files=all)"
  if [[ -n "$status" ]]; then
    printf 'Erreur : impossible de normaliser le checkout Kodi non propre.\n%s\n' "$status" >&2
    return 1
  fi

  git -C "$SOURCE_DIR" config core.autocrlf false
  git -C "$SOURCE_DIR" config core.eol lf
  git -C "$SOURCE_DIR" checkout-index --force --all

  if git -C "$SOURCE_DIR" ls-files --eol | grep -q 'w/crlf'; then
    printf 'Erreur : le checkout Kodi contient encore des fichiers CRLF après normalisation.\n' >&2
    return 1
  fi
}

printf '%s\n' '=== Vérification et application des patches Kodi Orbis ==='
PATCH_FILES=("$PATCH_FILE" "$FFMPEG_PATCH_FILE" "$XBTFREADER_PATCH_FILE" "$STATFS_PATCH_FILE" "$FFMPEG_PKG_CONFIG_PATCH_FILE")
# Retirer uniquement les patches connus, dans l'ordre inverse, pour rendre les relances
# idempotentes. Tout autre changement dans le checkout amont reste une erreur visible.
for ((index=${#PATCH_FILES[@]} - 1; index >= 0; index--)); do
  patch_file="${PATCH_FILES[index]}"
  if git -C "$SOURCE_DIR" apply --unidiff-zero --reverse --check "$patch_file" >/dev/null 2>&1; then
    git -C "$SOURCE_DIR" apply --unidiff-zero --reverse "$patch_file"
  fi
done
if [[ -n "$(git -C "$SOURCE_DIR" status --porcelain --untracked-files=all)" ]]; then
  printf 'Erreur : le checkout Kodi contient des changements hors patches projet.\n' >&2
  git -C "$SOURCE_DIR" status --short >&2
  exit 1
fi
normalize_kodi_checkout
for patch_file in "${PATCH_FILES[@]}"; do
  git -C "$SOURCE_DIR" apply --unidiff-zero --check "$patch_file"
  git -C "$SOURCE_DIR" apply --unidiff-zero "$patch_file"
  printf 'Patch appliqué : %s (SHA-256 %s)\n' \
    "${patch_file#"$PROJECT_ROOT/"}" "$(sha256sum "$patch_file" | awk '{print $1}')"
done
git -C "$SOURCE_DIR" diff --check

printf '%s\n' '=== Construction native de TexturePacker ==='
cmake -S "$SOURCE_DIR/tools/depends/native/TexturePacker/src" -B "$TEXTUREPACKER_BUILD_DIR" -G Ninja \
  -DKODI_SOURCE_DIR="$SOURCE_DIR" \
  -DARCH_DEFINES=TARGET_POSIX \
  -DCMAKE_C_COMPILER=clang \
  -DCMAKE_CXX_COMPILER=clang++ \
  -DCMAKE_BUILD_TYPE=Release \
  -DCMAKE_INSTALL_PREFIX="$HOST_TOOLS_DIR" \
  -DAPP_NAME_LC=kodi \
  2>&1 | tee "$HOST_TOOLS_DIR/configure.log"
cmake --build "$TEXTUREPACKER_BUILD_DIR" --target install --parallel "$(nproc)" \
  2>&1 | tee "$HOST_TOOLS_DIR/build.log"
if [[ ! -x "$TEXTUREPACKER_EXECUTABLE" ]]; then
  printf 'Erreur : TexturePacker natif absent après installation : %s\n' "$TEXTUREPACKER_EXECUTABLE" >&2
  exit 1
fi
printf 'TexturePacker hôte : %s\n' "$TEXTUREPACKER_EXECUTABLE"

printf '%s\n' '=== Construction native de JsonSchemaBuilder ==='
cmake -S "$SOURCE_DIR/tools/depends/native/JsonSchemaBuilder/src" -B "$JSONSCHEMABUILDER_BUILD_DIR" -G Ninja \
  -DCMAKE_C_COMPILER=clang \
  -DCMAKE_CXX_COMPILER=clang++ \
  -DCMAKE_BUILD_TYPE=Release \
  -DCMAKE_INSTALL_PREFIX="$HOST_TOOLS_DIR" \
  -DAPP_NAME_LC=kodi \
  2>&1 | tee "$HOST_TOOLS_DIR/jsonschemabuilder-configure.log"
cmake --build "$JSONSCHEMABUILDER_BUILD_DIR" --target install --parallel "$(nproc)" \
  2>&1 | tee "$HOST_TOOLS_DIR/jsonschemabuilder-build.log"
if [[ ! -x "$JSONSCHEMABUILDER_EXECUTABLE" ]]; then
  printf 'Erreur : JsonSchemaBuilder hôte absent après installation : %s\n' "$JSONSCHEMABUILDER_EXECUTABLE" >&2
  exit 1
fi
if ! readelf -h "$JSONSCHEMABUILDER_EXECUTABLE" | grep -Fq 'Advanced Micro Devices X86-64' || ! ldd "$JSONSCHEMABUILDER_EXECUTABLE" >/dev/null 2>&1; then
  printf 'Erreur : JsonSchemaBuilder n’est pas un exécutable Linux x86-64 valide : %s\n' "$JSONSCHEMABUILDER_EXECUTABLE" >&2
  exit 1
fi
JSONSCHEMABUILDER_SMOKE_DIR="$HOST_TOOLS_DIR/jsonschemabuilder-smoke"
JSONSCHEMA_DIR="$SOURCE_DIR/xbmc/interfaces/json-rpc/schema"
mkdir -p "$JSONSCHEMABUILDER_SMOKE_DIR"
(
  cd "$JSONSCHEMABUILDER_SMOKE_DIR"
  "$JSONSCHEMABUILDER_EXECUTABLE" \
    "$JSONSCHEMA_DIR/version.txt" \
    "$JSONSCHEMA_DIR/license.txt" \
    "$JSONSCHEMA_DIR/methods.json" \
    "$JSONSCHEMA_DIR/types.json" \
    "$JSONSCHEMA_DIR/notifications.json"
)
if [[ ! -s "$JSONSCHEMABUILDER_SMOKE_DIR/ServiceDescription.h" ]]; then
  printf 'Erreur : le smoke JsonSchemaBuilder n’a pas généré ServiceDescription.h.\n' >&2
  exit 1
fi
printf 'JsonSchemaBuilder hôte : %s\n' "$JSONSCHEMABUILDER_EXECUTABLE"

if [[ "$MODE" == "--prepare-only" ]]; then
  {
    printf 'Kodi version: %s\nKodi commit: %s\n' "$KODI_VERSION" "$ACTUAL_COMMIT"
    printf 'OrbisSDK root: %s\n' "$SDK_ROOT"
    printf 'Orbis dependency prefix: %s\n' "$DEPS_PREFIX"
    printf 'Meson cross-file: %s\n' "$DEPS_PREFIX/meson/orbis.ini"
    printf 'Kodi Orbis patch SHA-256: %s\n' "$(sha256sum "$PATCH_FILE" | awk '{print $1}')"
    printf 'Kodi FFmpeg patch SHA-256: %s\n' "$(sha256sum "$FFMPEG_PATCH_FILE" | awk '{print $1}')"
    printf 'Kodi XBTFReader patch SHA-256 : %s\n' "$(sha256sum "$XBTFREADER_PATCH_FILE" | awk '{print $1}')"
    printf 'Kodi Filesystem statfs patch SHA-256 : %s\n' "$(sha256sum "$STATFS_PATCH_FILE" | awk '{print $1}')"
    printf 'Kodi FFmpeg pkg-config patch SHA-256: %s\n' "$(sha256sum "$FFMPEG_PKG_CONFIG_PATCH_FILE" | awk '{print $1}')"
    printf 'TexturePacker host: %s\n' "$TEXTUREPACKER_EXECUTABLE"
    printf 'TexturePacker SHA-256: %s\n' "$(sha256sum "$TEXTUREPACKER_EXECUTABLE" | awk '{print $1}')"
    printf 'JsonSchemaBuilder host: %s\n' "$JSONSCHEMABUILDER_EXECUTABLE"
    printf 'JsonSchemaBuilder SHA-256: %s\n' "$(sha256sum "$JSONSCHEMABUILDER_EXECUTABLE" | awk '{print $1}')"
    printf 'Preparation: SUCCESS\n'
    printf 'Kodi CMake configure: separate explicit step (configure-kodi.sh configure)\n'
  } > "$HOST_TOOLS_DIR/summary.txt"
  printf 'Préparation Kodi validée. La configuration CMake cible est volontairement séparée.\n'
  exit 0
fi

FLATBUFFERS_LOCK="$PROJECT_ROOT/toolchain/flatbuffers-23.3.3.lock"
EXPECTED_FLATBUFFERS_VERSION="$(awk -F= '{sub(/\r$/, "")} $1 == "version" {n++; v=substr($0,index($0,"=")+1)} END {if(n!=1 || v=="") exit 1; print v}' "$FLATBUFFERS_LOCK")"
FLATC_EXECUTABLE="${KODI_HOST_TOOLS_ROOT:-/opt/kodi-host-tools}/flatbuffers-${EXPECTED_FLATBUFFERS_VERSION}/bin/flatc"
[[ -x "$FLATC_EXECUTABLE" ]] || { printf 'Erreur : flatc hôte absent. Exécutez build-flatbuffers-orbis.sh : %s\n' "$FLATC_EXECUTABLE" >&2; exit 1; }
[[ "$("$FLATC_EXECUTABLE" --version)" == "flatc version $EXPECTED_FLATBUFFERS_VERSION" ]] || { printf 'Erreur : version flatc hôte incorrecte.\n' >&2; exit 1; }
if [[ -e "$BUILD_DIR" && ! -d "$BUILD_DIR" ]]; then
  printf 'Erreur : le chemin de build Kodi existe et n’est pas un répertoire : %s\n' "$BUILD_DIR" >&2
  exit 1
fi
if [[ -f "$BUILD_DIR/CMakeCache.txt" ]]; then
  CACHED_TOOLCHAIN_ID="$(sed -n 's/^KODI_HOST_TOOLCHAIN_ID:INTERNAL=//p' "$BUILD_DIR/CMakeCache.txt")"
  if [[ "$CACHED_TOOLCHAIN_ID" != "$HOST_TOOLCHAIN_ID" ]]; then
    printf 'Cache Kodi absent ou incompatible : toolchain en cache=%s, active=%s. Recréation de %s.\n' \
      "${CACHED_TOOLCHAIN_ID:-non identifiée}" "$HOST_TOOLCHAIN_ID" "$BUILD_DIR"
    rm -rf -- "$BUILD_DIR"
  fi
fi
mkdir -p "$BUILD_DIR"
printf '%s\n' '=== Configuration CMake minimale Orbis ==='
set -o pipefail
cmake -S "$SOURCE_DIR" -B "$BUILD_DIR" -G Ninja \
  -DCMAKE_TOOLCHAIN_FILE="$PROJECT_ROOT/toolchain/cmake/kodi-orbis.cmake" \
  -DORBIS_SDK_BUNDLE_ROOT="$SDK_ROOT" \
  -DORBIS_DEPS_PREFIX="$DEPS_PREFIX" \
  -DKODI_HOST_TOOLCHAIN_ID:INTERNAL="$HOST_TOOLCHAIN_ID" \
  -DFLATBUFFERS_FLATC_EXECUTABLE:FILEPATH="$FLATC_EXECUTABLE" \
  -DCORE_SYSTEM_NAME=orbis \
  -DCORE_PLATFORM_NAME=orbis \
  -DFFMPEG_EXTRA_FLAGS="--target-os=freebsd --disable-lzma --disable-xlib" \
  -DUSE_INTERNAL_LIBS:BOOL=OFF \
  -DENABLE_INTERNAL_FLATBUFFERS:BOOL=OFF \
  -DENABLE_INTERNAL_FMT:BOOL=OFF \
  -DENABLE_INTERNAL_SPDLOG:BOOL=ON \
  -DENABLE_INTERNAL_FSTRCMP:BOOL=OFF \
  -DENABLE_INTERNAL_RapidJSON:BOOL=OFF \
  -DENABLE_INTERNAL_PCRE:BOOL=OFF \
  -DENABLE_INTERNAL_TAGLIB:BOOL=ON \
  -DENABLE_INTERNAL_TINYXML2:BOOL=ON \
  -DENABLE_INTERNAL_UDFREAD:BOOL=ON \
  -DWITH_TEXTUREPACKER="$TEXTUREPACKER_EXECUTABLE" \
  -DWITH_JSONSCHEMABUILDER:PATH="$HOST_TOOLS_DIR/bin" \
  -DJSONSCHEMABUILDER_EXECUTABLE:FILEPATH="$JSONSCHEMABUILDER_EXECUTABLE" \
  -DENABLE_TESTING=OFF \
  -DENABLE_PYTHON=OFF \
  -DENABLE_DVDCSS=OFF \
  -DENABLE_UPNP=OFF \
  -DENABLE_AIRTUNES=OFF \
  -DENABLE_OPTICAL=OFF \
  -DENABLE_XSLT=OFF \
  2>&1 | tee "$BUILD_DIR/configure.log"

for entry in 'CORE_SYSTEM_NAME:STRING=orbis' 'CORE_PLATFORM_NAME:STRING=orbis'; do
  if ! grep -Fxq "$entry" "$BUILD_DIR/CMakeCache.txt"; then
    printf 'Erreur : identité Kodi attendue absente du cache CMake : %s\n' "$entry" >&2
    exit 1
  fi
done

{
  printf 'Kodi version: %s\nKodi commit: %s\n' "$KODI_VERSION" "$ACTUAL_COMMIT"
  printf 'OrbisSDK root: %s\n' "$SDK_ROOT"
  printf 'Orbis dependency prefix: %s\n' "$DEPS_PREFIX"
  printf 'Meson cross-file: %s\n' "$DEPS_PREFIX/meson/orbis.ini"
  printf 'Kodi Orbis patch SHA-256: %s\n' "$(sha256sum "$PATCH_FILE" | awk '{print $1}')"
  printf 'Kodi FFmpeg patch SHA-256: %s\n' "$(sha256sum "$FFMPEG_PATCH_FILE" | awk '{print $1}')"
  printf 'Kodi XBTFReader patch SHA-256 : %s\n' "$(sha256sum "$XBTFREADER_PATCH_FILE" | awk '{print $1}')"
  printf 'Kodi Filesystem statfs patch SHA-256 : %s\n' "$(sha256sum "$STATFS_PATCH_FILE" | awk '{print $1}')"
  printf 'Kodi FFmpeg pkg-config patch SHA-256: %s\n' "$(sha256sum "$FFMPEG_PKG_CONFIG_PATCH_FILE" | awk '{print $1}')"
  printf 'TexturePacker host: %s\n' "$TEXTUREPACKER_EXECUTABLE"
  printf 'TexturePacker SHA-256: %s\n' "$(sha256sum "$TEXTUREPACKER_EXECUTABLE" | awk '{print $1}')"
  printf 'JsonSchemaBuilder host: %s\n' "$JSONSCHEMABUILDER_EXECUTABLE"
  printf 'JsonSchemaBuilder SHA-256: %s\n' "$(sha256sum "$JSONSCHEMABUILDER_EXECUTABLE" | awk '{print $1}')"
  printf 'CMake: %s\n' "$(cmake --version | head -n 1)"
  printf 'Ninja: %s\n' "$(ninja --version)"
  printf 'Kodi platform: %s\n' "$(grep -m1 '^CORE_SYSTEM_NAME:STRING=' "$BUILD_DIR/CMakeCache.txt" | cut -d= -f2-)"
  printf 'Configuration: SUCCESS\n'
} > "$BUILD_DIR/summary.txt"

printf 'Configuration réussie. Build directory : %s\n' "$BUILD_DIR"
