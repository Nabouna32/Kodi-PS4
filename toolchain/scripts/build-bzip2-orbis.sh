#!/usr/bin/env bash
set -Eeuo pipefail
source "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)/host-tools-env.sh"

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
PROJECT_ROOT="$(cd -- "$SCRIPT_DIR/../.." && pwd -P)"
LOCK_FILE="$PROJECT_ROOT/toolchain/bzip2-1.0.8.lock"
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
    printf 'Erreur : verrou BZip2 invalide (%s).\n' "$key" >&2
    exit 1
  fi
done

VERSION="$(lock_value version)"
ARCHIVE="$(lock_value archive)"
URL="$(lock_value url)"
SHA512="$(lock_value sha512)"
if [[ "$ARCHIVE" != "bzip2-$VERSION.tar.gz" ||
      "$URL" != "https://sourceware.org/pub/bzip2/$ARCHIVE" ||
      ! "$SHA512" =~ ^[[:xdigit:]]{128}$ ]]; then
  printf 'Erreur : source ou SHA-512 BZip2 invalide.\n' >&2
  exit 1
fi

if [[ -z "$SDK_ROOT" ]]; then
  printf 'Erreur : définissez ORBIS_SDK_BUNDLE vers la racine du bundle orbis-sdk-v1.\n' >&2
  exit 2
fi
SDK_ROOT="$(realpath -e -- "$SDK_ROOT")"
if [[ "$SDK_ROOT" == *'"'* || "$SDK_ROOT" == *$'\n'* || "$SDK_ROOT" == *$'\r'* ]]; then
  printf 'Erreur : le chemin du bundle SDK contient un caractère non représentable dans les flags Make.\n' >&2
  exit 1
fi
for required in \
  "$SDK_ROOT/sdk/include" \
  "$SDK_ROOT/sdk/lib" \
  "$SDK_ROOT/orbis-compat/include/orbis_prefix.h"; do
  if [[ ! -e "$required" ]]; then
    printf 'Erreur : composant OrbisSDK requis absent : %s\n' "$required" >&2
    exit 1
  fi
done

for tool in curl sha512sum tar clang llvm-ar llvm-ranlib llvm-nm readelf cmake ninja make install; do
  if ! command -v "$tool" >/dev/null 2>&1; then
    printf 'Erreur : outil requis introuvable : %s.\n' "$tool" >&2
    exit 2
  fi
done

CC="$(command -v clang)"
AR="$(command -v llvm-ar)"
RANLIB="$(command -v llvm-ranlib)"
NM="$(command -v llvm-nm)"
CLANG_VERSION="$("$CC" --version | awk 'NR == 1 { print; exit }')"

DEPS_PREFIX="$(mkdir -p "$DEPS_PREFIX" && realpath -e -- "$DEPS_PREFIX")"
if [[ "$DEPS_PREFIX" == "$SDK_ROOT" || "$DEPS_PREFIX" == "$SDK_ROOT/"* ]]; then
  printf 'Erreur : le préfixe de dépendances ne doit pas être situé dans le SDK.\n' >&2
  exit 1
fi
export ORBIS_DEPS_PREFIX="$DEPS_PREFIX"
bash "$PROJECT_ROOT/toolchain/scripts/prepare-orbis-deps.sh"

SOURCE_CACHE="$PROJECT_ROOT/build/sources"
SOURCE_ARCHIVE="$SOURCE_CACHE/$ARCHIVE"
SOURCE_DIR="$SOURCE_CACHE/bzip2-$VERSION"
BUILD_ROOT="$DEPS_PREFIX/work/bzip2-orbis-$HOST_TOOLCHAIN_ID"
BUILD_DIR="$BUILD_ROOT/source-build"
SMOKE_DIR="$BUILD_ROOT/smoke"
LOG_DIR="$DEPS_PREFIX/logs"
mkdir -p "$SOURCE_CACHE" "$BUILD_ROOT" "$LOG_DIR"

if [[ -f "$SOURCE_ARCHIVE" ]]; then
  ACTUAL_SHA512="$(sha512sum "$SOURCE_ARCHIVE" | awk '{print $1}')"
  if [[ "$ACTUAL_SHA512" != "$SHA512" ]]; then
    printf 'Erreur : archive BZip2 présente mais SHA-512 incorrect.\nAttendu : %s\nObtenu : %s\n' \
      "$SHA512" "$ACTUAL_SHA512" >&2
    exit 1
  fi
else
  TEMP_ARCHIVE="$SOURCE_ARCHIVE.part"
  curl --fail --location --retry 2 --connect-timeout 15 --max-time 180 \
    "$URL" --output "$TEMP_ARCHIVE"
  ACTUAL_SHA512="$(sha512sum "$TEMP_ARCHIVE" | awk '{print $1}')"
  if [[ "$ACTUAL_SHA512" != "$SHA512" ]]; then
    rm -f -- "$TEMP_ARCHIVE"
    printf 'Erreur : SHA-512 de l’archive BZip2 téléchargée incorrect.\nAttendu : %s\nObtenu : %s\n' \
      "$SHA512" "$ACTUAL_SHA512" >&2
    exit 1
  fi
  mv -- "$TEMP_ARCHIVE" "$SOURCE_ARCHIVE"
fi

if [[ -d "$SOURCE_DIR" ]]; then
  if [[ ! -f "$SOURCE_DIR/.source-sha512" ||
        "$(cat "$SOURCE_DIR/.source-sha512")" != "$SHA512" ]]; then
    printf 'Erreur : source BZip2 existante sans marqueur d’intégrité correspondant : %s\n' \
      "$SOURCE_DIR" >&2
    exit 1
  fi
else
  TEMP_SOURCE="$SOURCE_DIR.part.$$"
  mkdir -p "$TEMP_SOURCE"
  tar -xzf "$SOURCE_ARCHIVE" --strip-components=1 -C "$TEMP_SOURCE"
  if [[ ! -f "$TEMP_SOURCE/Makefile" || ! -f "$TEMP_SOURCE/bzlib.h" ||
        ! -f "$TEMP_SOURCE/bzlib.c" ]]; then
    printf 'Erreur : archive BZip2 extraite incomplète.\n' >&2
    exit 1
  fi
  printf '%s\n' "$SHA512" > "$TEMP_SOURCE/.source-sha512"
  mv -- "$TEMP_SOURCE" "$SOURCE_DIR"
fi

TARGET_TRIPLE="x86_64-pc-freebsd12-elf"
CFLAGS="--target=$TARGET_TRIPLE -fPIC -funwind-tables -D__PS4__ -DPS4 -D__ORBIS__ -D_BSD_SOURCE=1 -isysroot $SDK_ROOT/sdk -isystem $SDK_ROOT/orbis-compat/include -isystem $SDK_ROOT/sdk/include -D_FILE_OFFSET_BITS=64 -O2"
BUILD_ID_FILE="$BUILD_ROOT/build-inputs.txt"
EXPECTED_BUILD_ID="source=$SOURCE_DIR
sha512=$SHA512
sdk=$SDK_ROOT
target=$TARGET_TRIPLE
cc=$CC
clang_version=$CLANG_VERSION
ar=$AR
ranlib=$RANLIB
cflags=$CFLAGS"

if [[ -d "$BUILD_DIR" ]]; then
  if [[ ! -f "$BUILD_ID_FILE" || "$(cat "$BUILD_ID_FILE")" != "$EXPECTED_BUILD_ID" ]]; then
    printf 'Erreur : répertoire de build BZip2 existant associé à d’autres entrées ; aucune suppression automatique : %s\n' \
      "$BUILD_DIR" >&2
    exit 1
  fi
else
  mkdir -p "$BUILD_DIR"
  cp -a "$SOURCE_DIR/." "$BUILD_DIR/"
  printf '%s' "$EXPECTED_BUILD_ID" > "$BUILD_ID_FILE"
fi

JOBS="${JOBS:-$(nproc)}"
if [[ ! "$JOBS" =~ ^[1-9][0-9]*$ ]]; then
  printf 'Erreur : JOBS doit être un entier strictement positif.\n' >&2
  exit 2
fi

printf '=== Compilation BZip2 %s pour Orbis ===\n' "$VERSION"
printf 'Compilateur : %s (%s)\n' "$CC" "$CLANG_VERSION"
printf 'Cible : %s\n' "$TARGET_TRIPLE"
make -C "$BUILD_DIR" --jobs="$JOBS" libbz2.a \
  CC="$CC" AR="$AR" RANLIB="$RANLIB" CFLAGS="$CFLAGS" \
  2>&1 | tee "$LOG_DIR/bzip2-build.log"

LIBRARY="$BUILD_DIR/libbz2.a"
if [[ ! -s "$LIBRARY" || ! -s "$BUILD_DIR/bzlib.h" ]]; then
  printf 'Erreur : libbz2.a ou bzlib.h absent après compilation.\n' >&2
  exit 1
fi
if ! "$NM" -g --defined-only "$LIBRARY" | grep -E '[[:space:]]BZ2_bzBuffToBuffCompress$' >/dev/null ||
   ! "$NM" -g --defined-only "$LIBRARY" | grep -E '[[:space:]]BZ2_bzBuffToBuffDecompress$' >/dev/null; then
  printf 'Erreur : API compression/décompression absente de libbz2.a.\n' >&2
  exit 1
fi

TARGET_OBJECT="$BUILD_ROOT/bzip2-target-object.o"
"$AR" p "$LIBRARY" blocksort.o > "$TARGET_OBJECT"
readelf -h "$TARGET_OBJECT" | grep -E 'Machine:[[:space:]]+Advanced Micro Devices X86-64' >/dev/null

install -D -m 0644 "$LIBRARY" "$DEPS_PREFIX/lib/libbz2.a"
install -D -m 0644 "$BUILD_DIR/bzlib.h" "$DEPS_PREFIX/include/bzlib.h"

for host_tool in \
  "$DEPS_PREFIX/bin/bzip2" \
  "$DEPS_PREFIX/bin/bunzip2" \
  "$DEPS_PREFIX/bin/bzcat" \
  "$DEPS_PREFIX/bin/bzip2recover"; do
  if [[ -e "$host_tool" ]]; then
    printf 'Erreur : exécutable BZip2 inattendu dans le préfixe Orbis : %s\n' "$host_tool" >&2
    exit 1
  fi
done

if [[ -f "$SMOKE_DIR/CMakeCache.txt" ]]; then
  if ! grep -Fxq "CMAKE_HOME_DIRECTORY:INTERNAL=$PROJECT_ROOT/toolchain/tests/bzip2-orbis-smoke" "$SMOKE_DIR/CMakeCache.txt" ||
     ! grep -Eq "^CMAKE_TOOLCHAIN_FILE:[^=]+=$PROJECT_ROOT/toolchain/cmake/orbis-sdk-base.cmake$" "$SMOKE_DIR/CMakeCache.txt" ||
     ! grep -Eq "^ORBIS_DEPS_PREFIX:[^=]+=$DEPS_PREFIX$" "$SMOKE_DIR/CMakeCache.txt"; then
    printf 'Erreur : cache CMake du smoke BZip2 associé à une autre source, toolchain ou préfixe : %s\n' \
      "$SMOKE_DIR" >&2
    exit 1
  fi
elif [[ -d "$SMOKE_DIR" ]] &&
     [[ -n "$(find "$SMOKE_DIR" -mindepth 1 -maxdepth 1 -print -quit)" ]]; then
  printf 'Erreur : répertoire smoke BZip2 non vide sans cache CMake : %s\n' "$SMOKE_DIR" >&2
  exit 1
fi

printf '=== Liaison smoke test Orbis via FindBZip2 ===\n'
cmake -S "$PROJECT_ROOT/toolchain/tests/bzip2-orbis-smoke" -B "$SMOKE_DIR" -G Ninja \
  -DCMAKE_TOOLCHAIN_FILE="$PROJECT_ROOT/toolchain/cmake/orbis-sdk-base.cmake" \
  -DORBIS_SDK_BUNDLE_ROOT="$SDK_ROOT" \
  -DORBIS_DEPS_PREFIX="$DEPS_PREFIX" \
  2>&1 | tee "$LOG_DIR/bzip2-smoke-configure.log"
BZIP2_INCLUDE_PATH="$(sed -n 's/^BZIP2_INCLUDE_DIR:PATH=//p' "$SMOKE_DIR/CMakeCache.txt")"
BZIP2_LIBRARY_PATH="$(sed -n 's/^BZIP2_LIBRARY_RELEASE:FILEPATH=//p' "$SMOKE_DIR/CMakeCache.txt")"
if [[ -z "$BZIP2_INCLUDE_PATH" || -z "$BZIP2_LIBRARY_PATH" ||
      "$(realpath -e -- "$BZIP2_INCLUDE_PATH")" != "$DEPS_PREFIX/include" ||
      "$(realpath -e -- "$BZIP2_LIBRARY_PATH")" != "$DEPS_PREFIX/lib/libbz2.a" ]]; then
  printf 'Erreur : FindBZip2 a résolu les headers ou la bibliothèque hors du préfixe Orbis.\n' >&2
  printf 'Include : %s\nLibrary : %s\n' "$BZIP2_INCLUDE_PATH" "$BZIP2_LIBRARY_PATH" >&2
  exit 1
fi

cmake --build "$SMOKE_DIR" --parallel "$JOBS" --verbose \
  2>&1 | tee "$LOG_DIR/bzip2-smoke-build.log"

SMOKE_BINARY="$SMOKE_DIR/bzip2-orbis-smoke"
readelf -h "$SMOKE_BINARY" | grep -E 'Type:.*DYN.*Position-Independent Executable file' >/dev/null
readelf -d "$SMOKE_BINARY" | grep -F '[libkernel.so]' >/dev/null
if ! "$NM" -g "$SMOKE_BINARY" | grep -E '[[:space:]]BZ2_bzBuffToBuffCompress$' >/dev/null ||
   ! "$NM" -g "$SMOKE_BINARY" | grep -E '[[:space:]]BZ2_bzBuffToBuffDecompress$' >/dev/null; then
  printf 'Erreur : le smoke ELF ne lie pas les API BZip2 attendues.\n' >&2
  exit 1
fi

{
  printf 'BZip2 version: %s\n' "$VERSION"
  printf 'Archive SHA-512: %s\n' "$SHA512"
  printf 'Source archive: %s\n' "$SOURCE_ARCHIVE"
  printf 'Library: %s\n' "$DEPS_PREFIX/lib/libbz2.a"
  printf 'Library size: %s bytes\n' "$(stat -c %s "$DEPS_PREFIX/lib/libbz2.a")"
  printf 'Library SHA-256: %s\n' "$(sha256sum "$DEPS_PREFIX/lib/libbz2.a" | awk '{print $1}')"
  printf 'Header: %s\n' "$DEPS_PREFIX/include/bzlib.h"
  printf 'CMake FindBZip2 include: %s\n' "$BZIP2_INCLUDE_PATH"
  printf 'CMake FindBZip2 library: %s\n' "$BZIP2_LIBRARY_PATH"
  printf 'Target object: %s\n' "$TARGET_OBJECT"
  printf 'Smoke ELF: %s\n' "$SMOKE_BINARY"
  printf 'Compiler: %s\n' "$CLANG_VERSION"
  printf 'Build: SUCCESS\n'
  printf 'PS4 execution: NOT TESTED\n'
} | tee "$LOG_DIR/bzip2-summary.txt"

printf 'Succès : BZip2 est compilé et lié dans un ELF Orbis de contrôle.\n'
