#!/usr/bin/env bash
set -Eeuo pipefail
source "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)/host-tools-env.sh"

SCRIPT_DIR="$(cd -- "$(dirname -- "$0")" && pwd -P)"
PROJECT_ROOT="$(cd -- "$SCRIPT_DIR/../.." && pwd -P)"
LOCK_FILE="$PROJECT_ROOT/toolchain/freetype-2.13.2.lock"
SDK_ROOT="$(printenv ORBIS_SDK_BUNDLE || true)"
DEPS_PREFIX="$(printenv ORBIS_DEPS_PREFIX || true)"
if [[ -z "$DEPS_PREFIX" ]]; then
  DEPS_PREFIX="$PROJECT_ROOT/build/deps-orbis"
fi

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

for key in version archive url sha512; do
  if ! lock_value "$key" >/dev/null; then
    printf 'Erreur : clé absente, vide ou dupliquée dans %s : %s\n' "$LOCK_FILE" "$key" >&2
    exit 1
  fi
done

VERSION="$(lock_value version)"
ARCHIVE="$(lock_value archive)"
URL="$(lock_value url)"
SHA512="$(lock_value sha512)"

if [[ "$ARCHIVE" != "freetype-$VERSION.tar.xz" || "$URL" != "https://download.savannah.gnu.org/releases/freetype/$ARCHIVE" ]]; then
  printf 'Erreur : source FreeType inattendue dans %s.\n' "$LOCK_FILE" >&2
  exit 1
fi
if [[ ! "$SHA512" =~ ^[[:xdigit:]]{128}$ ]]; then
  printf 'Erreur : SHA-512 invalide dans %s.\n' "$LOCK_FILE" >&2
  exit 1
fi
if [[ -z "$SDK_ROOT" ]]; then
  printf 'Erreur : définissez ORBIS_SDK_BUNDLE vers la racine du bundle orbis-sdk-v1.\n' >&2
  exit 2
fi
SDK_ROOT="$(realpath -e -- "$SDK_ROOT")"
if [[ ! -f "$SDK_ROOT/toolchain/orbis-sdk.cmake" ]]; then
  printf 'Erreur : toolchain OrbisSDK introuvable dans %s.\n' "$SDK_ROOT" >&2
  exit 1
fi

for tool in curl sha512sum tar cmake ninja clang clang++ llvm-ar llvm-ranlib llvm-strip ld.lld pkg-config readelf nm; do
  if ! command -v "$tool" >/dev/null 2>&1; then
    printf 'Erreur : outil hôte requis introuvable : %s.\n' "$tool" >&2
    exit 2
  fi
done

DEPS_PREFIX="$(mkdir -p "$DEPS_PREFIX" && realpath -e -- "$DEPS_PREFIX")"
if [[ "$DEPS_PREFIX" == "$SDK_ROOT" || "$DEPS_PREFIX" == "$SDK_ROOT/"* ]]; then
  printf 'Erreur : le préfixe cible ne doit pas être créé dans le bundle OrbisSDK.\n' >&2
  exit 1
fi

export ORBIS_DEPS_PREFIX="$DEPS_PREFIX"
bash "$PROJECT_ROOT/toolchain/scripts/prepare-orbis-deps.sh"

SOURCE_CACHE="$PROJECT_ROOT/build/sources"
SOURCE_ARCHIVE="$SOURCE_CACHE/$ARCHIVE"
SOURCE_DIR="$SOURCE_CACHE/freetype-$VERSION"
BUILD_ROOT="$DEPS_PREFIX/work/freetype-bootstrap-$HOST_TOOLCHAIN_ID"
BUILD_DIR="$BUILD_ROOT/build"
SMOKE_DIR="$BUILD_ROOT/smoke"
LOG_DIR="$DEPS_PREFIX/logs"
mkdir -p "$SOURCE_CACHE" "$BUILD_ROOT" "$LOG_DIR"

if [[ -f "$SOURCE_ARCHIVE" ]]; then
  ACTUAL_SHA512="$(sha512sum "$SOURCE_ARCHIVE" | awk '{print $1}')"
  if [[ "$ACTUAL_SHA512" != "$SHA512" ]]; then
    printf 'Erreur : archive FreeType présente mais empreinte incorrecte.\nAttendu : %s\nObtenu : %s\n' "$SHA512" "$ACTUAL_SHA512" >&2
    exit 1
  fi
else
  TEMP_ARCHIVE="$SOURCE_ARCHIVE.part"
  curl --fail --location --retry 2 --connect-timeout 15 --max-time 180 "$URL" --output "$TEMP_ARCHIVE"
  ACTUAL_SHA512="$(sha512sum "$TEMP_ARCHIVE" | awk '{print $1}')"
  if [[ "$ACTUAL_SHA512" != "$SHA512" ]]; then
    rm -f -- "$TEMP_ARCHIVE"
    printf 'Erreur : SHA-512 de l’archive téléchargée incorrect.\nAttendu : %s\nObtenu : %s\n' "$SHA512" "$ACTUAL_SHA512" >&2
    exit 1
  fi
  mv -- "$TEMP_ARCHIVE" "$SOURCE_ARCHIVE"
fi

if [[ -d "$SOURCE_DIR" ]]; then
  if [[ ! -f "$SOURCE_DIR/.source-sha512" ]] || [[ "$(cat "$SOURCE_DIR/.source-sha512")" != "$SHA512" ]]; then
    printf 'Erreur : source FreeType existante sans marqueur d’intégrité correspondant : %s\n' "$SOURCE_DIR" >&2
    exit 1
  fi
else
  mkdir -p "$SOURCE_DIR"
  tar -xf "$SOURCE_ARCHIVE" --strip-components=1 -C "$SOURCE_DIR"
  printf '%s\n' "$SHA512" > "$SOURCE_DIR/.source-sha512"
fi
if [[ ! -f "$SOURCE_DIR/CMakeLists.txt" || ! -f "$SOURCE_DIR/include/ft2build.h" ]]; then
  printf 'Erreur : archive FreeType extraite incomplète : %s\n' "$SOURCE_DIR" >&2
  exit 1
fi

cache_value() {
  local key="$1"
  awk -F= -v key="$key" '$1 ~ ("^" key ":") { count++; value=substr($0, index($0, "=") + 1) } END { if (count != 1) exit 1; print value }' "$BUILD_DIR/CMakeCache.txt"
}

if [[ -f "$BUILD_DIR/CMakeCache.txt" ]]; then
  for entry in \
    "CMAKE_HOME_DIRECTORY:$SOURCE_DIR" \
    "CMAKE_TOOLCHAIN_FILE:$PROJECT_ROOT/toolchain/cmake/orbis-sdk-base.cmake" \
    "CMAKE_C_COMPILER:$(command -v clang)" \
    "CMAKE_CXX_COMPILER:$(command -v clang++)" \
    "ORBIS_DEPS_PREFIX:$DEPS_PREFIX"; do
    key="${entry%%:*}"
    expected="${entry#*:}"
    actual="$(cache_value "$key")" || {
      printf 'Erreur : entrée %s absente ou ambiguë dans le cache CMake FreeType : %s\n' "$key" "$BUILD_DIR" >&2
      exit 1
    }
    if [[ "$actual" != "$expected" ]]; then
      printf 'Erreur : cache CMake FreeType incompatible (%s=%s, attendu %s) : %s\n' "$key" "$actual" "$expected" "$BUILD_DIR" >&2
      exit 1
    fi
  done
elif [[ -d "$BUILD_DIR" ]] && [[ -n "$(find "$BUILD_DIR" -mindepth 1 -maxdepth 1 -print -quit)" ]]; then
  printf 'Erreur : répertoire de build FreeType non vide sans cache CMake : %s\n' "$BUILD_DIR" >&2
  exit 1
fi

JOBS="$(printenv JOBS || true)"
if [[ -z "$JOBS" ]]; then
  JOBS="$(nproc)"
fi
if [[ ! "$JOBS" =~ ^[1-9][0-9]*$ ]]; then
  printf 'Erreur : JOBS doit être un entier strictement positif.\n' >&2
  exit 2
fi

export PKG_CONFIG="$DEPS_PREFIX/bin/orbis-pkg-config"
export PKG_CONFIG_LIBDIR="$DEPS_PREFIX/lib/pkgconfig"
unset PKG_CONFIG_PATH PKG_CONFIG_SYSROOT_DIR

printf '=== Configuration FreeType %s (bootstrap sans HarfBuzz) ===\n' "$VERSION"
cmake -S "$SOURCE_DIR" -B "$BUILD_DIR" -G Ninja \
  -DCMAKE_TOOLCHAIN_FILE="$PROJECT_ROOT/toolchain/cmake/orbis-sdk-base.cmake" \
  -DCMAKE_POLICY_VERSION_MINIMUM=3.5 \
  -DORBIS_SDK_BUNDLE_ROOT="$SDK_ROOT" \
  -DORBIS_DEPS_PREFIX="$DEPS_PREFIX" \
  -DCMAKE_BUILD_TYPE=Release \
  -DCMAKE_INSTALL_PREFIX="$DEPS_PREFIX" \
  -DCMAKE_INSTALL_LIBDIR=lib \
  -DCMAKE_INSTALL_INCLUDEDIR=include \
  -DBUILD_SHARED_LIBS=OFF \
  -DFT_DISABLE_ZLIB=ON \
  -DFT_DISABLE_BZIP2=ON \
  -DFT_DISABLE_PNG=ON \
  -DFT_DISABLE_HARFBUZZ=ON \
  -DFT_DISABLE_BROTLI=ON \
  2>&1 | tee "$LOG_DIR/freetype-bootstrap-configure.log"

printf '=== Compilation FreeType bootstrap ===\n'
cmake --build "$BUILD_DIR" --parallel "$JOBS" --verbose \
  2>&1 | tee "$LOG_DIR/freetype-bootstrap-build.log"

printf '=== Installation FreeType bootstrap ===\n'
cmake --install "$BUILD_DIR" \
  2>&1 | tee "$LOG_DIR/freetype-bootstrap-install.log"

LIBRARY="$DEPS_PREFIX/lib/libfreetype.a"
PKG_CONFIG_FILE="$DEPS_PREFIX/lib/pkgconfig/freetype2.pc"
for artifact in \
  "$LIBRARY" \
  "$PKG_CONFIG_FILE" \
  "$DEPS_PREFIX/include/freetype2/ft2build.h" \
  "$DEPS_PREFIX/include/freetype2/freetype/config/ftoption.h"; do
  if [[ ! -s "$artifact" ]]; then
    printf 'Erreur : artefact FreeType bootstrap absent ou vide : %s\n' "$artifact" >&2
    exit 1
  fi
done

PKG_PREFIX="$(pkg-config --variable=prefix freetype2)"
if [[ "$(realpath -e -- "$PKG_PREFIX")" != "$DEPS_PREFIX" ]]; then
  printf 'Erreur : freetype2.pc résolu hors du préfixe cible : %s\n' "$PKG_PREFIX" >&2
  exit 1
fi
if ! pkg-config --exists freetype2; then
  printf 'Erreur : pkg-config ne détecte pas freetype2 dans le préfixe cible.\n' >&2
  exit 1
fi
PKG_FLAGS="$(pkg-config --cflags --libs freetype2)"
if [[ "$PKG_FLAGS" != *"-I$DEPS_PREFIX/include/freetype2"* || "$PKG_FLAGS" != *"-L$DEPS_PREFIX/lib"* ]]; then
  printf "Erreur : les drapeaux pkg-config FreeType ne pointent pas tous vers le préfixe cible : %s\n" "$PKG_FLAGS" >&2
  exit 1
fi
if grep -Eq '^[[:space:]]*#define[[:space:]]+FT_CONFIG_OPTION_USE_HARFBUZZ([[:space:]]|$)' "$DEPS_PREFIX/include/freetype2/freetype/config/ftoption.h"; then
  printf 'Erreur : le FreeType de bootstrap expose encore le support HarfBuzz.\n' >&2
  exit 1
fi
if ! nm -g --defined-only "$LIBRARY" | grep -E '[[:space:]]FT_Init_FreeType$' >/dev/null; then
  printf 'Erreur : symbole FT_Init_FreeType absent de libfreetype.a.\n' >&2
  exit 1
fi

printf '=== Test de liaison Orbis avec pkg-config ===\n'
cmake -S "$PROJECT_ROOT/toolchain/tests/freetype-bootstrap-smoke" -B "$SMOKE_DIR" -G Ninja \
  -DCMAKE_TOOLCHAIN_FILE="$PROJECT_ROOT/toolchain/cmake/orbis-sdk-base.cmake" \
  -DORBIS_SDK_BUNDLE_ROOT="$SDK_ROOT" \
  -DORBIS_DEPS_PREFIX="$DEPS_PREFIX" \
  2>&1 | tee "$LOG_DIR/freetype-bootstrap-smoke-configure.log"
cmake --build "$SMOKE_DIR" --parallel "$JOBS" --verbose \
  2>&1 | tee "$LOG_DIR/freetype-bootstrap-smoke-build.log"

SMOKE_BINARY="$SMOKE_DIR/freetype-bootstrap-smoke"
readelf -h "$SMOKE_BINARY" | grep -E 'Type:.*DYN.*Position-Independent Executable file' >/dev/null
readelf -d "$SMOKE_BINARY" | grep -F '[libkernel.so]' >/dev/null

{
  printf 'FreeType version: %s\n' "$VERSION"
  printf 'Archive SHA-512: %s\n' "$SHA512"
  printf 'Archive: %s\n' "$SOURCE_ARCHIVE"
  printf 'Library: %s\n' "$LIBRARY"
  printf 'Library size: %s bytes\n' "$(stat -c %s "$LIBRARY")"
  printf 'Library SHA-256: %s\n' "$(sha256sum "$LIBRARY" | awk '{print $1}')"
  printf 'pkg-config ABI version: %s\n' "$(pkg-config --modversion freetype2)"
  printf 'pkg-config prefix: %s\n' "$PKG_PREFIX"
  printf "pkg-config flags: %s\n" "$PKG_FLAGS"
  printf 'Smoke ELF: %s\n' "$SMOKE_BINARY"
  printf 'Build: SUCCESS\n'
  printf 'HarfBuzz support: DISABLED (bootstrap stage only)\n'
  printf 'PS4 execution: NOT TESTED\n'
} | tee "$LOG_DIR/freetype-bootstrap-summary.txt"

printf 'Succès : FreeType bootstrap est compilé, installé et lié dans un ELF Orbis de contrôle.\n'
