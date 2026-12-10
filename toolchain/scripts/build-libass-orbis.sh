#!/usr/bin/env bash
set -Eeuo pipefail
SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
PROJECT_ROOT="$(cd -- "$SCRIPT_DIR/../.." && pwd -P)"
source "$SCRIPT_DIR/host-tools-env.sh"
SDK="${ORBIS_SDK_BUNDLE:-}"
PREFIX="${ORBIS_DEPS_PREFIX:-$PROJECT_ROOT/build/deps-orbis}"
LOCK="$PROJECT_ROOT/toolchain/libass-0.17.1.lock"
value() { awk -F= -v k="$1" '$1==k {n++;v=substr($0,index($0,"=")+1)} END {if(n!=1||v=="") exit 1;print v}' "$LOCK"; }
VERSION="$(value version)"; ARCHIVE="$(value archive)"; URL="$(value url)"; SHA512="$(value sha512)"
[[ "$VERSION" == 0.17.1 && "$ARCHIVE" == "libass-$VERSION.tar.xz" && "$URL" == "https://mirrors.kodi.tv/build-deps/sources/$ARCHIVE" && "$SHA512" =~ ^[[:xdigit:]]{128}$ ]] || { echo "Verrou libass invalide." >&2; exit 1; }
[[ -n "$SDK" ]] || { echo "ORBIS_SDK_BUNDLE est obligatoire." >&2; exit 2; }
SDK="$(realpath -e "$SDK")"
for p in "$SDK/toolchain/orbis-sdk.cmake" "$SDK/sdk/include" "$SDK/orbis-compat/include/orbis_prefix.h"; do [[ -e "$p" ]] || { echo "Élément SDK absent : $p" >&2; exit 1; }; done
for t in curl sha512sum tar clang llvm-ar llvm-ranlib llvm-nm readelf make pkg-config cmake ninja nasm; do command -v "$t" >/dev/null || { echo "Outil absent : $t" >&2; exit 2; }; done
PREFIX="$(mkdir -p "$PREFIX" && realpath -e "$PREFIX")"
[[ "$PREFIX" != "$SDK" && "$PREFIX" != "$SDK/"* ]] || { echo "Le préfixe cible doit être distinct du SDK." >&2; exit 1; }
export ORBIS_DEPS_PREFIX="$PREFIX"
bash "$PROJECT_ROOT/toolchain/scripts/prepare-orbis-deps.sh"
PC="$PREFIX/bin/orbis-pkg-config"
[[ -x "$PC" ]] || { echo "Lanceur pkg-config Orbis absent." >&2; exit 1; }
export PKG_CONFIG="$PC" PKG_CONFIG_LIBDIR="$PREFIX/lib/pkgconfig"
unset PKG_CONFIG_PATH PKG_CONFIG_SYSROOT_DIR
for p in 'freetype2 >= 9.17.3' 'fribidi >= 0.19.1' 'harfbuzz >= 1.2.3' 'fontconfig >= 2.10.92'; do "$PC" --exists "$p" || { echo "Dépendance cible absente : $p" >&2; exit 1; }; done
for p in freetype2 fribidi harfbuzz fontconfig; do [[ "$(realpath -e "$("$PC" --variable=prefix "$p")")" == "$PREFIX" ]] || { echo "Métadonnées $p hors préfixe Orbis." >&2; exit 1; }; done
CACHE="$PROJECT_ROOT/build/sources"; SRC="$CACHE/libass-$VERSION"; TARBALL="$CACHE/$ARCHIVE"
mkdir -p "$CACHE" "$PREFIX/logs"
if [[ -f "$TARBALL" ]]; then [[ "$(sha512sum "$TARBALL" | awk '{print $1}')" == "$SHA512" ]] || { echo "SHA-512 archive en cache incorrect." >&2; exit 1; }
else
  TMP="$TARBALL.part"; curl --fail --location --retry 2 --connect-timeout 15 --max-time 180 "$URL" -o "$TMP"
  [[ "$(sha512sum "$TMP" | awk '{print $1}')" == "$SHA512" ]] || { rm -f "$TMP"; echo "SHA-512 téléchargé incorrect." >&2; exit 1; }; mv "$TMP" "$TARBALL"
fi
if [[ ! -d "$SRC" ]]; then
  TMP="$SRC.part.$$"; mkdir -p "$TMP"; tar -xf "$TARBALL" --strip-components=1 -C "$TMP"
  [[ -f "$TMP/configure" && -f "$TMP/libass/ass.h" ]] || { echo "Archive libass incomplète." >&2; exit 1; }
  printf '%s\n' "$SHA512" > "$TMP/.source-sha512"; mv "$TMP" "$SRC"
else
  [[ -f "$SRC/.source-sha512" && "$(cat "$SRC/.source-sha512")" == "$SHA512" ]] || { echo "Sources libass non vérifiées." >&2; exit 1; }
fi
CC="$(command -v clang)"; AR="$(command -v llvm-ar)"; RANLIB="$(command -v llvm-ranlib)"
TRIPLE=x86_64-pc-freebsd12-elf
CFLAGS="--target=$TRIPLE -fPIC -funwind-tables -D__PS4__ -DPS4 -D__ORBIS__ -D_BSD_SOURCE=1 -isysroot $SDK/sdk -isystem $SDK/orbis-compat/include -isystem $SDK/sdk/include -D_FILE_OFFSET_BITS=64 -O2"
CPPFLAGS="-I$PREFIX/include"; LDFLAGS="-L$PREFIX/lib -fuse-ld=lld -nostdlib -pie -Wl,-m,elf_x86_64 -Wl,--script=$SDK/orbis-compat/cmake/orbis-tls.ld -Wl,--eh-frame-hdr -Wl,--no-rosegment -L$SDK/sdk/lib -Wl,--whole-archive $SDK/orbis-compat/build/liborbis-compat.a -Wl,--no-whole-archive -lc -lkernel -lc++ $SDK/sdk/lib/crt1.o"
BUILD="$PREFIX/work/libass-orbis-$HOST_TOOLCHAIN_ID"; BDIR="$BUILD/source-build"; SMOKE="$BUILD/smoke"; LOG="$PREFIX/logs"
mkdir -p "$BDIR" "$BUILD"
ID="source=$SRC
sha512=$SHA512
sdk=$SDK
prefix=$PREFIX
target=$TRIPLE
cc=$CC
clang=$($CC --version | head -1)
cflags=$CFLAGS
cppflags=$CPPFLAGS
ldflags=$LDFLAGS
pkg_config=$PC
options=disable-shared,default-features"
if [[ -f "$BDIR/Makefile" ]]; then [[ -f "$BUILD/build-inputs.txt" && "$(cat "$BUILD/build-inputs.txt")" == "$ID" ]] || { echo "Entrées du cache libass différentes ; refus de réutiliser." >&2; exit 1; }
elif [[ -n "$(find "$BDIR" -mindepth 1 -maxdepth 1 -print -quit)" ]]; then echo "Répertoire de build libass non vide sans Makefile." >&2; exit 1
else
  (cd "$BDIR"; env CC="$CC" AR="$AR" RANLIB="$RANLIB" CFLAGS="$CFLAGS" CPPFLAGS="$CPPFLAGS" LDFLAGS="$LDFLAGS" PKG_CONFIG="$PC" PKG_CONFIG_LIBDIR="$PREFIX/lib/pkgconfig" "$SRC/configure" --host=x86_64-pc-freebsd12 --prefix="$PREFIX" --disable-shared 2>&1 | tee "$LOG/libass-configure.log")
  printf '%s' "$ID" > "$BUILD/build-inputs.txt"
fi
grep -F "prefix = $PREFIX" "$BDIR/Makefile" >/dev/null || { echo "Préfixe d'installation libass inattendu." >&2; exit 1; }
grep -F "enable_shared='no'" "$BDIR/config.status" >/dev/null || { echo "libass partagé activé de manière inattendue." >&2; exit 1; }
JOBS="${JOBS:-$(nproc)}"; [[ "$JOBS" =~ ^[1-9][0-9]*$ ]] || { echo "JOBS invalide." >&2; exit 2; }
STATIC_ARCHIVE_MARKER="$BUILD/static-archive-link-flags-v1"
if [[ ! -f "$STATIC_ARCHIVE_MARKER" ]]; then make -C "$BDIR" clean 2>&1 | tee "$LOG/libass-clean.log"; fi
make -C "$BDIR" -j"$JOBS" V=1 LDFLAGS="-L$PREFIX/lib" 2>&1 | tee "$LOG/libass-build.log"
make -C "$BDIR" install 2>&1 | tee "$LOG/libass-install.log"
LIB="$PREFIX/lib/libass.a"; PCFILE="$PREFIX/lib/pkgconfig/libass.pc"
for f in "$LIB" "$PCFILE" "$PREFIX/include/ass/ass.h" "$PREFIX/include/ass/ass_types.h"; do [[ -s "$f" ]] || { echo "Artefact libass absent : $f" >&2; exit 1; }; done
[[ ! -e "$PREFIX/lib/libass.so" ]] || { echo "Une bibliothèque partagée libass a été installée." >&2; exit 1; }
if llvm-ar t "$LIB" | grep -q "liborbis-compat"; then echo "libass.a contient incorrectement liborbis-compat.a." >&2; exit 1; fi
touch "$STATIC_ARCHIVE_MARKER"
[[ "$("$PC" --modversion libass)" == "$VERSION" && "$(realpath -e "$("$PC" --variable=prefix libass)")" == "$PREFIX" ]] || { echo "Métadonnées libass incorrectes." >&2; exit 1; }
for s in ass_library_init ass_library_done ass_renderer_init ass_render_frame; do llvm-nm -g --defined-only "$LIB" | grep -E "[[:space:]]$s$" >/dev/null || { echo "Symbole public absent : $s" >&2; exit 1; }; done
if [[ -f "$SMOKE/CMakeCache.txt" ]]; then grep -Fxq "CMAKE_HOME_DIRECTORY:INTERNAL=$PROJECT_ROOT/toolchain/tests/libass-orbis-smoke" "$SMOKE/CMakeCache.txt" && grep -Eq "^CMAKE_TOOLCHAIN_FILE:[^=]+=$PROJECT_ROOT/toolchain/cmake/orbis-sdk-base.cmake$" "$SMOKE/CMakeCache.txt" && grep -Eq "^ORBIS_DEPS_PREFIX:[^=]+=$PREFIX$" "$SMOKE/CMakeCache.txt" || { echo "Cache smoke libass incompatible." >&2; exit 1; }
elif [[ -n "$(find "$SMOKE" -mindepth 1 -maxdepth 1 -print -quit 2>/dev/null)" ]]; then echo "Répertoire smoke non vide sans cache CMake." >&2; exit 1; fi
cmake -S "$PROJECT_ROOT/toolchain/tests/libass-orbis-smoke" -B "$SMOKE" -G Ninja -DCMAKE_TOOLCHAIN_FILE="$PROJECT_ROOT/toolchain/cmake/orbis-sdk-base.cmake" -DORBIS_SDK_BUNDLE_ROOT="$SDK" -DORBIS_DEPS_PREFIX="$PREFIX" 2>&1 | tee "$LOG/libass-smoke-configure.log"
cmake --build "$SMOKE" --parallel "$JOBS" --verbose 2>&1 | tee "$LOG/libass-smoke-build.log"
BIN="$SMOKE/libass-orbis-smoke"
readelf -h "$BIN" | grep -E 'Machine:[[:space:]]+Advanced Micro Devices X86-64' >/dev/null
readelf -d "$BIN" | grep -F '[libkernel.so]' >/dev/null
llvm-nm "$BIN" | grep -E '[[:space:]]T ass_library_init$' >/dev/null || { echo "Symbole libass non résolu dans l'ELF smoke." >&2; exit 1; }
{ echo "Version : $VERSION"; echo "SHA-512 archive : $SHA512"; echo "Bibliothèque : $LIB"; echo "Taille : $(stat -c %s "$LIB") octets"; echo "SHA-256 : $(sha256sum "$LIB" | awk '{print $1}')"; echo "Cible : $TRIPLE"; echo "Smoke ELF : $BIN"; echo "Build : SUCCESS"; echo "Exécution PS4 : NON TESTÉE"; } | tee "$LOG/libass-summary.txt"
