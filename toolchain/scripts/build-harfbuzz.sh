#!/usr/bin/env bash
set -Eeuo pipefail
source "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)/host-tools-env.sh"

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
PROJECT_ROOT="$(cd -- "$SCRIPT_DIR/../.." && pwd -P)"
LOCK_FILE="$PROJECT_ROOT/toolchain/harfbuzz-8.3.0.lock"
SDK_ROOT="${ORBIS_SDK_BUNDLE:-}"
DEPS_PREFIX="${ORBIS_DEPS_PREFIX:-$PROJECT_ROOT/build/deps-orbis}"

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
    printf 'Erreur : verrou HarfBuzz invalide (%s).\n' "$key" >&2
    exit 1
  fi
done

VERSION="$(lock_value version)"
ARCHIVE="$(lock_value archive)"
URL="$(lock_value url)"
SHA512="$(lock_value sha512)"
if [[ "$ARCHIVE" != "harfbuzz-$VERSION.tar.xz" ||
      "$URL" != "https://github.com/harfbuzz/harfbuzz/releases/download/$VERSION/$ARCHIVE" ||
      ! "$SHA512" =~ ^[[:xdigit:]]{128}$ ]]; then
  printf 'Erreur : source ou SHA-512 HarfBuzz invalide.\n' >&2
  exit 1
fi

if [[ -z "$SDK_ROOT" ]]; then
  printf 'Erreur : définissez ORBIS_SDK_BUNDLE vers la racine du bundle orbis-sdk-v1.\n' >&2
  exit 2
fi
SDK_ROOT="$(realpath -e -- "$SDK_ROOT")"
if [[ ! -f "$SDK_ROOT/toolchain/orbis-sdk.cmake" ]]; then
  printf 'Erreur : toolchain OrbisSDK absente dans %s.\n' "$SDK_ROOT" >&2
  exit 1
fi

for tool in curl sha512sum tar meson ninja clang clang++ llvm-ar llvm-strip pkg-config cmake readelf nm; do
  if ! command -v "$tool" >/dev/null 2>&1; then
    printf 'Erreur : outil requis introuvable : %s.\n' "$tool" >&2
    exit 2
  fi
done

MESON_VERSION="$(meson --version)"
python3 - "$MESON_VERSION" <<'PY'
import sys

version = tuple(int(part) for part in sys.argv[1].split(".")[:2])
if version < (1, 3):
    raise SystemExit("Erreur : HarfBuzz 8.3.0 exige Meson >= 1.3.0.")
PY

DEPS_PREFIX="$(mkdir -p "$DEPS_PREFIX" && realpath -e -- "$DEPS_PREFIX")"
if [[ "$DEPS_PREFIX" == "$SDK_ROOT" || "$DEPS_PREFIX" == "$SDK_ROOT/"* ]]; then
  printf 'Erreur : le préfixe de dépendances ne doit pas être situé dans le SDK.\n' >&2
  exit 1
fi

export ORBIS_DEPS_PREFIX="$DEPS_PREFIX"
bash "$PROJECT_ROOT/toolchain/scripts/prepare-orbis-deps.sh"

PKG_CONFIG_WRAPPER="$DEPS_PREFIX/bin/orbis-pkg-config"
MESON_CROSS_FILE="$DEPS_PREFIX/meson/orbis.ini"
if [[ ! -x "$PKG_CONFIG_WRAPPER" || ! -s "$MESON_CROSS_FILE" ]]; then
  printf 'Erreur : cross-file Meson ou wrapper pkg-config Orbis absent.\n' >&2
  exit 1
fi

export PKG_CONFIG="$PKG_CONFIG_WRAPPER"
export PKG_CONFIG_LIBDIR="$DEPS_PREFIX/lib/pkgconfig"
unset PKG_CONFIG_PATH PKG_CONFIG_SYSROOT_DIR

if ! "$PKG_CONFIG_WRAPPER" --exists freetype2; then
  printf 'Erreur : FreeType bootstrap absent du préfixe Orbis.\n' >&2
  exit 1
fi
if [[ ! -s "$DEPS_PREFIX/lib/libfreetype.a" ||
      ! -s "$DEPS_PREFIX/include/freetype2/freetype/config/ftoption.h" ]]; then
  printf 'Erreur : artefacts FreeType bootstrap absents.\n' >&2
  exit 1
fi
FREETYPE_PREFIX="$("$PKG_CONFIG_WRAPPER" --variable=prefix freetype2)"
if [[ "$(realpath -e -- "$FREETYPE_PREFIX")" != "$DEPS_PREFIX" ]]; then
  printf 'Erreur : freetype2.pc est résolu hors du préfixe Orbis : %s\n' "$FREETYPE_PREFIX" >&2
  exit 1
fi
if grep -Eq '^[[:space:]]*#define[[:space:]]+FT_CONFIG_OPTION_USE_HARFBUZZ([[:space:]]|$)' \
  "$DEPS_PREFIX/include/freetype2/freetype/config/ftoption.h"; then
  printf 'Erreur : FreeType final détecté ; HarfBuzz exige le bootstrap sans support HarfBuzz.\n' >&2
  exit 1
fi

SOURCE_CACHE="$PROJECT_ROOT/build/sources"
SOURCE_ARCHIVE="$SOURCE_CACHE/$ARCHIVE"
SOURCE_DIR="$SOURCE_CACHE/harfbuzz-$VERSION"
BUILD_ROOT="$DEPS_PREFIX/work/harfbuzz-orbis-$HOST_TOOLCHAIN_ID"
BUILD_DIR="$BUILD_ROOT/build"
SMOKE_DIR="$BUILD_ROOT/smoke"
LOG_DIR="$DEPS_PREFIX/logs"
mkdir -p "$SOURCE_CACHE" "$BUILD_ROOT" "$LOG_DIR"

if [[ -f "$SOURCE_ARCHIVE" ]]; then
  ACTUAL_SHA512="$(sha512sum "$SOURCE_ARCHIVE" | awk '{print $1}')"
  if [[ "$ACTUAL_SHA512" != "$SHA512" ]]; then
    printf 'Erreur : archive HarfBuzz en cache avec un SHA-512 incorrect.\n' >&2
    exit 1
  fi
else
  TEMP_ARCHIVE="$SOURCE_ARCHIVE.part"
  curl --fail --location --retry 2 --connect-timeout 15 --max-time 180 \
    "$URL" --output "$TEMP_ARCHIVE"
  ACTUAL_SHA512="$(sha512sum "$TEMP_ARCHIVE" | awk '{print $1}')"
  if [[ "$ACTUAL_SHA512" != "$SHA512" ]]; then
    rm -f -- "$TEMP_ARCHIVE"
    printf 'Erreur : SHA-512 de l’archive HarfBuzz téléchargée incorrect.\n' >&2
    exit 1
  fi
  mv -- "$TEMP_ARCHIVE" "$SOURCE_ARCHIVE"
fi

if [[ -d "$SOURCE_DIR" ]]; then
  if [[ ! -f "$SOURCE_DIR/.source-sha512" ||
        "$(cat "$SOURCE_DIR/.source-sha512")" != "$SHA512" ]]; then
    printf 'Erreur : source HarfBuzz existante sans marqueur d’intégrité correspondant : %s\n' \
      "$SOURCE_DIR" >&2
    exit 1
  fi
else
  mkdir -p "$SOURCE_DIR"
  tar -xf "$SOURCE_ARCHIVE" --strip-components=1 -C "$SOURCE_DIR"
  printf '%s\n' "$SHA512" > "$SOURCE_DIR/.source-sha512"
fi
if [[ ! -f "$SOURCE_DIR/meson.build" || ! -f "$SOURCE_DIR/src/hb-ft.h" ||
      ! -f "$SOURCE_DIR/src/hb-ft.cc" ]]; then
  printf 'Erreur : archive HarfBuzz extraite incomplète : %s\n' "$SOURCE_DIR" >&2
  exit 1
fi
PATCH_FILE="$PROJECT_ROOT/toolchain/patches/harfbuzz/0001-force-canonical-pkgconfig-dir.patch"
PATCH_SHA256="$(sha256sum "$PATCH_FILE" | awk '{print $1}')"
PATCH_MARKER="$SOURCE_DIR/.project-patch-sha256"
if [[ -f "$PATCH_MARKER" ]]; then
  if [[ "$(cat "$PATCH_MARKER")" != "$PATCH_SHA256" ]] ||
     ! git -C "$SOURCE_DIR" apply --reverse --check "$PATCH_FILE"; then
    printf 'Erreur : patch HarfBuzz déjà appliqué mais son empreinte ou son contenu diverge.\n' >&2
    exit 1
  fi
else
  if ! git -C "$SOURCE_DIR" apply --check "$PATCH_FILE"; then
    printf 'Erreur : le patch HarfBuzz ne correspond pas à la source verrouillée.\n' >&2
    exit 1
  fi
  git -C "$SOURCE_DIR" apply "$PATCH_FILE"
  printf '%s\n' "$PATCH_SHA256" > "$PATCH_MARKER"
fi

BUILD_ID_FILE="$BUILD_ROOT/build-inputs.txt"
EXPECTED_BUILD_ID="source=$SOURCE_DIR
sha512=$SHA512
patch_sha256=$PATCH_SHA256
cross=$MESON_CROSS_FILE
cross_sha256=$(sha256sum "$MESON_CROSS_FILE" | awk '{print $1}')
prefix=$DEPS_PREFIX
meson=$MESON_VERSION"
if [[ -f "$BUILD_DIR/meson-private/coredata.dat" ]]; then
  if [[ ! -f "$BUILD_ID_FILE" || "$(cat "$BUILD_ID_FILE")" != "$EXPECTED_BUILD_ID" ]]; then
    printf 'Erreur : cache Meson lié à d’autres entrées ; aucune suppression automatique : %s\n' \
      "$BUILD_DIR" >&2
    exit 1
  fi
elif [[ -d "$BUILD_DIR" ]] &&
     [[ -n "$(find "$BUILD_DIR" -mindepth 1 -maxdepth 1 -print -quit)" ]]; then
  printf 'Erreur : répertoire Meson non vide sans cache valide : %s\n' "$BUILD_DIR" >&2
  exit 1
fi

JOBS="${JOBS:-$(nproc)}"
if [[ ! "$JOBS" =~ ^[1-9][0-9]*$ ]]; then
  printf 'Erreur : JOBS doit être un entier strictement positif.\n' >&2
  exit 2
fi

printf '=== Configuration HarfBuzz %s avec FreeType bootstrap Orbis ===\n' "$VERSION"
meson setup "$BUILD_DIR" "$SOURCE_DIR" \
  --cross-file "$MESON_CROSS_FILE" \
  --prefix "$DEPS_PREFIX" \
  --libdir lib \
  --buildtype release \
  --wrap-mode nodownload \
  -Ddocs=disabled \
  -Dtests=disabled \
  -Dicu_builtin=false \
  -Dfreetype=enabled \
  -Dintrospection=disabled \
  -Ddefault_library=static \
  2>&1 | tee "$LOG_DIR/harfbuzz-configure.log"
printf '%s' "$EXPECTED_BUILD_ID" > "$BUILD_ID_FILE"

printf '=== Compilation HarfBuzz ===\n'
ninja -C "$BUILD_DIR" -v -j "$JOBS" 2>&1 | tee "$LOG_DIR/harfbuzz-build.log"
printf '=== Installation HarfBuzz ===\n'
meson install -C "$BUILD_DIR" 2>&1 | tee "$LOG_DIR/harfbuzz-install.log"

LIBRARY="$DEPS_PREFIX/lib/libharfbuzz.a"
PKG_CONFIG_FILE="$DEPS_PREFIX/lib/pkgconfig/harfbuzz.pc"
if [[ ! -s "$PKG_CONFIG_FILE" ]]; then
  printf 'Erreur : harfbuzz.pc absent du répertoire canonique lib/pkgconfig.\n' >&2
  exit 1
fi

for artifact in \
  "$LIBRARY" \
  "$PKG_CONFIG_FILE" \
  "$DEPS_PREFIX/include/harfbuzz/hb.h" \
  "$DEPS_PREFIX/include/harfbuzz/hb-ft.h"; do
  if [[ ! -s "$artifact" ]]; then
    printf 'Erreur : artefact HarfBuzz absent ou vide : %s\n' "$artifact" >&2
    exit 1
  fi
done

PKG_PREFIX="$("$PKG_CONFIG_WRAPPER" --variable=prefix harfbuzz)"
if [[ "$(realpath -e -- "$PKG_PREFIX")" != "$DEPS_PREFIX" ]]; then
  printf 'Erreur : harfbuzz.pc est résolu hors du préfixe Orbis : %s\n' "$PKG_PREFIX" >&2
  exit 1
fi
if ! "$PKG_CONFIG_WRAPPER" --exists harfbuzz freetype2; then
  printf 'Erreur : métadonnées pkg-config HarfBuzz/FreeType incomplètes.\n' >&2
  exit 1
fi
PKG_FLAGS="$("$PKG_CONFIG_WRAPPER" --cflags --libs harfbuzz freetype2)"
if [[ "$PKG_FLAGS" != *"-I$DEPS_PREFIX/include/harfbuzz"* ||
      "$PKG_FLAGS" != *"-I$DEPS_PREFIX/include/freetype2"* ||
      "$PKG_FLAGS" != *"-L$DEPS_PREFIX/lib"* ]]; then
  printf 'Erreur : drapeaux pkg-config hors préfixe Orbis : %s\n' "$PKG_FLAGS" >&2
  exit 1
fi
if ! nm -g --defined-only "$LIBRARY" | grep -E '[[:space:]]hb_ft_font_create_referenced$' >/dev/null; then
  printf 'Erreur : symbole hb-ft absent de libharfbuzz.a.\n' >&2
  exit 1
fi

printf '=== Test de liaison Orbis HarfBuzz + FreeType ===\n'
cmake -S "$PROJECT_ROOT/toolchain/tests/harfbuzz-orbis-smoke" -B "$SMOKE_DIR" -G Ninja \
  -DCMAKE_TOOLCHAIN_FILE="$PROJECT_ROOT/toolchain/cmake/orbis-sdk-base.cmake" \
  -DORBIS_SDK_BUNDLE_ROOT="$SDK_ROOT" \
  -DORBIS_DEPS_PREFIX="$DEPS_PREFIX" \
  2>&1 | tee "$LOG_DIR/harfbuzz-smoke-configure.log"
cmake --build "$SMOKE_DIR" --parallel "$JOBS" --verbose \
  2>&1 | tee "$LOG_DIR/harfbuzz-smoke-build.log"

SMOKE_BINARY="$SMOKE_DIR/harfbuzz-orbis-smoke"
readelf -h "$SMOKE_BINARY" | grep -E 'Type:.*DYN.*Position-Independent Executable file' >/dev/null
readelf -d "$SMOKE_BINARY" | grep -F '[libkernel.so]' >/dev/null
if ! nm -g "$SMOKE_BINARY" | grep -E '[[:space:]]hb_ft_font_create_referenced$' >/dev/null; then
  printf 'Erreur : symbole hb-ft absent du smoke test lié.\n' >&2
  exit 1
fi

{
  printf 'HarfBuzz version: %s\n' "$VERSION"
  printf 'Archive SHA-512: %s\n' "$SHA512"
  printf 'Archive: %s\n' "$SOURCE_ARCHIVE"
  printf 'Library: %s\n' "$LIBRARY"
  printf 'Library size: %s bytes\n' "$(stat -c %s "$LIBRARY")"
  printf 'Library SHA-256: %s\n' "$(sha256sum "$LIBRARY" | awk '{print $1}')"
  printf 'pkg-config version: %s\n' "$("$PKG_CONFIG_WRAPPER" --modversion harfbuzz)"
  printf 'pkg-config file: %s\n' "$PKG_CONFIG_FILE"
  printf 'pkg-config prefix: %s\n' "$PKG_PREFIX"
  printf 'pkg-config flags: %s\n' "$PKG_FLAGS"
  printf 'FreeType bootstrap: %s\n' "$FREETYPE_PREFIX"
  printf 'Smoke ELF: %s\n' "$SMOKE_BINARY"
  printf 'Meson version: %s\n' "$MESON_VERSION"
  printf 'Build: SUCCESS\n'
  printf 'FreeType integration: ENABLED\n'
  printf 'PS4 execution: NOT TESTED\n'
} | tee "$LOG_DIR/harfbuzz-summary.txt"

printf 'Succès : HarfBuzz est compilé, installé et lié dans un ELF Orbis de contrôle.\n'
