#!/usr/bin/env bash
set -Eeuo pipefail
SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
PROJECT_ROOT="$(cd -- "$SCRIPT_DIR/../.." && pwd -P)"
source "$SCRIPT_DIR/host-tools-env.sh"
LOCK_FILE="$PROJECT_ROOT/toolchain/libcdio-0.80.lock"
PATCH_FILE="$PROJECT_ROOT/toolchain/patches/libcdio/0001-orbis-cross-configure.patch"
SDK_ROOT="${ORBIS_SDK_BUNDLE:-}"
DEPS_PREFIX="${ORBIS_DEPS_PREFIX:-$PROJECT_ROOT/build/deps-orbis}"
lock_value() { awk -F= -v key="$1" '$1 == key {n++; v=substr($0,index($0,"=")+1)} END {if(n!=1 || v=="") exit 1; print v}' "$LOCK_FILE"; }
for key in version archive url sha512; do lock_value "$key" >/dev/null || { echo "Verrou libcdio invalide : $key" >&2; exit 1; }; done
VERSION="$(lock_value version)"; ARCHIVE="$(lock_value archive)"; URL="$(lock_value url)"; SHA512="$(lock_value sha512)"
[[ "$VERSION" == 0.80 && "$ARCHIVE" == "libcdio-$VERSION.tar.gz" && "$URL" == "https://mirrors.kodi.tv/build-deps/sources/$ARCHIVE" && "$SHA512" =~ ^[[:xdigit:]]{128}$ ]] || { echo "Verrou de source libcdio invalide." >&2; exit 1; }
[[ -s "$PATCH_FILE" ]] || { echo "Patch Orbis libcdio absent." >&2; exit 1; }
PATCH_SHA256="$(sha256sum "$PATCH_FILE" | awk '{print $1}')"
[[ -n "$SDK_ROOT" ]] || { echo "ORBIS_SDK_BUNDLE est obligatoire." >&2; exit 2; }
SDK_ROOT="$(realpath -e "$SDK_ROOT")"
for path in "$SDK_ROOT/toolchain/orbis-sdk.cmake" "$SDK_ROOT/sdk/include" "$SDK_ROOT/sdk/lib" "$SDK_ROOT/orbis-compat/build/liborbis-compat.a"; do [[ -e "$path" ]] || { echo "Composant SDK absent : $path" >&2; exit 1; }; done
for tool in curl sha512sum sha256sum tar patch autoreconf autoconf automake libtoolize make cmake ninja clang clang++ llvm-ar llvm-ranlib llvm-nm readelf pkg-config; do command -v "$tool" >/dev/null || { echo "Outil absent : $tool" >&2; exit 2; }; done
DEPS_PREFIX="$(mkdir -p "$DEPS_PREFIX" && realpath -e "$DEPS_PREFIX")"
[[ "$DEPS_PREFIX" != "$SDK_ROOT" && "$DEPS_PREFIX" != "$SDK_ROOT/"* ]] || { echo "Le préfixe cible doit rester distinct du SDK." >&2; exit 1; }
export ORBIS_DEPS_PREFIX="$DEPS_PREFIX"
bash "$PROJECT_ROOT/toolchain/scripts/prepare-orbis-deps.sh"
PKG_CONFIG_WRAPPER="$DEPS_PREFIX/bin/orbis-pkg-config"
[[ -x "$PKG_CONFIG_WRAPPER" ]] || { echo "Lanceur pkg-config Orbis absent." >&2; exit 1; }
unset PKG_CONFIG_PATH PKG_CONFIG_SYSROOT_DIR
export PKG_CONFIG="$PKG_CONFIG_WRAPPER" PKG_CONFIG_LIBDIR="$DEPS_PREFIX/lib/pkgconfig"

SOURCE_CACHE="$PROJECT_ROOT/build/sources"
SOURCE_ARCHIVE="$SOURCE_CACHE/$ARCHIVE"
BUILD_ROOT="$DEPS_PREFIX/work/libcdio-orbis-$HOST_TOOLCHAIN_ID-${SHA512:0:12}-${PATCH_SHA256:0:12}"
SOURCE_DIR="$BUILD_ROOT/source"
SMOKE_DIR="$BUILD_ROOT/smoke"
LOG_DIR="$DEPS_PREFIX/logs"
mkdir -p "$SOURCE_CACHE" "$BUILD_ROOT" "$LOG_DIR"
if [[ -f "$SOURCE_ARCHIVE" ]]; then
  [[ "$(sha512sum "$SOURCE_ARCHIVE" | awk '{print $1}')" == "$SHA512" ]] || { echo "SHA-512 de l'archive libcdio en cache incorrect." >&2; exit 1; }
else
  TEMP_ARCHIVE="$SOURCE_ARCHIVE.part"
  curl --fail --location --retry 2 --connect-timeout 15 --max-time 180 "$URL" --output "$TEMP_ARCHIVE"
  [[ "$(sha512sum "$TEMP_ARCHIVE" | awk '{print $1}')" == "$SHA512" ]] || { rm -f "$TEMP_ARCHIVE"; echo "SHA-512 de l'archive libcdio téléchargée incorrect." >&2; exit 1; }
  mv "$TEMP_ARCHIVE" "$SOURCE_ARCHIVE"
fi
SOURCE_MARKER="$SOURCE_DIR/.source-inputs.txt"
EXPECTED_SOURCE_MARKER="archive_sha512=$SHA512
patch_sha256=$PATCH_SHA256"
if [[ -d "$SOURCE_DIR" ]]; then
  [[ -f "$SOURCE_MARKER" && "$(cat "$SOURCE_MARKER")" == "$EXPECTED_SOURCE_MARKER" ]] || { echo "Sources libcdio existantes non conformes aux verrous." >&2; exit 1; }
else
  TEMP_SOURCE="$SOURCE_DIR.part.$$"
  mkdir -p "$TEMP_SOURCE"
  tar -xf "$SOURCE_ARCHIVE" --strip-components=1 -C "$TEMP_SOURCE"
  [[ -f "$TEMP_SOURCE/configure.ac" && -f "$TEMP_SOURCE/lib/driver/Makefile.am" && -f "$TEMP_SOURCE/include/cdio/cdio.h" ]] || { echo "Archive libcdio incomplète." >&2; exit 1; }
  patch --directory="$TEMP_SOURCE" -p1 --forward --batch --ignore-whitespace --input="$PATCH_FILE" 2>&1 | tee "$LOG_DIR/libcdio-patch.log"
  printf '%s\n' "$EXPECTED_SOURCE_MARKER" > "$TEMP_SOURCE/.source-inputs.txt"
  mv "$TEMP_SOURCE" "$SOURCE_DIR"
fi

CC="$(command -v clang)"; CXX="$(command -v clang++)"; AR="$(command -v llvm-ar)"; RANLIB="$(command -v llvm-ranlib)"; NM="$(command -v llvm-nm)"
TRIPLE=x86_64-pc-freebsd12
TARGET_FLAGS="--target=$TRIPLE-elf -fPIC -funwind-tables -D__PS4__ -DPS4 -D__ORBIS__ -D_BSD_SOURCE=1 -isysroot $SDK_ROOT/sdk -isystem $SDK_ROOT/orbis-compat/include -isystem $SDK_ROOT/sdk/include -D_FILE_OFFSET_BITS=64 -O2"
CPPFLAGS="-I$DEPS_PREFIX/include"
CONFIGURE_LDFLAGS="-L$DEPS_PREFIX/lib -fuse-ld=lld -nostdlib -pie -Wl,-m,elf_x86_64 -Wl,--script=$SDK_ROOT/orbis-compat/cmake/orbis-tls.ld -Wl,--eh-frame-hdr -Wl,--no-rosegment -L$SDK_ROOT/sdk/lib -Wl,--whole-archive $SDK_ROOT/orbis-compat/build/liborbis-compat.a -Wl,--no-whole-archive -lc -lkernel -lc++ $SDK_ROOT/sdk/lib/crt1.o"
BUILD_INPUTS="source=$SOURCE_DIR
archive_sha512=$SHA512
patch_sha256=$PATCH_SHA256
sdk=$SDK_ROOT
prefix=$DEPS_PREFIX
target=$TRIPLE
cc=$CC
cxx=$CXX
clang=$($CC --version | head -1)
autoconf=$(autoconf --version | head -1)
automake=$(automake --version | head -1)
libtoolize=$(libtoolize --version | head -1)
cflags=$TARGET_FLAGS
cppflags=$CPPFLAGS
configure_ldflags=$CONFIGURE_LDFLAGS
make_ldflags=-L$DEPS_PREFIX/lib
options=Kodi-recipe-static,no-cd-drivers,no-examples,no-cxx-programs,no-cxx-library"
BUILD_INPUTS_FILE="$BUILD_ROOT/build-inputs.txt"
if [[ -f "$BUILD_INPUTS_FILE" ]]; then
  [[ "$(cat "$BUILD_INPUTS_FILE")" == "$BUILD_INPUTS" ]] || { echo "Entrées du build libcdio différentes ; refus de réutiliser le cache." >&2; exit 1; }
else
  printf '%s' "$BUILD_INPUTS" > "$BUILD_INPUTS_FILE"
fi

echo "=== Regénérer la configuration libcdio $VERSION ==="
(cd "$SOURCE_DIR" && autoreconf -vif 2>&1 | tee "$LOG_DIR/libcdio-autoreconf.log")
echo "=== Configurer libcdio $VERSION pour Orbis ==="
(
  cd "$SOURCE_DIR"
  env CC="$CC" CXX="$CXX" AR="$AR" RANLIB="$RANLIB" NM="$NM" \
    CFLAGS="$TARGET_FLAGS" CXXFLAGS="$TARGET_FLAGS" CPPFLAGS="$CPPFLAGS" \
    LDFLAGS="$CONFIGURE_LDFLAGS" PKG_CONFIG="$PKG_CONFIG_WRAPPER" \
    PKG_CONFIG_LIBDIR="$DEPS_PREFIX/lib/pkgconfig" \
    ./configure --build=x86_64-pc-linux-gnu --host="$TRIPLE" --prefix="$DEPS_PREFIX" \
      --with-cd-drive=no --with-cd-info=no --with-cd-paranoia=no \
      --with-cdda-player=no --with-cd-read=no --with-iso-info=no --with-iso-read=no \
      --disable-example-progs --disable-cpp-progs --disable-cxx --disable-shared \
      2>&1 | tee "$LOG_DIR/libcdio-configure.log"
)
for expected in "enable_shared='no'" "enable_static='yes'"; do
  grep -F "$expected" "$SOURCE_DIR/config.status" >/dev/null || { echo "Option libcdio inattendue : $expected" >&2; exit 1; }
done
JOBS="${JOBS:-$(nproc)}"; [[ "$JOBS" =~ ^[1-9][0-9]*$ ]] || { echo "JOBS invalide." >&2; exit 2; }
echo "=== Compiler les bibliothèques libcdio ==="
make -C "$SOURCE_DIR/lib" -j"$JOBS" V=1 LDFLAGS="-L$DEPS_PREFIX/lib" 2>&1 | tee "$LOG_DIR/libcdio-build.log"
LIBRARY="$SOURCE_DIR/lib/driver/.libs/libcdio.a"
[[ -s "$LIBRARY" ]] || { echo "Archive libcdio.a absente après compilation." >&2; exit 1; }
if llvm-ar t "$LIBRARY" | grep -E 'liborbis-compat|crt1'; then echo "libcdio.a contient des objets du SDK qui ne doivent pas y être intégrés." >&2; exit 1; fi

echo "=== Installer libcdio dans le préfixe Orbis ==="
make -C "$SOURCE_DIR/lib" install LDFLAGS="-L$DEPS_PREFIX/lib" 2>&1 | tee "$LOG_DIR/libcdio-install-library.log"
make -C "$SOURCE_DIR/include" install 2>&1 | tee "$LOG_DIR/libcdio-install-headers.log"
make -C "$SOURCE_DIR" install-data-am 2>&1 | tee "$LOG_DIR/libcdio-install-data.log"
install -m 0644 "$SOURCE_DIR/include/cdio/cdtext.h" "$DEPS_PREFIX/include/cdio/cdtext.h"
INSTALLED_LIBRARY="$DEPS_PREFIX/lib/libcdio.a"
PC_FILE="$DEPS_PREFIX/lib/pkgconfig/libcdio.pc"
for artifact in "$INSTALLED_LIBRARY" "$DEPS_PREFIX/include/cdio/cdio.h" "$DEPS_PREFIX/include/cdio/cdtext.h" "$PC_FILE"; do
  [[ -s "$artifact" ]] || { echo "Artefact libcdio absent : $artifact" >&2; exit 1; }
done
[[ ! -e "$DEPS_PREFIX/lib/libcdio.so" ]] || { echo "Une bibliothèque partagée libcdio a été installée." >&2; exit 1; }
[[ "$("$PKG_CONFIG_WRAPPER" --modversion libcdio)" == "$VERSION" ]] || { echo "Version pkg-config libcdio incorrecte." >&2; exit 1; }
[[ "$(realpath -e "$("$PKG_CONFIG_WRAPPER" --variable=prefix libcdio)")" == "$DEPS_PREFIX" ]] || { echo "Préfixe pkg-config libcdio incorrect." >&2; exit 1; }
"$PKG_CONFIG_WRAPPER" --exists 'libcdio >= 0.80'
for symbol in cdio_open cdio_destroy; do
  llvm-nm -g --defined-only "$INSTALLED_LIBRARY" | grep -E "[[:space:]]$symbol$" >/dev/null || { echo "Symbole public libcdio absent : $symbol" >&2; exit 1; }
done
if llvm-ar t "$INSTALLED_LIBRARY" | grep -E 'liborbis-compat|crt1'; then echo "L'archive installée contient incorrectement des objets du SDK." >&2; exit 1; fi

if [[ -f "$SMOKE_DIR/CMakeCache.txt" ]]; then
  grep -Fxq "CMAKE_HOME_DIRECTORY:INTERNAL=$PROJECT_ROOT/toolchain/tests/libcdio-orbis-smoke" "$SMOKE_DIR/CMakeCache.txt" &&
  grep -Eq "^CMAKE_TOOLCHAIN_FILE:[^=]+=$PROJECT_ROOT/toolchain/cmake/orbis-sdk-base.cmake$" "$SMOKE_DIR/CMakeCache.txt" &&
  grep -Eq "^ORBIS_DEPS_PREFIX:[^=]+=$DEPS_PREFIX$" "$SMOKE_DIR/CMakeCache.txt" || { echo "Cache smoke libcdio incompatible." >&2; exit 1; }
elif [[ -d "$SMOKE_DIR" && -n "$(find "$SMOKE_DIR" -mindepth 1 -maxdepth 1 -print -quit)" ]]; then
  echo "Répertoire smoke non vide sans cache CMake." >&2; exit 1
fi
echo "=== Configurer le smoke CMake/Ninja Orbis ==="
cmake -S "$PROJECT_ROOT/toolchain/tests/libcdio-orbis-smoke" -B "$SMOKE_DIR" -G Ninja \
  -DCMAKE_TOOLCHAIN_FILE="$PROJECT_ROOT/toolchain/cmake/orbis-sdk-base.cmake" \
  -DORBIS_SDK_BUNDLE_ROOT="$SDK_ROOT" -DORBIS_DEPS_PREFIX="$DEPS_PREFIX" \
  -DCMAKE_MODULE_PATH="$PROJECT_ROOT/upstream/kodi/cmake/modules" \
  2>&1 | tee "$LOG_DIR/libcdio-smoke-configure.log"
cmake --build "$SMOKE_DIR" --parallel "$JOBS" --verbose 2>&1 | tee "$LOG_DIR/libcdio-smoke-build.log"
SMOKE_BINARY="$SMOKE_DIR/libcdio-orbis-smoke"
readelf -h "$SMOKE_BINARY" | grep -E 'Machine:[[:space:]]+Advanced Micro Devices X86-64' >/dev/null
readelf -d "$SMOKE_BINARY" | grep -F '[libkernel.so]' >/dev/null
llvm-nm "$SMOKE_BINARY" | grep -E '[[:space:]]T cdio_open$' >/dev/null || { echo "Symbole cdio_open absent de l'ELF smoke." >&2; exit 1; }
{
  echo "Version : $VERSION"; echo "SHA-512 archive : $SHA512"; echo "Patch SHA-256 : $PATCH_SHA256"
  echo "Bibliothèque : $INSTALLED_LIBRARY"; echo "Taille : $(stat -c %s "$INSTALLED_LIBRARY") octets"
  echo "SHA-256 : $(sha256sum "$INSTALLED_LIBRARY" | awk '{print $1}')"
  echo "Headers : $DEPS_PREFIX/include/cdio/cdio.h, cdtext.h"; echo "pkg-config : $PC_FILE"
  echo "Cible : $TRIPLE"; echo "Smoke ELF : $SMOKE_BINARY"; echo "Build : SUCCESS"; echo "Exécution PS4 : NON TESTÉE"
} | tee "$LOG_DIR/libcdio-summary.txt"
