#!/usr/bin/env bash
set -Eeuo pipefail
SCRIPT_DIR="$(cd -- "$(dirname -- "$0")" && pwd -P)"
PROJECT_ROOT="$(cd -- "$SCRIPT_DIR/../.." && pwd -P)"
source "$SCRIPT_DIR/host-tools-env.sh"
LOCK_FILE="$PROJECT_ROOT/toolchain/fstrcmp-0.7.D001.lock"
SDK_ROOT="$(printenv ORBIS_SDK_BUNDLE || true)"
DEPS_PREFIX="$(printenv ORBIS_DEPS_PREFIX || true)"
[[ -n "$DEPS_PREFIX" ]] || DEPS_PREFIX="$PROJECT_ROOT/build/deps-orbis"
lock_value() { awk -F= -v key="$1" '$1 == key {n++; v=substr($0,index($0,"=")+1)} END {if(n!=1 || v=="") exit 1; print v}' "$LOCK_FILE"; }
for key in version archive url sha512; do lock_value "$key" >/dev/null || { echo "Verrou Fstrcmp invalide : $key" >&2; exit 1; }; done
VERSION="$(lock_value version)"; ARCHIVE="$(lock_value archive)"; URL="$(lock_value url)"; SHA512="$(lock_value sha512)"
[[ "$VERSION" == 0.7.D001 && "$ARCHIVE" == "fstrcmp-$VERSION.tar.gz" ]] || { echo "Version/archive Fstrcmp inattendue." >&2; exit 1; }
[[ "$URL" == "https://mirrors.kodi.tv/build-deps/sources/$ARCHIVE" && "$SHA512" =~ ^[[:xdigit:]]{128}$ ]] || { echo "URL/SHA-512 Fstrcmp invalide." >&2; exit 1; }
[[ -n "$SDK_ROOT" ]] || { echo "ORBIS_SDK_BUNDLE est obligatoire." >&2; exit 2; }
SDK_ROOT="$(realpath -e -- "$SDK_ROOT")"
for path in "$SDK_ROOT/toolchain/orbis-sdk.cmake" "$SDK_ROOT/sdk/lib/crt1.o" "$SDK_ROOT/orbis-compat/include" "$SDK_ROOT/orbis-compat/build/liborbis-compat.a"; do
  [[ -e "$path" ]] || { echo "Composant SDK absent : $path" >&2; exit 1; }
done
for tool in curl sha512sum sha256sum tar autoreconf autoconf autoheader automake libtoolize libtool make clang ar ranlib llvm-ar llvm-nm readelf cmake ninja; do
  command -v "$tool" >/dev/null 2>&1 || { echo "Outil absent : $tool" >&2; exit 2; }
done
DEPS_PREFIX="$(mkdir -p "$DEPS_PREFIX" && realpath -e -- "$DEPS_PREFIX")"
[[ "$DEPS_PREFIX" != "$SDK_ROOT" && "$DEPS_PREFIX" != "$SDK_ROOT/"* ]] || { echo "Préfixe dépendances dans le SDK." >&2; exit 1; }
export ORBIS_DEPS_PREFIX="$DEPS_PREFIX"
bash "$PROJECT_ROOT/toolchain/scripts/prepare-orbis-deps.sh"
PKG_CONFIG_WRAPPER="$DEPS_PREFIX/bin/orbis-pkg-config"
[[ -x "$PKG_CONFIG_WRAPPER" ]] || { echo "pkg-config Orbis absent." >&2; exit 1; }
unset PKG_CONFIG_PATH PKG_CONFIG_SYSROOT_DIR
export PKG_CONFIG="$PKG_CONFIG_WRAPPER" PKG_CONFIG_LIBDIR="$DEPS_PREFIX/lib/pkgconfig"
SOURCE_CACHE="$PROJECT_ROOT/build/sources"; SOURCE_ARCHIVE="$SOURCE_CACHE/$ARCHIVE"
WORK_ROOT="$DEPS_PREFIX/work/fstrcmp-orbis-$HOST_TOOLCHAIN_ID-$(printf '%.12s' "$SHA512")"
SOURCE_DIR="$WORK_ROOT/source"; SMOKE_DIR="$WORK_ROOT/smoke"; LOG_DIR="$DEPS_PREFIX/logs"
mkdir -p "$SOURCE_CACHE" "$WORK_ROOT" "$LOG_DIR"
verify_archive() { local actual; actual="$(sha512sum "$1" | awk '{print $1}')"; [[ "$actual" == "$SHA512" ]] || { echo "SHA-512 Fstrcmp incorrect : $actual" >&2; return 1; }; }
if [[ -f "$SOURCE_ARCHIVE" ]]; then verify_archive "$SOURCE_ARCHIVE"; else
  curl --fail --location --retry 2 --connect-timeout 15 --max-time 180 "$URL" --output "$SOURCE_ARCHIVE.part"
  verify_archive "$SOURCE_ARCHIVE.part"; mv "$SOURCE_ARCHIVE.part" "$SOURCE_ARCHIVE"
fi
if [[ -d "$SOURCE_DIR" ]]; then
  [[ -f "$SOURCE_DIR/.source-sha512" && "$(cat "$SOURCE_DIR/.source-sha512")" == "$SHA512" ]] || { echo "Provenance source Fstrcmp invalide." >&2; exit 1; }
else
  TEMP_SOURCE="$SOURCE_DIR.part.$$"; mkdir -p "$TEMP_SOURCE"
  tar -xzf "$SOURCE_ARCHIVE" --strip-components=1 -C "$TEMP_SOURCE"
  for f in configure.ac Makefile.in lib/fstrcmp.h libdir/pkgconfig/fstrcmp.pc.in; do [[ -s "$TEMP_SOURCE/$f" ]] || { echo "Source Fstrcmp absente : $f" >&2; exit 1; }; done
  printf '%s\n' "$SHA512" > "$TEMP_SOURCE/.source-sha512"; mv "$TEMP_SOURCE" "$SOURCE_DIR"
fi
CC="$(command -v clang)"; AR="$(command -v ar)"; RANLIB="$(command -v ranlib)"
TRIPLE=x86_64-pc-freebsd12-elf; HOST=x86_64-pc-freebsd12
TARGET_FLAGS="--target=$TRIPLE -fPIC -funwind-tables -D__PS4__ -DPS4 -D__ORBIS__ -D_BSD_SOURCE=1 -isysroot $SDK_ROOT/sdk -isystem $SDK_ROOT/orbis-compat/include -isystem $SDK_ROOT/sdk/include -D_FILE_OFFSET_BITS=64 -O2"
CONFIGURE_LDFLAGS="-L$DEPS_PREFIX/lib -fuse-ld=lld -nostdlib -pie -Wl,-m,elf_x86_64 -Wl,--script=$SDK_ROOT/orbis-compat/cmake/orbis-tls.ld -Wl,--eh-frame-hdr -Wl,--no-rosegment -L$SDK_ROOT/sdk/lib -Wl,--whole-archive $SDK_ROOT/orbis-compat/build/liborbis-compat.a -Wl,--no-whole-archive -lc -lkernel -lc++ $SDK_ROOT/sdk/lib/crt1.o"
BUILD_INPUTS="sha512=$SHA512
sdk=$SDK_ROOT
prefix=$DEPS_PREFIX
target=$TRIPLE
cc=$CC
clang=$($CC --version | head -1)
ar=$($AR --version | head -1)
ranlib=$($RANLIB --version | head -1)
autoconf=$(autoconf --version | head -1)
automake=$(automake --version | head -1)
libtool=$(libtool --version | head -1)
cflags=$TARGET_FLAGS
configure_ldflags=$CONFIGURE_LDFLAGS
make_ldflags=-static"
if [[ -f "$WORK_ROOT/build-inputs.txt" ]]; then
  [[ "$(cat "$WORK_ROOT/build-inputs.txt")" == "$BUILD_INPUTS" ]] || { echo "Entrées du cache Fstrcmp modifiées." >&2; exit 1; }
else printf '%s' "$BUILD_INPUTS" > "$WORK_ROOT/build-inputs.txt"; fi
JOBS="$(printenv JOBS || nproc)"; [[ "$JOBS" =~ ^[1-9][0-9]*$ ]] || { echo "JOBS invalide." >&2; exit 2; }
(cd "$SOURCE_DIR" && autoreconf -vif 2>&1 | tee "$LOG_DIR/fstrcmp-autoreconf.log")
(
  cd "$SOURCE_DIR"
  env CC="$CC" AR="$AR" RANLIB="$RANLIB" CFLAGS="$TARGET_FLAGS" LDFLAGS="$CONFIGURE_LDFLAGS" \
    ./configure --build=x86_64-pc-linux-gnu --host="$HOST" --prefix="$DEPS_PREFIX" \
      --libdir="$DEPS_PREFIX/lib" --includedir="$DEPS_PREFIX/include" \
      2>&1 | tee "$LOG_DIR/fstrcmp-configure.log"
)
make -C "$SOURCE_DIR" --jobs="$JOBS" V=1 lib/libfstrcmp.la LDFLAGS=-static 2>&1 | tee "$LOG_DIR/fstrcmp-build.log"
BUILT_LIBRARY="$SOURCE_DIR/lib/.libs/libfstrcmp.a"
[[ -s "$BUILT_LIBRARY" ]] || { echo "libfstrcmp.a non construite." >&2; exit 1; }
llvm-ar t "$BUILT_LIBRARY" >/dev/null
for symbol in fstrcmp fstrcmpi; do llvm-nm -g --defined-only "$BUILT_LIBRARY" | grep -E "[[:space:]]$symbol$" >/dev/null || { echo "Symbole Fstrcmp absent : $symbol" >&2; exit 1; }; done
make -C "$SOURCE_DIR" install-include install-libdir LDFLAGS=-static 2>&1 | tee "$LOG_DIR/fstrcmp-install.log"
LIBRARY="$DEPS_PREFIX/lib/libfstrcmp.a"; HEADER="$DEPS_PREFIX/include/fstrcmp.h"; PC_FILE="$DEPS_PREFIX/lib/pkgconfig/fstrcmp.pc"
for f in "$LIBRARY" "$HEADER" "$PC_FILE"; do [[ -s "$f" ]] || { echo "Artefact Fstrcmp absent : $f" >&2; exit 1; }; done
if find "$DEPS_PREFIX/lib" -maxdepth 1 \( -name 'libfstrcmp.so*' -o -name 'libfstrcmp.dylib*' \) -print -quit | grep -q .; then echo "Bibliothèque partagée Fstrcmp inattendue." >&2; exit 1; fi
[[ "$("$PKG_CONFIG_WRAPPER" --modversion fstrcmp)" == "$VERSION" ]] || { echo "Version pkg-config Fstrcmp incorrecte." >&2; exit 1; }
[[ "$(realpath -e -- "$("$PKG_CONFIG_WRAPPER" --variable=prefix fstrcmp)")" == "$DEPS_PREFIX" ]] || { echo "Préfixe pkg-config Fstrcmp incorrect." >&2; exit 1; }
PKG_FLAGS="$("$PKG_CONFIG_WRAPPER" --cflags --libs fstrcmp)"
[[ "$PKG_FLAGS" == *"-I$DEPS_PREFIX/include"* && "$PKG_FLAGS" == *"-L$DEPS_PREFIX/lib"* ]] || { echo "Flags pkg-config hors préfixe : $PKG_FLAGS" >&2; exit 1; }
if llvm-ar t "$LIBRARY" | grep -E 'liborbis-compat|crt1'; then echo "Objets SDK présents dans libfstrcmp.a." >&2; exit 1; fi
if [[ -f "$SMOKE_DIR/CMakeCache.txt" ]]; then
  grep -Fxq "CMAKE_HOME_DIRECTORY:INTERNAL=$PROJECT_ROOT/toolchain/tests/fstrcmp-orbis-smoke" "$SMOKE_DIR/CMakeCache.txt" &&
    grep -Eq "^CMAKE_TOOLCHAIN_FILE:[^=]+=$PROJECT_ROOT/toolchain/cmake/orbis-sdk-base.cmake$" "$SMOKE_DIR/CMakeCache.txt" &&
    grep -Eq "^ORBIS_DEPS_PREFIX:[^=]+=$DEPS_PREFIX$" "$SMOKE_DIR/CMakeCache.txt" || { echo "Cache smoke Fstrcmp incompatible." >&2; exit 1; }
elif [[ -d "$SMOKE_DIR" && -n "$(find "$SMOKE_DIR" -mindepth 1 -maxdepth 1 -print -quit)" ]]; then echo "Répertoire smoke non vide sans cache." >&2; exit 1; fi
cmake -S "$PROJECT_ROOT/toolchain/tests/fstrcmp-orbis-smoke" -B "$SMOKE_DIR" -G Ninja \
  -DCMAKE_TOOLCHAIN_FILE="$PROJECT_ROOT/toolchain/cmake/orbis-sdk-base.cmake" \
  -DORBIS_SDK_BUNDLE_ROOT="$SDK_ROOT" -DORBIS_DEPS_PREFIX="$DEPS_PREFIX" \
  2>&1 | tee "$LOG_DIR/fstrcmp-smoke-configure.log"
cmake --build "$SMOKE_DIR" --parallel "$JOBS" --verbose 2>&1 | tee "$LOG_DIR/fstrcmp-smoke-build.log"
SMOKE_BINARY="$SMOKE_DIR/fstrcmp-orbis-smoke"
[[ -s "$SMOKE_BINARY" ]] || { echo "ELF smoke Fstrcmp absent." >&2; exit 1; }
readelf -h "$SMOKE_BINARY" | grep -E 'Machine:[[:space:]]+Advanced Micro Devices X86-64' >/dev/null
readelf -d "$SMOKE_BINARY" | grep -F '[libkernel.so]' >/dev/null
llvm-nm "$SMOKE_BINARY" | grep -E '[[:space:]]T fstrcmp$' >/dev/null || { echo "Symbole fstrcmp absent de l'ELF smoke." >&2; exit 1; }
{
  printf 'version=%s\n' "$VERSION"
  printf 'archive_sha512=%s\n' "$SHA512"
  printf 'library=%s\n' "$LIBRARY"
  printf 'library_size=%s\n' "$(stat -c '%s' "$LIBRARY")"
  printf 'library_sha256=%s\n' "$(sha256sum "$LIBRARY" | awk '{print $1}')"
  printf 'target=%s\n' "$TRIPLE"
  printf 'clang=%s\n' "$($CC --version | head -1)"
  printf 'smoke=%s\n' "$SMOKE_BINARY"
  printf 'smoke_sha256=%s\n' "$(sha256sum "$SMOKE_BINARY" | awk '{print $1}')"
  printf 'build=SUCCESS\nps4_test=NOT_RUN\n'
} | tee "$LOG_DIR/fstrcmp-summary.txt"
echo "Fstrcmp $VERSION compilé et lié dans un ELF Orbis."
