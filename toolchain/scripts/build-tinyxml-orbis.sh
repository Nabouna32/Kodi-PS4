#!/usr/bin/env bash
set -Eeuo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
PROJECT_ROOT="$(cd -- "$SCRIPT_DIR/../.." && pwd -P)"
source "$SCRIPT_DIR/host-tools-env.sh"
LOCK_FILE="$PROJECT_ROOT/toolchain/tinyxml-2.6.2_2.lock"
KODI_LOCK="$PROJECT_ROOT/toolchain/kodi-omega-21.3.lock"

lock_value() {
  awk -F= -v key="$2" '$1 == key { n++; v=substr($0,index($0,"=")+1) } END { if(n!=1 || v=="") exit 1; print v }' "$1"
}
for key in version pkg_config_version archive url sha512 kodi_commit; do
  lock_value "$LOCK_FILE" "$key" >/dev/null || { printf 'Verrou TinyXML invalide : %s\n' "$key" >&2; exit 1; }
done
VERSION="$(lock_value "$LOCK_FILE" version)"
PC_VERSION="$(lock_value "$LOCK_FILE" pkg_config_version)"
ARCHIVE="$(lock_value "$LOCK_FILE" archive)"
URL="$(lock_value "$LOCK_FILE" url)"
SHA512="$(lock_value "$LOCK_FILE" sha512)"
KODI_COMMIT="$(lock_value "$LOCK_FILE" kodi_commit)"
[[ "$VERSION" == 2.6.2_2 && "$PC_VERSION" == 2.6.2 &&
   "$ARCHIVE" == "tinyxml-$VERSION.tar.gz" &&
   "$URL" == "https://mirrors.kodi.tv/build-deps/sources/$ARCHIVE" &&
   "$SHA512" =~ ^[[:xdigit:]]{128}$ &&
   "$KODI_COMMIT" == "$(lock_value "$KODI_LOCK" commit)" ]] || {
  printf 'Verrou TinyXML incohérent.\n' >&2; exit 1;
}

SDK="${ORBIS_SDK_BUNDLE:-}"
PREFIX="${ORBIS_DEPS_PREFIX:-$PROJECT_ROOT/build/deps-orbis}"
[[ -n "$SDK" ]] || { printf 'ORBIS_SDK_BUNDLE est obligatoire.\n' >&2; exit 2; }
SDK="$(realpath -e "$SDK")"
[[ -s "$SDK/BUNDLE.txt" && -s "$SDK/SHA256SUMS" ]] || { printf 'Manifest SDK absent.\n' >&2; exit 1; }
grep -Fxq 'bundle=orbis-sdk-v1' "$SDK/BUNDLE.txt"
( cd "$SDK" && sha256sum --quiet -c SHA256SUMS )
grep -Fxq 'gate=pass' "$SDK/BUNDLE.txt" || { printf 'SDK gate ne passe pas.\n' >&2; exit 1; }
for f in toolchain/orbis-sdk.cmake sdk/lib/crt1.o orbis-compat/include/orbis_prefix.h orbis-compat/build/liborbis-compat.a orbis-compat/cmake/orbis-tls.ld sdk/include/c++/v1/string; do
  [[ -e "$SDK/$f" ]] || { printf 'Composant SDK absent : %s\n' "$SDK/$f" >&2; exit 1; }
done
SDK_HASH="$(sha256sum "$SDK/BUNDLE.txt" "$SDK/SHA256SUMS" | cut -d ' ' -f1 | sha256sum | cut -d ' ' -f1)"

for tool in curl sha512sum sha256sum tar autoreconf autoconf autoheader automake libtoolize libtool make clang clang++ llvm-ar llvm-ranlib llvm-nm readelf cmake ninja; do
  command -v "$tool" >/dev/null 2>&1 || { printf 'Outil requis absent : %s\n' "$tool" >&2; exit 2; }
done
CC="$(command -v clang)"
CXX="$(command -v clang++)"
AR="$(command -v llvm-ar)"
RANLIB="$(command -v llvm-ranlib)"
NM="$(command -v llvm-nm)"
CLANG_VERSION="$("$CXX" --version | awk 'NR==1 {print; exit}')"
TARGET=x86_64-pc-freebsd12-elf
HOST=x86_64-pc-freebsd12
PREFIX="$(mkdir -p "$PREFIX" && realpath -e "$PREFIX")"
[[ "$PREFIX" != "$SDK" && "$PREFIX" != "$SDK/"* ]] || { printf 'Préfixe dans le SDK interdit.\n' >&2; exit 1; }
export ORBIS_DEPS_PREFIX="$PREFIX"
bash "$PROJECT_ROOT/toolchain/scripts/prepare-orbis-deps.sh"
PKG_CONFIG="$PREFIX/bin/orbis-pkg-config"
[[ -x "$PKG_CONFIG" ]] || { printf 'Wrapper pkg-config Orbis absent.\n' >&2; exit 1; }
unset PKG_CONFIG_PATH PKG_CONFIG_SYSROOT_DIR
export PKG_CONFIG PKG_CONFIG_LIBDIR="$PREFIX/lib/pkgconfig"

SOURCE_CACHE="$PROJECT_ROOT/build/sources"
SOURCE_ARCHIVE="$SOURCE_CACHE/$ARCHIVE"
LOGS="$PREFIX/logs"
mkdir -p "$SOURCE_CACHE" "$LOGS"
verify_archive() {
  local got
  got="$(sha512sum "$1" | awk '{print $1}')"
  [[ "$got" == "$SHA512" ]] || { printf 'SHA-512 TinyXML invalide : %s\n' "$got" >&2; return 1; }
}
if [[ -f "$SOURCE_ARCHIVE" ]]; then
  verify_archive "$SOURCE_ARCHIVE"
else
  curl --fail --location --retry 2 --connect-timeout 15 --max-time 180 "$URL" --output "$SOURCE_ARCHIVE.part"
  verify_archive "$SOURCE_ARCHIVE.part"
  mv "$SOURCE_ARCHIVE.part" "$SOURCE_ARCHIVE"
fi

COMMON="--target=$TARGET --sysroot=$SDK/sdk -fPIC -funwind-tables -D__PS4__ -DPS4 -D__ORBIS__ -D_BSD_SOURCE=1 -isysroot $SDK/sdk"
CFLAGS="$COMMON -isystem $SDK/orbis-compat/include -isystem $SDK/sdk/include"
# Keep libc++ before orbis-compat and the SDK headers, exactly like the SDK CMake toolchain.
CXXFLAGS="$COMMON -isystem $SDK/sdk/include/c++/v1 -isystem $SDK/orbis-compat/include -isystem $SDK/sdk/include -include orbis_prefix.h -fshort-wchar"
LDFLAGS="--target=$TARGET --sysroot=$SDK/sdk -L$PREFIX/lib -nostdlib -fuse-ld=lld -pie -Wl,-m,elf_x86_64 -Wl,--script=$SDK/orbis-compat/cmake/orbis-tls.ld -Wl,--eh-frame-hdr -Wl,--no-rosegment -L$SDK/sdk/lib -L$SDK/orbis-compat/build -lorbis-compat -lc -lkernel -lc++ $SDK/sdk/lib/crt1.o"
RECIPE_HASH="$(cat "$SCRIPT_DIR/build-tinyxml-orbis.sh" "$LOCK_FILE" "$PROJECT_ROOT/toolchain/tests/tinyxml-orbis-smoke/CMakeLists.txt" "$PROJECT_ROOT/toolchain/tests/tinyxml-orbis-smoke/main.cpp" | sha256sum | awk '{print $1}')"
WORK="$PREFIX/work/tinyxml-orbis-$HOST_TOOLCHAIN_ID-${SDK_HASH:0:12}-${RECIPE_HASH:0:12}"
SRC="$WORK/source"
SMOKE="$WORK/smoke"
INPUTS="$WORK/build-inputs.txt"
mkdir -p "$WORK"
EXPECTED="version=$VERSION
pkg_config_version=$PC_VERSION
sha512=$SHA512
kodi_commit=$KODI_COMMIT
sdk=$SDK
sdk_hash=$SDK_HASH
prefix=$PREFIX
target=$TARGET
host=$HOST
cc=$CC
cxx=$CXX
compiler=$CLANG_VERSION
ar=$AR
ranlib=$RANLIB
cflags=$CFLAGS
cxxflags=$CXXFLAGS
ldflags=$LDFLAGS
host_toolchain_id=$HOST_TOOLCHAIN_ID
recipe_hash=$RECIPE_HASH"
if [[ -d "$SRC" ]]; then
  [[ -f "$SRC/.source-sha512" && "$(cat "$SRC/.source-sha512")" == "$SHA512" && -f "$INPUTS" && "$(cat "$INPUTS")" == "$EXPECTED" ]] || {
    printf 'Cache TinyXML incompatible ; aucun nettoyage automatique : %s\n' "$WORK" >&2; exit 1;
  }
else
  TMP="$SRC.part.$$"
  mkdir -p "$TMP"
  tar -xzf "$SOURCE_ARCHIVE" --strip-components=1 -C "$TMP"
  for f in configure.ac Makefile.am src/Makefile.am src/tinyxml.pc.in include/tinyxml.h include/tinystr.h; do
    [[ -s "$TMP/$f" ]] || { printf 'Source TinyXML incomplète : %s\n' "$f" >&2; exit 1; }
  done
  printf '%s\n' "$SHA512" > "$TMP/.source-sha512"
  mv "$TMP" "$SRC"
  printf '%s' "$EXPECTED" > "$INPUTS"
fi
JOBS="${JOBS:-$(nproc)}"
[[ "$JOBS" =~ ^[1-9][0-9]*$ ]] || { printf 'JOBS invalide.\n' >&2; exit 2; }

(cd "$SRC" && autoreconf -vif) 2>&1 | tee "$LOGS/tinyxml-autoreconf.log"
(
  cd "$SRC"
  env CC="$CC" CXX="$CXX" AR="$AR" RANLIB="$RANLIB" CFLAGS="$CFLAGS" CXXFLAGS="$CXXFLAGS" LDFLAGS="$LDFLAGS" \
    ./configure --build=x86_64-pc-linux-gnu --host="$HOST" --prefix="$PREFIX" --libdir="$PREFIX/lib" --includedir="$PREFIX/include" --disable-shared
) 2>&1 | tee "$LOGS/tinyxml-configure.log"
# Match Kodi's recipe: build/install src only; do not build the host-side xmltest executable.
make -C "$SRC/src" --jobs="$JOBS" V=1 LDFLAGS= 2>&1 | tee "$LOGS/tinyxml-build.log"

LIB_BUILT="$SRC/src/.libs/libtinyxml.a"
[[ -s "$LIB_BUILT" ]] || { printf 'libtinyxml.a absente après build.\n' >&2; exit 1; }
EXPECTED_MEMBERS=$'tinystr.o\ntinyxml.o\ntinyxmlerror.o\ntinyxmlparser.o'
ACTUAL_MEMBERS="$("$AR" t "$LIB_BUILT" | sort)"
[[ "$ACTUAL_MEMBERS" == "$(printf '%s\n' "$EXPECTED_MEMBERS" | sort)" ]] || {
  printf 'Contenu inattendu de libtinyxml.a :\n%s\n' "$ACTUAL_MEMBERS" >&2; exit 1;
}
"$NM" -C -g --defined-only "$LIB_BUILT" | grep -F 'TiXmlDocument::Parse' >/dev/null
"$AR" p "$LIB_BUILT" tinyxml.o > "$WORK/tinyxml-target-object.o"
readelf -h "$WORK/tinyxml-target-object.o" | grep -F 'Advanced Micro Devices X86-64' >/dev/null
readelf -h "$WORK/tinyxml-target-object.o" | grep -F 'UNIX - FreeBSD' >/dev/null
if "$AR" t "$LIB_BUILT" | grep -E 'liborbis-compat|crt1'; then
  printf 'Objets SDK présents dans libtinyxml.a.\n' >&2; exit 1;
fi

make -C "$SRC/src" install LDFLAGS= 2>&1 | tee "$LOGS/tinyxml-install.log"
LIB="$PREFIX/lib/libtinyxml.a"
HEADER="$PREFIX/include/tinyxml.h"
STRING_HEADER="$PREFIX/include/tinystr.h"
PC_FILE="$PREFIX/lib/pkgconfig/tinyxml.pc"
for f in "$LIB" "$HEADER" "$STRING_HEADER" "$PC_FILE"; do
  [[ -s "$f" ]] || { printf 'Artefact TinyXML absent : %s\n' "$f" >&2; exit 1; }
done
if compgen -G "$PREFIX/lib/libtinyxml.so*" >/dev/null; then
  printf 'Bibliothèque partagée TinyXML inattendue.\n' >&2; exit 1;
fi
[[ "$("$PKG_CONFIG" --modversion tinyxml)" == "$PC_VERSION" ]]
[[ "$(realpath -e "$("$PKG_CONFIG" --variable=prefix tinyxml)")" == "$PREFIX" ]]
FLAGS="$("$PKG_CONFIG" --cflags --libs tinyxml)"
[[ "$FLAGS" == *"-I$PREFIX/include"* && "$FLAGS" == *"-L$PREFIX/lib"* && "$FLAGS" == *"-ltinyxml"* ]]

if [[ -f "$SMOKE/CMakeCache.txt" ]]; then
  grep -Fxq "CMAKE_HOME_DIRECTORY:INTERNAL=$PROJECT_ROOT/toolchain/tests/tinyxml-orbis-smoke" "$SMOKE/CMakeCache.txt" &&
    grep -Eq "^CMAKE_TOOLCHAIN_FILE:[^=]+=$PROJECT_ROOT/toolchain/cmake/orbis-sdk-base.cmake$" "$SMOKE/CMakeCache.txt" &&
    grep -Eq "^ORBIS_DEPS_PREFIX:[^=]+=$PREFIX$" "$SMOKE/CMakeCache.txt" || {
      printf 'Cache smoke TinyXML incompatible.\n' >&2; exit 1;
    }
elif [[ -d "$SMOKE" && -n "$(find "$SMOKE" -mindepth 1 -maxdepth 1 -print -quit)" ]]; then
  printf 'Répertoire smoke non vide sans cache CMake.\n' >&2; exit 1
fi
cmake -S "$PROJECT_ROOT/toolchain/tests/tinyxml-orbis-smoke" -B "$SMOKE" -G Ninja \
  -DCMAKE_TOOLCHAIN_FILE="$PROJECT_ROOT/toolchain/cmake/orbis-sdk-base.cmake" \
  -DORBIS_SDK_BUNDLE_ROOT="$SDK" -DORBIS_DEPS_PREFIX="$PREFIX" 2>&1 | tee "$LOGS/tinyxml-smoke-configure.log"
FOUND_VERSION="$(sed -n 's/^PC_TINYXML_VERSION:INTERNAL=//p' "$SMOKE/CMakeCache.txt")"
FOUND_INCLUDE="$(sed -n 's/^PC_TINYXML_INCLUDEDIR:INTERNAL=//p' "$SMOKE/CMakeCache.txt")"
FOUND_LIB="$(sed -n 's/^PC_TINYXML_LIBDIR:INTERNAL=//p' "$SMOKE/CMakeCache.txt")"
[[ "$FOUND_VERSION" == "$PC_VERSION" && "$FOUND_INCLUDE" == "$PREFIX/include" && "$FOUND_LIB" == "$PREFIX/lib" ]] || {
  printf 'CMake a résolu TinyXML hors préfixe : version=%s include=%s lib=%s\n' "$FOUND_VERSION" "$FOUND_INCLUDE" "$FOUND_LIB" >&2; exit 1;
}
cmake --build "$SMOKE" --parallel "$JOBS" --verbose 2>&1 | tee "$LOGS/tinyxml-smoke-build.log"
BIN="$SMOKE/tinyxml-orbis-smoke"
[[ -s "$BIN" ]]
readelf -h "$BIN" | grep -E 'Type:.*DYN.*Position-Independent Executable file' >/dev/null
readelf -h "$BIN" | grep -F 'Advanced Micro Devices X86-64' >/dev/null
readelf -d "$BIN" | grep -F '[libkernel.so]' >/dev/null
"$NM" -C "$BIN" | grep -F 'TiXmlDocument::Parse' >/dev/null
{
  printf 'version=%s\npkg_config_version=%s\narchive_sha512=%s\n' "$VERSION" "$PC_VERSION" "$SHA512"
  printf 'library=%s\nlibrary_size=%s\nlibrary_sha256=%s\n' "$LIB" "$(stat -c '%s' "$LIB")" "$(sha256sum "$LIB" | awk '{print $1}')"
  printf 'target=%s\ncompiler=%s\nsmoke=%s\nsmoke_sha256=%s\n' "$TARGET" "$CLANG_VERSION" "$BIN" "$(sha256sum "$BIN" | awk '{print $1}')"
  printf 'build=SUCCESS\nps4_test=NOT_RUN\n'
} | tee "$LOGS/tinyxml-summary.txt"
printf 'TinyXML %s compilé et lié dans un ELF Orbis.\n' "$VERSION"
