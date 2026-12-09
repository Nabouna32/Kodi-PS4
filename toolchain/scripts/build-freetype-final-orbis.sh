#!/usr/bin/env bash
set -Eeuo pipefail
ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../.." && pwd -P)"
LOCK="$ROOT/toolchain/freetype-2.13.2.lock"
SDK="${ORBIS_SDK_BUNDLE:-}"
PREFIX="${ORBIS_DEPS_PREFIX:-$ROOT/build/deps-orbis}"
value() { awk -F= -v key="$1" '$1 == key { n++; v=substr($0,index($0,"=")+1) } END { if(n!=1 || v=="") exit 1; print v }' "$LOCK"; }
for key in version archive url sha512; do value "$key" >/dev/null || { echo "Invalid FreeType lock: $key" >&2; exit 1; }; done
VERSION="$(value version)"; ARCHIVE="$(value archive)"; URL="$(value url)"; SHA512="$(value sha512)"
[[ "$ARCHIVE" == "freetype-$VERSION.tar.xz" && "$URL" == "https://download.savannah.gnu.org/releases/freetype/$ARCHIVE" && "$SHA512" =~ ^[[:xdigit:]]{128}$ ]] || { echo "Invalid FreeType source lock." >&2; exit 1; }
[[ -n "$SDK" ]] || { echo "Set ORBIS_SDK_BUNDLE." >&2; exit 2; }
SDK="$(realpath -e "$SDK")"
[[ -f "$SDK/toolchain/orbis-sdk.cmake" ]] || { echo "OrbisSDK toolchain missing." >&2; exit 1; }
for tool in curl sha512sum tar cmake ninja clang clang++ llvm-ar llvm-ranlib llvm-strip ld.lld pkg-config readelf nm; do command -v "$tool" >/dev/null || { echo "Required tool missing: $tool" >&2; exit 2; }; done
PREFIX="$(mkdir -p "$PREFIX" && realpath -e "$PREFIX")"
[[ "$PREFIX" != "$SDK" && "$PREFIX" != "$SDK/"* ]] || { echo "Target prefix must not be inside SDK." >&2; exit 1; }
export ORBIS_DEPS_PREFIX="$PREFIX"
bash "$ROOT/toolchain/scripts/prepare-orbis-deps.sh"
PC="$PREFIX/bin/orbis-pkg-config"
[[ -x "$PC" ]] || { echo "Orbis pkg-config wrapper missing." >&2; exit 1; }
export PKG_CONFIG="$PC" PKG_CONFIG_LIBDIR="$PREFIX/lib/pkgconfig:$PREFIX/libdata/pkgconfig"
unset PKG_CONFIG_PATH PKG_CONFIG_SYSROOT_DIR
for f in "$PREFIX/lib/libbz2.a" "$PREFIX/include/bzlib.h" "$PREFIX/lib/libharfbuzz.a" "$PREFIX/include/harfbuzz/hb.h" "$PREFIX/include/harfbuzz/hb-ft.h" "$PREFIX/lib/libfreetype.a" "$PREFIX/include/freetype2/ft2build.h"; do
  [[ -s "$f" ]] || { echo "Required Orbis artifact missing: $f" >&2; exit 1; }
done
HARFBUZZ_PC=""
for candidate in "$PREFIX/lib/pkgconfig/harfbuzz.pc" "$PREFIX/libdata/pkgconfig/harfbuzz.pc"; do
  if [[ -s "$candidate" ]]; then
    [[ -z "$HARFBUZZ_PC" ]] || { echo "Ambiguous HarfBuzz pkg-config metadata in both target directories." >&2; exit 1; }
    HARFBUZZ_PC="$candidate"
  fi
done
[[ -n "$HARFBUZZ_PC" ]] || { echo "HarfBuzz pkg-config metadata missing from lib/pkgconfig and libdata/pkgconfig." >&2; exit 1; }
"$PC" --exists harfbuzz freetype2 || { echo "HarfBuzz/FreeType bootstrap not resolved." >&2; exit 1; }
for p in harfbuzz freetype2; do
  resolved="$("$PC" --variable=prefix "$p")"
  [[ "$(realpath -e "$resolved")" == "$PREFIX" ]] || { echo "$p resolved outside target prefix: $resolved" >&2; exit 1; }
done
SOURCES="$ROOT/build/sources"; ARCHIVE_PATH="$SOURCES/$ARCHIVE"; SOURCE="$SOURCES/freetype-$VERSION"
BUILD_ROOT="$PREFIX/work/freetype-final-orbis"; BUILD="$BUILD_ROOT/build"; SMOKE="$BUILD_ROOT/smoke"; LOGS="$PREFIX/logs"
mkdir -p "$SOURCES" "$BUILD_ROOT" "$LOGS"
if [[ -f "$ARCHIVE_PATH" ]]; then
  [[ "$(sha512sum "$ARCHIVE_PATH" | awk '{print $1}')" == "$SHA512" ]] || { echo "Cached FreeType SHA-512 mismatch." >&2; exit 1; }
else
  curl --fail --location --retry 2 --connect-timeout 15 --max-time 180 "$URL" --output "$ARCHIVE_PATH.part"
  [[ "$(sha512sum "$ARCHIVE_PATH.part" | awk '{print $1}')" == "$SHA512" ]] || { rm -f "$ARCHIVE_PATH.part"; echo "Downloaded FreeType SHA-512 mismatch." >&2; exit 1; }
  mv "$ARCHIVE_PATH.part" "$ARCHIVE_PATH"
fi
if [[ -d "$SOURCE" ]]; then
  [[ -f "$SOURCE/.source-sha512" && "$(cat "$SOURCE/.source-sha512")" == "$SHA512" ]] || { echo "Extracted FreeType source is not verified." >&2; exit 1; }
else
  mkdir -p "$SOURCE"; tar -xf "$ARCHIVE_PATH" --strip-components=1 -C "$SOURCE"; printf '%s\n' "$SHA512" > "$SOURCE/.source-sha512"
fi
[[ -f "$SOURCE/CMakeLists.txt" && -f "$SOURCE/include/ft2build.h" ]] || { echo "Incomplete FreeType source." >&2; exit 1; }
INPUTS="source=$SOURCE
sha512=$SHA512
toolchain=$ROOT/toolchain/cmake/orbis-sdk-base.cmake
prefix=$PREFIX"
INPUTS_FILE="$BUILD_ROOT/build-inputs.txt"
if [[ -f "$BUILD/CMakeCache.txt" ]]; then
  grep -Fxq "CMAKE_HOME_DIRECTORY:INTERNAL=$SOURCE" "$BUILD/CMakeCache.txt" &&
  grep -Eq "^CMAKE_TOOLCHAIN_FILE:[^=]+=$ROOT/toolchain/cmake/orbis-sdk-base.cmake$" "$BUILD/CMakeCache.txt" &&
  [[ -f "$INPUTS_FILE" && "$(cat "$INPUTS_FILE")" == "$INPUTS" ]] || { echo "Final CMake cache belongs to different inputs." >&2; exit 1; }
elif [[ -d "$BUILD" && -n "$(find "$BUILD" -mindepth 1 -maxdepth 1 -print -quit)" ]]; then
  echo "Non-empty final build directory without CMake cache." >&2; exit 1
fi
if [[ ! -f "$BUILD/CMakeCache.txt" ]] &&
   grep -Eq '^[[:space:]]*#define[[:space:]]+FT_CONFIG_OPTION_USE_HARFBUZZ([[:space:]]|$)' "$PREFIX/include/freetype2/freetype/config/ftoption.h"; then
  echo "Bootstrap FreeType was replaced without a matching final build cache." >&2; exit 1
fi
JOBS="${JOBS:-$(nproc)}"; [[ "$JOBS" =~ ^[1-9][0-9]*$ ]] || { echo "Invalid JOBS." >&2; exit 2; }
COMPAT=(); CMAKE_MAJOR="$(cmake --version | awk 'NR==1 {split($3,v,".");print v[1]}')"
if [[ "$CMAKE_MAJOR" -ge 4 ]]; then COMPAT+=(-DCMAKE_POLICY_VERSION_MINIMUM=3.5); fi

echo "=== Configure FreeType $VERSION final: BZip2 + HarfBuzz required ==="
cmake -S "$SOURCE" -B "$BUILD" -G Ninja \
  -DCMAKE_TOOLCHAIN_FILE="$ROOT/toolchain/cmake/orbis-sdk-base.cmake" \
  -DORBIS_SDK_BUNDLE_ROOT="$SDK" -DORBIS_DEPS_PREFIX="$PREFIX" \
  -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX="$PREFIX" \
  -DCMAKE_INSTALL_LIBDIR=lib -DCMAKE_INSTALL_INCLUDEDIR=include -DBUILD_SHARED_LIBS=OFF \
  -DFT_DISABLE_ZLIB=ON -DFT_DISABLE_BZIP2=OFF -DFT_REQUIRE_BZIP2=ON \
  -DFT_DISABLE_PNG=ON -DFT_DISABLE_HARFBUZZ=OFF -DFT_REQUIRE_HARFBUZZ=ON \
  -DFT_DISABLE_BROTLI=ON "${COMPAT[@]}" 2>&1 | tee "$LOGS/freetype-final-configure.log"

CACHE="$BUILD/CMakeCache.txt"
for option in FT_DISABLE_BZIP2:BOOL=OFF FT_REQUIRE_BZIP2:BOOL=ON FT_DISABLE_HARFBUZZ:BOOL=OFF FT_REQUIRE_HARFBUZZ:BOOL=ON FT_DISABLE_PNG:BOOL=ON FT_DISABLE_ZLIB:BOOL=ON FT_DISABLE_BROTLI:BOOL=ON; do
  grep -Fxq "$option" "$CACHE" || { echo "Final option not applied: $option" >&2; exit 1; }
done
for pair in "BZIP2_INCLUDE_DIR=$PREFIX/include" "BZIP2_LIBRARY_RELEASE=$PREFIX/lib/libbz2.a" "HarfBuzz_INCLUDE_DIR=$PREFIX/include/harfbuzz" "HarfBuzz_LIBRARY=$PREFIX/lib/libharfbuzz.a"; do
  key="${pair%%=*}"; expected="${pair#*=}"; actual="$(sed -n "s|^${key}:[^=]*=||p" "$CACHE" | tail -n 1)"
  [[ "$actual" == "$expected" ]] || { echo "$key resolved to ${actual:-<missing>}, expected $expected" >&2; exit 1; }
done
printf '%s' "$INPUTS" > "$INPUTS_FILE"
echo "=== Build FreeType final ==="
cmake --build "$BUILD" --parallel "$JOBS" --verbose 2>&1 | tee "$LOGS/freetype-final-build.log"
echo "=== Install FreeType final ==="
cmake --install "$BUILD" 2>&1 | tee "$LOGS/freetype-final-install.log"

LIB="$PREFIX/lib/libfreetype.a"; OPTIONS="$PREFIX/include/freetype2/freetype/config/ftoption.h"
for f in "$LIB" "$PREFIX/lib/pkgconfig/freetype2.pc" "$PREFIX/include/freetype2/ft2build.h" "$OPTIONS"; do [[ -s "$f" ]] || { echo "Final artifact missing: $f" >&2; exit 1; }; done
for option in FT_CONFIG_OPTION_USE_HARFBUZZ FT_CONFIG_OPTION_USE_BZIP2; do
  grep -Eq "^[[:space:]]*#define[[:space:]]+$option([[:space:]]|$)" "$OPTIONS" || { echo "Final integration missing: $option" >&2; exit 1; }
done
nm -g --defined-only "$LIB" | grep -E '[[:space:]]FT_Init_FreeType$' >/dev/null || { echo "FT_Init_FreeType missing." >&2; exit 1; }
PKG_PREFIX="$("$PC" --variable=prefix freetype2)"
[[ "$(realpath -e "$PKG_PREFIX")" == "$PREFIX" ]] || { echo "freetype2.pc outside target prefix: $PKG_PREFIX" >&2; exit 1; }
PKG_FLAGS="$("$PC" --cflags --libs freetype2 harfbuzz)"
[[ "$PKG_FLAGS" == *"-I$PREFIX/include/freetype2"* && "$PKG_FLAGS" == *"-I$PREFIX/include/harfbuzz"* && "$PKG_FLAGS" == *"-L$PREFIX/lib"* ]] || { echo "pkg-config flags outside target prefix: $PKG_FLAGS" >&2; exit 1; }

echo "=== Orbis smoke: final FreeType + HarfBuzz + BZip2 ==="
cmake -S "$ROOT/toolchain/tests/freetype-final-smoke" -B "$SMOKE" -G Ninja \
  -DCMAKE_TOOLCHAIN_FILE="$ROOT/toolchain/cmake/orbis-sdk-base.cmake" \
  -DORBIS_SDK_BUNDLE_ROOT="$SDK" -DORBIS_DEPS_PREFIX="$PREFIX" \
  2>&1 | tee "$LOGS/freetype-final-smoke-configure.log"
cmake --build "$SMOKE" --parallel "$JOBS" --verbose 2>&1 | tee "$LOGS/freetype-final-smoke-build.log"
BINARY="$SMOKE/freetype-final-smoke"
readelf -h "$BINARY" | grep -E 'Type:.*DYN.*Position-Independent Executable file' >/dev/null
readelf -d "$BINARY" | grep -F '[libkernel.so]' >/dev/null
for symbol in FT_Init_FreeType hb_ft_font_create_referenced BZ2_bzBuffToBuffCompress; do
  nm -g --defined-only "$BINARY" | grep -E "[[:space:]]$symbol$" >/dev/null || { echo "Smoke symbol missing: $symbol" >&2; exit 1; }
done
echo "=== Rebuild HarfBuzz smoke after FreeType replacement ==="
cmake --build "$PREFIX/work/harfbuzz-orbis/smoke" --parallel "$JOBS" --verbose 2>&1 | tee "$LOGS/harfbuzz-final-freetype-smoke-build.log"
readelf -h "$PREFIX/work/harfbuzz-orbis/smoke/harfbuzz-orbis-smoke" | grep -E 'Type:.*DYN.*Position-Independent Executable file' >/dev/null
{
  printf 'FreeType version: %s\nArchive SHA-512: %s\n' "$VERSION" "$SHA512"
  printf 'Library: %s\nLibrary size: %s bytes\nLibrary SHA-256: %s\n' "$LIB" "$(stat -c %s "$LIB")" "$(sha256sum "$LIB" | awk '{print $1}')"
  printf 'pkg-config version: %s\nprefix: %s\nflags: %s\n' "$("$PC" --modversion freetype2)" "$PKG_PREFIX" "$PKG_FLAGS"
  printf 'BZip2: %s\nHarfBuzz: %s\nSmoke ELF: %s\nBuild: SUCCESS\nPS4 execution: NOT TESTED\n' "$PREFIX/lib/libbz2.a" "$PREFIX/lib/libharfbuzz.a" "$BINARY"
} | tee "$LOGS/freetype-final-summary.txt"
echo "Success: final FreeType built, installed, and linked into an Orbis smoke ELF."
