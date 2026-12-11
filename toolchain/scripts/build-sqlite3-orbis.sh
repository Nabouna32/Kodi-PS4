#!/usr/bin/env bash
set -Eeuo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
PROJECT_ROOT="$(cd -- "$SCRIPT_DIR/../.." && pwd -P)"
source "$SCRIPT_DIR/host-tools-env.sh"

LOCK_FILE="$PROJECT_ROOT/toolchain/sqlite-3.39.4.lock"
KODI_LOCK="$PROJECT_ROOT/toolchain/kodi-omega-21.3.lock"
PATCH_DIR="$PROJECT_ROOT/toolchain/patches/sqlite3"
PATCH_DISABLE_CLI="$PATCH_DIR/001-Disable-sqlite3bin.patch"
PATCH_ORBIS_MMAP="$PATCH_DIR/sqlite3.c.patch"

lock_value() {
  awk -F= -v key="$2" '$1 == key { count++; value = substr($0, index($0, "=") + 1) } END { if (count != 1 || value == "") exit 1; print value }' "$1"
}

for key in version source_version archive url sha512 kodi_commit patchset_sha256; do
  lock_value "$LOCK_FILE" "$key" >/dev/null || { printf 'Verrou SQLite3 invalide : %s\n' "$key" >&2; exit 1; }
done

VERSION="$(lock_value "$LOCK_FILE" version)"
SOURCE_VERSION="$(lock_value "$LOCK_FILE" source_version)"
ARCHIVE="$(lock_value "$LOCK_FILE" archive)"
URL="$(lock_value "$LOCK_FILE" url)"
SHA512="$(lock_value "$LOCK_FILE" sha512)"
KODI_COMMIT="$(lock_value "$LOCK_FILE" kodi_commit)"
PATCHSET_SHA256="$(lock_value "$LOCK_FILE" patchset_sha256)"
EXPECTED_KODI_COMMIT="$(lock_value "$KODI_LOCK" commit)"

[[ "$VERSION" == 3.39.4 && "$SOURCE_VERSION" == 3390400 &&
   "$ARCHIVE" == "sqlite-autoconf-$SOURCE_VERSION.tar.gz" &&
   "$URL" == "https://mirrors.kodi.tv/build-deps/sources/$ARCHIVE" &&
   "$SHA512" =~ ^[[:xdigit:]]{128}$ &&
   "$KODI_COMMIT" == "$EXPECTED_KODI_COMMIT" &&
   "$PATCHSET_SHA256" =~ ^[[:xdigit:]]{64}$ ]] || {
  printf 'Version, source, commit Kodi ou empreinte SQLite3 incohérents.\n' >&2
  exit 1
}

for patch_file in "$PATCH_DISABLE_CLI" "$PATCH_ORBIS_MMAP"; do
  [[ -s "$patch_file" ]] || { printf 'Patch SQLite3 absent : %s\n' "$patch_file" >&2; exit 1; }
done
ACTUAL_PATCHSET_SHA256="$(cat "$PATCH_DISABLE_CLI" "$PATCH_ORBIS_MMAP" | sha256sum | awk '{print $1}')"
[[ "$ACTUAL_PATCHSET_SHA256" == "$PATCHSET_SHA256" ]] || {
  printf 'Empreinte du jeu de patches SQLite3 incorrecte.\n' >&2
  exit 1
}

SDK_ROOT="${ORBIS_SDK_BUNDLE:-}"
DEPS_PREFIX="${ORBIS_DEPS_PREFIX:-$PROJECT_ROOT/build/deps-orbis}"
[[ -n "$SDK_ROOT" ]] || { printf 'Définissez ORBIS_SDK_BUNDLE vers le bundle OrbisSDK.\n' >&2; exit 2; }
SDK_ROOT="$(realpath -e -- "$SDK_ROOT")"
[[ -s "$SDK_ROOT/BUNDLE.txt" && -s "$SDK_ROOT/SHA256SUMS" ]] || { printf 'Manifest OrbisSDK absent ou incomplet.\n' >&2; exit 1; }
grep -Fxq 'bundle=orbis-sdk-v1' "$SDK_ROOT/BUNDLE.txt" || { printf 'Bundle OrbisSDK inattendu.\n' >&2; exit 1; }
# Le verify.sh rejette aussi toolchain/orbis.ini, généré par env.sh ; vérifier directement chaque entrée du manifeste verrouillé.
( cd "$SDK_ROOT" && sha256sum --quiet -c SHA256SUMS )
grep -Fxq 'gate=pass' "$SDK_ROOT/BUNDLE.txt" || { printf 'OrbisSDK manifest gate is not passing.\n' >&2; exit 1; }
SDK_BUNDLE_SHA256="$(sha256sum "$SDK_ROOT/BUNDLE.txt" "$SDK_ROOT/SHA256SUMS" | cut -d " " -f1 | sha256sum | cut -d " " -f1)"
for required in "$SDK_ROOT/toolchain/orbis-sdk.cmake" "$SDK_ROOT/sdk/lib/crt1.o" \
                "$SDK_ROOT/orbis-compat/include" "$SDK_ROOT/orbis-compat/build/liborbis-compat.a" \
                "$SDK_ROOT/orbis-compat/cmake/orbis-tls.ld"; do
  [[ -e "$required" ]] || { printf 'Composant OrbisSDK absent : %s\n' "$required" >&2; exit 1; }
done

for tool in curl sha512sum sha256sum tar patch autoreconf autoconf autoheader automake \
            libtoolize libtool make clang llvm-ar llvm-ranlib llvm-nm readelf cmake ninja; do
  command -v "$tool" >/dev/null 2>&1 || { printf 'Outil requis introuvable : %s\n' "$tool" >&2; exit 2; }
done

CC="$(command -v clang)"
AR="$(command -v llvm-ar)"
RANLIB="$(command -v llvm-ranlib)"
NM="$(command -v llvm-nm)"
CLANG_VERSION="$("$CC" --version | awk 'NR == 1 { print; exit }')"
TARGET_TRIPLE=x86_64-pc-freebsd12-elf
HOST_TRIPLE=x86_64-pc-freebsd12
DEPS_PREFIX="$(mkdir -p "$DEPS_PREFIX" && realpath -e -- "$DEPS_PREFIX")"
[[ "$DEPS_PREFIX" != "$SDK_ROOT" && "$DEPS_PREFIX" != "$SDK_ROOT/"* ]] || {
  printf 'Le préfixe de dépendances ne doit pas être situé dans le SDK.\n' >&2
  exit 1
}
export ORBIS_DEPS_PREFIX="$DEPS_PREFIX"
bash "$PROJECT_ROOT/toolchain/scripts/prepare-orbis-deps.sh"

PKG_CONFIG_WRAPPER="$DEPS_PREFIX/bin/orbis-pkg-config"
[[ -x "$PKG_CONFIG_WRAPPER" ]] || { printf 'Wrapper pkg-config Orbis absent.\n' >&2; exit 1; }
unset PKG_CONFIG_PATH PKG_CONFIG_SYSROOT_DIR
export PKG_CONFIG="$PKG_CONFIG_WRAPPER"
export PKG_CONFIG_LIBDIR="$DEPS_PREFIX/lib/pkgconfig"

SOURCE_CACHE="$PROJECT_ROOT/build/sources"
SOURCE_ARCHIVE="$SOURCE_CACHE/$ARCHIVE"
WORK_ROOT="$DEPS_PREFIX/work/sqlite3-orbis-$HOST_TOOLCHAIN_ID-${SDK_BUNDLE_SHA256:0:12}-${PATCHSET_SHA256:0:12}"
SOURCE_DIR="$WORK_ROOT/source"
SMOKE_DIR="$WORK_ROOT/smoke"
BUILD_INPUTS="$WORK_ROOT/build-inputs.txt"
LOG_DIR="$DEPS_PREFIX/logs"
mkdir -p "$SOURCE_CACHE" "$WORK_ROOT" "$LOG_DIR"

verify_archive() {
  local actual
  actual="$(sha512sum "$1" | awk '{print $1}')"
  [[ "$actual" == "$SHA512" ]] || {
    printf 'SHA-512 SQLite3 incorrect : attendu %s, obtenu %s\n' "$SHA512" "$actual" >&2
    return 1
  }
}

if [[ -f "$SOURCE_ARCHIVE" ]]; then
  verify_archive "$SOURCE_ARCHIVE"
else
  TEMP_ARCHIVE="$SOURCE_ARCHIVE.part"
  curl --fail --location --retry 2 --connect-timeout 15 --max-time 180 "$URL" --output "$TEMP_ARCHIVE"
  verify_archive "$TEMP_ARCHIVE"
  mv -- "$TEMP_ARCHIVE" "$SOURCE_ARCHIVE"
fi

TARGET_FLAGS="--target=$TARGET_TRIPLE -fPIC -funwind-tables -D__PS4__ -DPS4 -D__ORBIS__ -D_BSD_SOURCE=1 -isysroot $SDK_ROOT/sdk -isystem $SDK_ROOT/orbis-compat/include -isystem $SDK_ROOT/sdk/include -D_FILE_OFFSET_BITS=64 -DSQLITE_ENABLE_COLUMN_METADATA=1 -DSQLITE_TEMP_STORE=3 -DSQLITE_DEFAULT_MMAP_SIZE=0x10000000 -O2"
CONFIGURE_LDFLAGS="-L$DEPS_PREFIX/lib -fuse-ld=lld -nostdlib -pie -Wl,-m,elf_x86_64 -Wl,--script=$SDK_ROOT/orbis-compat/cmake/orbis-tls.ld -Wl,--eh-frame-hdr -Wl,--no-rosegment -L$SDK_ROOT/sdk/lib -Wl,--whole-archive $SDK_ROOT/orbis-compat/build/liborbis-compat.a -Wl,--no-whole-archive -lc -lkernel -lc++ $SDK_ROOT/sdk/lib/crt1.o"
EXPECTED_INPUTS="version=$VERSION
source_version=$SOURCE_VERSION
source_sha512=$SHA512
patchset_sha256=$PATCHSET_SHA256
kodi_commit=$KODI_COMMIT
sdk=$SDK_ROOT
sdk_bundle_sha256=$SDK_BUNDLE_SHA256
prefix=$DEPS_PREFIX
target=$TARGET_TRIPLE
host=$HOST_TRIPLE
compiler=$CC
compiler_version=$CLANG_VERSION
ar=$AR
ranlib=$RANLIB
cflags=$TARGET_FLAGS
configure_ldflags=$CONFIGURE_LDFLAGS"

if [[ -d "$SOURCE_DIR" ]]; then
  [[ -f "$SOURCE_DIR/.source-sha512" && "$(cat "$SOURCE_DIR/.source-sha512")" == "$SHA512" &&
     -f "$SOURCE_DIR/.patchset-sha256" && "$(cat "$SOURCE_DIR/.patchset-sha256")" == "$PATCHSET_SHA256" &&
     -f "$BUILD_INPUTS" && "$(cat "$BUILD_INPUTS")" == "$EXPECTED_INPUTS" ]] || {
    printf 'Source/cache SQLite3 incompatible ; aucune suppression automatique : %s\n' "$WORK_ROOT" >&2
    exit 1
  }
else
  TEMP_SOURCE="$SOURCE_DIR.part.$$"
  mkdir -p "$TEMP_SOURCE"
  tar -xzf "$SOURCE_ARCHIVE" --strip-components=1 -C "$TEMP_SOURCE"
  for required in configure.ac Makefile.am sqlite3.c sqlite3.h sqlite3ext.h; do
    [[ -s "$TEMP_SOURCE/$required" ]] || { printf 'Source SQLite3 absente : %s\n' "$required" >&2; exit 1; }
  done
  patch --directory="$TEMP_SOURCE" -p1 --dry-run < "$PATCH_DISABLE_CLI"
  patch --directory="$TEMP_SOURCE" -p1 < "$PATCH_DISABLE_CLI"
  patch --directory="$TEMP_SOURCE" -p1 --dry-run < "$PATCH_ORBIS_MMAP"
  patch --directory="$TEMP_SOURCE" -p1 < "$PATCH_ORBIS_MMAP"
  printf '%s\n' "$SHA512" > "$TEMP_SOURCE/.source-sha512"
  printf '%s\n' "$PATCHSET_SHA256" > "$TEMP_SOURCE/.patchset-sha256"
  mv -- "$TEMP_SOURCE" "$SOURCE_DIR"
  printf '%s' "$EXPECTED_INPUTS" > "$BUILD_INPUTS"
fi

JOBS="${JOBS:-$(nproc)}"
[[ "$JOBS" =~ ^[1-9][0-9]*$ ]] || { printf 'JOBS doit être un entier positif.\n' >&2; exit 2; }

(
  cd "$SOURCE_DIR"
  autoreconf -vif 2>&1 | tee "$LOG_DIR/sqlite3-autoreconf.log"
)
(
  cd "$SOURCE_DIR"
  env CC="$CC" AR="$AR" RANLIB="$RANLIB" CFLAGS="$TARGET_FLAGS" CXXFLAGS="$TARGET_FLAGS" LDFLAGS="$CONFIGURE_LDFLAGS" \
    ./configure --build=x86_64-pc-linux-gnu --host="$HOST_TRIPLE" \
      --prefix="$DEPS_PREFIX" --libdir="$DEPS_PREFIX/lib" --includedir="$DEPS_PREFIX/include" \
      --disable-shared --enable-threadsafe --disable-readline \
      2>&1 | tee "$LOG_DIR/sqlite3-configure.log"
)
make -C "$SOURCE_DIR" --jobs="$JOBS" V=1 libsqlite3.la LDFLAGS=-static \
  2>&1 | tee "$LOG_DIR/sqlite3-build.log"

BUILT_LIBRARY="$SOURCE_DIR/.libs/libsqlite3.a"
[[ -s "$BUILT_LIBRARY" ]] || { printf 'libsqlite3.a non construite.\n' >&2; exit 1; }
"$AR" t "$BUILT_LIBRARY" | grep -Fxq sqlite3.o || { printf 'Objet sqlite3.o absent.\n' >&2; exit 1; }
for symbol in sqlite3_open sqlite3_prepare_v2 sqlite3_column_database_name; do
  "$NM" -g --defined-only "$BUILT_LIBRARY" | grep -E "[[:space:]]$symbol$" >/dev/null || {
    printf 'Symbole SQLite3 absent : %s\n' "$symbol" >&2
    exit 1
  }
done
"$AR" p "$BUILT_LIBRARY" sqlite3.o > "$WORK_ROOT/sqlite3-target-object.o"
readelf -h "$WORK_ROOT/sqlite3-target-object.o" | grep -F 'Advanced Micro Devices X86-64' >/dev/null

make -C "$SOURCE_DIR" install LDFLAGS=-static 2>&1 | tee "$LOG_DIR/sqlite3-install.log"
LIBRARY="$DEPS_PREFIX/lib/libsqlite3.a"
HEADER="$DEPS_PREFIX/include/sqlite3.h"
EXT_HEADER="$DEPS_PREFIX/include/sqlite3ext.h"
PC_FILE="$DEPS_PREFIX/lib/pkgconfig/sqlite3.pc"
for artifact in "$LIBRARY" "$HEADER" "$EXT_HEADER" "$PC_FILE"; do
  [[ -s "$artifact" ]] || { printf 'Artefact SQLite3 absent : %s\n' "$artifact" >&2; exit 1; }
done
if compgen -G "$DEPS_PREFIX/lib/libsqlite3.so*" >/dev/null; then
  printf 'Bibliothèque partagée SQLite3 inattendue.\n' >&2
  exit 1
fi
[[ ! -e "$DEPS_PREFIX/bin/sqlite3" ]] || { printf 'Exécutable hôte sqlite3 inattendu dans le préfixe Orbis.\n' >&2; exit 1; }
[[ "$("$PKG_CONFIG_WRAPPER" --modversion sqlite3)" == "$VERSION" ]] || { printf 'Version pkg-config SQLite3 incorrecte.\n' >&2; exit 1; }
[[ "$(realpath -e -- "$("$PKG_CONFIG_WRAPPER" --variable=prefix sqlite3)")" == "$DEPS_PREFIX" ]] || {
  printf 'Préfixe pkg-config SQLite3 incorrect.\n' >&2
  exit 1
}
PKG_FLAGS="$("$PKG_CONFIG_WRAPPER" --cflags --libs sqlite3)"
[[ "$PKG_FLAGS" == *"-I$DEPS_PREFIX/include"* && "$PKG_FLAGS" == *"-L$DEPS_PREFIX/lib"* && "$PKG_FLAGS" == *"-lsqlite3"* ]] || {
  printf 'Flags pkg-config SQLite3 hors préfixe : %s\n' "$PKG_FLAGS" >&2
  exit 1
}
if "$AR" t "$LIBRARY" | grep -E 'liborbis-compat|crt1'; then
  printf 'Objets SDK présents dans libsqlite3.a.\n' >&2
  exit 1
fi

if [[ -f "$SMOKE_DIR/CMakeCache.txt" ]]; then
  grep -Fxq "CMAKE_HOME_DIRECTORY:INTERNAL=$PROJECT_ROOT/toolchain/tests/sqlite3-orbis-smoke" "$SMOKE_DIR/CMakeCache.txt" &&
    grep -Eq "^CMAKE_TOOLCHAIN_FILE:[^=]+=$PROJECT_ROOT/toolchain/cmake/orbis-sdk-base.cmake$" "$SMOKE_DIR/CMakeCache.txt" &&
    grep -Eq "^ORBIS_DEPS_PREFIX:[^=]+=$DEPS_PREFIX$" "$SMOKE_DIR/CMakeCache.txt" || {
      printf 'Cache smoke SQLite3 incompatible.\n' >&2
      exit 1
    }
elif [[ -d "$SMOKE_DIR" && -n "$(find "$SMOKE_DIR" -mindepth 1 -maxdepth 1 -print -quit)" ]]; then
  printf 'Répertoire smoke SQLite3 non vide sans cache CMake.\n' >&2
  exit 1
fi

cmake -S "$PROJECT_ROOT/toolchain/tests/sqlite3-orbis-smoke" -B "$SMOKE_DIR" -G Ninja \
  -DCMAKE_TOOLCHAIN_FILE="$PROJECT_ROOT/toolchain/cmake/orbis-sdk-base.cmake" \
  -DORBIS_SDK_BUNDLE_ROOT="$SDK_ROOT" -DORBIS_DEPS_PREFIX="$DEPS_PREFIX" \
  2>&1 | tee "$LOG_DIR/sqlite3-smoke-configure.log"

SQLITE_INCLUDE_PATH="$(sed -n 's/^PC_SQLITE3_INCLUDEDIR:INTERNAL=//p' "$SMOKE_DIR/CMakeCache.txt")"
SQLITE_LIBRARY_PATH="$(sed -n 's/^PC_SQLITE3_LIBDIR:INTERNAL=//p' "$SMOKE_DIR/CMakeCache.txt")"
SQLITE_VERSION_FOUND="$(sed -n 's/^PC_SQLITE3_VERSION:INTERNAL=//p' "$SMOKE_DIR/CMakeCache.txt")"
[[ "$SQLITE_VERSION_FOUND" == "$VERSION" && "$SQLITE_INCLUDE_PATH" == "$DEPS_PREFIX/include" &&
   "$SQLITE_LIBRARY_PATH" == "$DEPS_PREFIX/lib" ]] || {
  printf 'CMake a résolu SQLite3 hors du préfixe Orbis : version=%s include=%s lib=%s\n' \
    "$SQLITE_VERSION_FOUND" "$SQLITE_INCLUDE_PATH" "$SQLITE_LIBRARY_PATH" >&2
  exit 1
}

cmake --build "$SMOKE_DIR" --parallel "$JOBS" --verbose 2>&1 | tee "$LOG_DIR/sqlite3-smoke-build.log"
SMOKE_BINARY="$SMOKE_DIR/sqlite3-orbis-smoke"
[[ -s "$SMOKE_BINARY" ]] || { printf 'ELF smoke SQLite3 absent.\n' >&2; exit 1; }
readelf -h "$SMOKE_BINARY" | grep -E 'Type:.*DYN.*Position-Independent Executable file' >/dev/null
readelf -d "$SMOKE_BINARY" | grep -F '[libkernel.so]' >/dev/null
for symbol in sqlite3_open sqlite3_prepare_v2 sqlite3_column_database_name; do
  "$NM" "$SMOKE_BINARY" | grep -E "[[:space:]][tT] $symbol$" >/dev/null || {
    printf "Symbole SQLite3 absent de l'ELF smoke : %s\n" "$symbol" >&2
    exit 1
  }
done

{
  printf 'version=%s\nsource_version=%s\narchive_sha512=%s\npatchset_sha256=%s\n' "$VERSION" "$SOURCE_VERSION" "$SHA512" "$PATCHSET_SHA256"
  printf 'library=%s\nlibrary_size=%s\nlibrary_sha256=%s\n' "$LIBRARY" "$(stat -c '%s' "$LIBRARY")" "$(sha256sum "$LIBRARY" | awk '{print $1}')"
  printf 'target=%s\ncompiler=%s\nsmoke=%s\nsmoke_sha256=%s\n' "$TARGET_TRIPLE" "$CLANG_VERSION" "$SMOKE_BINARY" "$(sha256sum "$SMOKE_BINARY" | awk '{print $1}')"
  printf 'build=SUCCESS\nps4_test=NOT_RUN\n'
} | tee "$LOG_DIR/sqlite3-summary.txt"

printf 'Succès : SQLite3 %s est compilé et lié dans un ELF Orbis.\n' "$VERSION"
