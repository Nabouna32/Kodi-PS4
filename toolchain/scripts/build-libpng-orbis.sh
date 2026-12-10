#!/usr/bin/env bash
set -Eeuo pipefail
SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
PROJECT_ROOT="$(cd -- "$SCRIPT_DIR/../.." && pwd -P)"
source "$SCRIPT_DIR/host-tools-env.sh"
LOCK_FILE="$PROJECT_ROOT/toolchain/libpng-1.6.37.lock"
SDK_ROOT="${ORBIS_SDK_BUNDLE:-}"
DEPS_PREFIX="${ORBIS_DEPS_PREFIX:-$PROJECT_ROOT/build/deps-orbis}"
lock_value() { awk -F= -v key="$1" '$1 == key {n++; v=substr($0,index($0,"=")+1)} END {if(n!=1 || v=="") exit 1; print v}' "$LOCK_FILE"; }
for key in version archive url sha512; do lock_value "$key" >/dev/null || { echo "Invalid libpng lock: $key" >&2; exit 1; }; done
VERSION="$(lock_value version)"; ARCHIVE="$(lock_value archive)"; URL="$(lock_value url)"; SHA512="$(lock_value sha512)"
[[ "$VERSION" == 1.6.37 && "$ARCHIVE" == "libpng-$VERSION.tar.gz" && "$URL" == "https://mirrors.kodi.tv/build-deps/sources/$ARCHIVE" && "$SHA512" =~ ^[[:xdigit:]]{128}$ ]] || { echo "Invalid libpng source lock." >&2; exit 1; }
[[ -n "$SDK_ROOT" ]] || { echo "ORBIS_SDK_BUNDLE is required." >&2; exit 2; }
SDK_ROOT="$(realpath -e "$SDK_ROOT")"
for path in "$SDK_ROOT/toolchain/orbis-sdk.cmake" "$SDK_ROOT/sdk/include" "$SDK_ROOT/sdk/lib"; do [[ -e "$path" ]] || { echo "Missing SDK component: $path" >&2; exit 1; }; done
for tool in curl sha512sum tar cmake ninja clang llvm-nm readelf git; do command -v "$tool" >/dev/null || { echo "Missing tool: $tool" >&2; exit 2; }; done
DEPS_PREFIX="$(mkdir -p "$DEPS_PREFIX" && realpath -e "$DEPS_PREFIX")"
[[ "$DEPS_PREFIX" != "$SDK_ROOT" && "$DEPS_PREFIX" != "$SDK_ROOT/"* ]] || { echo "Dependency prefix must be outside SDK." >&2; exit 1; }
export ORBIS_DEPS_PREFIX="$DEPS_PREFIX"
bash "$PROJECT_ROOT/toolchain/scripts/prepare-orbis-deps.sh"
PKG_CONFIG_WRAPPER="$DEPS_PREFIX/bin/orbis-pkg-config"
[[ -x "$PKG_CONFIG_WRAPPER" ]] || { echo "Missing Orbis pkg-config wrapper." >&2; exit 1; }
"$PKG_CONFIG_WRAPPER" --exists zlib
[[ "$("$PKG_CONFIG_WRAPPER" --modversion zlib)" == 1.3 ]] || { echo "Expected zlib 1.3 in target prefix." >&2; exit 1; }

SOURCE_CACHE="$PROJECT_ROOT/build/sources"; SOURCE_ARCHIVE="$SOURCE_CACHE/$ARCHIVE"; SOURCE_DIR="$SOURCE_CACHE/libpng-$VERSION"
BUILD_ROOT="$DEPS_PREFIX/work/libpng-orbis-$HOST_TOOLCHAIN_ID-${SHA512:0:12}"; BUILD_DIR="$BUILD_ROOT/build"; SMOKE_DIR="$BUILD_ROOT/smoke-static-libpng"; LOG_DIR="$DEPS_PREFIX/logs"
mkdir -p "$SOURCE_CACHE" "$BUILD_ROOT" "$LOG_DIR"
if [[ -f "$SOURCE_ARCHIVE" ]]; then
  [[ "$(sha512sum "$SOURCE_ARCHIVE" | awk '{print $1}')" == "$SHA512" ]] || { echo "Cached libpng archive SHA-512 mismatch." >&2; exit 1; }
else
  TEMP_ARCHIVE="$SOURCE_ARCHIVE.part"
  curl --fail --location --retry 2 --connect-timeout 15 --max-time 180 "$URL" --output "$TEMP_ARCHIVE"
  [[ "$(sha512sum "$TEMP_ARCHIVE" | awk '{print $1}')" == "$SHA512" ]] || { rm -f "$TEMP_ARCHIVE"; echo "Downloaded libpng SHA-512 mismatch." >&2; exit 1; }
  mv "$TEMP_ARCHIVE" "$SOURCE_ARCHIVE"
fi
if [[ -d "$SOURCE_DIR" ]]; then
  [[ -f "$SOURCE_DIR/.source-sha512" && "$(cat "$SOURCE_DIR/.source-sha512")" == "$SHA512" ]] || { echo "Unverified existing libpng source." >&2; exit 1; }
else
  TEMP_SOURCE="$SOURCE_DIR.part.$$"; mkdir -p "$TEMP_SOURCE"; tar -xf "$SOURCE_ARCHIVE" --strip-components=1 -C "$TEMP_SOURCE"
  [[ -f "$TEMP_SOURCE/CMakeLists.txt" && -f "$TEMP_SOURCE/png.h" && -f "$TEMP_SOURCE/scripts/pnglibconf.h.prebuilt" ]] || { echo "Incomplete libpng source archive." >&2; exit 1; }
  printf '%s\n' "$SHA512" > "$TEMP_SOURCE/.source-sha512"; mv "$TEMP_SOURCE" "$SOURCE_DIR"
fi
CC="$(command -v clang)"; CLANG_VERSION="$("$CC" --version | awk 'NR==1 {print; exit}')"
ZLIB_LIBRARY="$DEPS_PREFIX/lib/libz.a"; ZLIB_INCLUDE_DIR="$DEPS_PREFIX/include"
[[ -s "$ZLIB_LIBRARY" && -s "$ZLIB_INCLUDE_DIR/zlib.h" ]] || { echo "zlib target artifacts are missing." >&2; exit 1; }
EXPECTED_BUILD_ID="source=$SOURCE_DIR
sha512=$SHA512
sdk=$SDK_ROOT
prefix=$DEPS_PREFIX
toolchain=$HOST_TOOLCHAIN_ID
compiler=$CC
compiler_version=$CLANG_VERSION
cmake=$(cmake --version | head -n 1)
ninja=$(ninja --version)
zlib_library=$ZLIB_LIBRARY
zlib_include=$ZLIB_INCLUDE_DIR
policy_minimum=3.5
options=PNG_SHARED=OFF,PNG_STATIC=ON,PNG_TESTS=OFF,PNG_DEBUG=OFF,PNG_HARDWARE_OPTIMIZATIONS=ON,PNG_BUILD_ZLIB=ON"
BUILD_ID_FILE="$BUILD_ROOT/build-inputs.txt"
if [[ -f "$BUILD_DIR/CMakeCache.txt" ]]; then
  if [[ -f "$BUILD_ID_FILE" ]]; then
    [[ "$(cat "$BUILD_ID_FILE")" == "$EXPECTED_BUILD_ID" ]] || { echo "libpng cache inputs differ; refusing to reuse cache." >&2; exit 1; }
  else
    grep -Fxq "CMAKE_HOME_DIRECTORY:INTERNAL=$SOURCE_DIR" "$BUILD_DIR/CMakeCache.txt" &&
    grep -Eq "^CMAKE_TOOLCHAIN_FILE:[^=]+=$PROJECT_ROOT/toolchain/cmake/orbis-sdk-base.cmake$" "$BUILD_DIR/CMakeCache.txt" &&
    grep -Eq "^ZLIB_LIBRARY:[^=]+=$ZLIB_LIBRARY$" "$BUILD_DIR/CMakeCache.txt" &&
    grep -Eq "^ZLIB_INCLUDE_DIR:[^=]+=$ZLIB_INCLUDE_DIR$" "$BUILD_DIR/CMakeCache.txt" || { echo "Incomplete libpng cache does not match expected inputs." >&2; exit 1; }
  fi
elif [[ -d "$BUILD_DIR" && -n "$(find "$BUILD_DIR" -mindepth 1 -maxdepth 1 -print -quit)" ]]; then
  echo "Non-empty libpng build directory without a valid cache." >&2; exit 1
fi
JOBS="${JOBS:-$(nproc)}"; [[ "$JOBS" =~ ^[1-9][0-9]*$ ]] || { echo "JOBS must be positive." >&2; exit 2; }
echo "=== Configure libpng $VERSION for Orbis ==="
cmake -S "$SOURCE_DIR" -B "$BUILD_DIR" -G Ninja \
  -DCMAKE_TOOLCHAIN_FILE="$PROJECT_ROOT/toolchain/cmake/orbis-sdk-base.cmake" \
  -DORBIS_SDK_BUNDLE_ROOT="$SDK_ROOT" -DORBIS_DEPS_PREFIX="$DEPS_PREFIX" \
  -DCMAKE_INSTALL_PREFIX="$DEPS_PREFIX" -DCMAKE_INSTALL_LIBDIR=lib -DCMAKE_INSTALL_INCLUDEDIR=include \
  -DCMAKE_POLICY_VERSION_MINIMUM=3.5 \
  -DPNG_SHARED=OFF -DPNG_STATIC=ON -DPNG_TESTS=OFF -DPNG_DEBUG=OFF \
  -DPNG_HARDWARE_OPTIMIZATIONS=ON -DPNG_BUILD_ZLIB=ON \
  -DZLIB_LIBRARY="$ZLIB_LIBRARY" -DZLIB_INCLUDE_DIR="$ZLIB_INCLUDE_DIR" \
  2>&1 | tee "$LOG_DIR/libpng-configure.log"
for entry in 'PNG_SHARED:OFF' 'PNG_STATIC:ON' 'PNG_TESTS:OFF' 'PNG_DEBUG:OFF' 'PNG_HARDWARE_OPTIMIZATIONS:ON' 'PNG_BUILD_ZLIB:ON'; do
  key="$(cut -d: -f1 <<< "$entry")"; value="$(cut -d: -f2 <<< "$entry")"
  printf -v pattern '^%s:[^=]+=%s$' "$key" "$value"
  grep -Eq "$pattern" "$BUILD_DIR/CMakeCache.txt" || { echo "Unexpected libpng CMake option: $entry" >&2; exit 1; }
done
grep -Eq "^ZLIB_LIBRARY:[^=]+=$ZLIB_LIBRARY$" "$BUILD_DIR/CMakeCache.txt" || { echo "libpng did not use the target zlib archive." >&2; exit 1; }
grep -Eq "^ZLIB_INCLUDE_DIR:[^=]+=$ZLIB_INCLUDE_DIR$" "$BUILD_DIR/CMakeCache.txt" || { echo "libpng did not use the target zlib headers." >&2; exit 1; }
printf '%s\n' "$EXPECTED_BUILD_ID" > "$BUILD_ID_FILE"
cmake --build "$BUILD_DIR" --target png_static --parallel "$JOBS" --verbose 2>&1 | tee "$LOG_DIR/libpng-build.log"
cmake --install "$BUILD_DIR" 2>&1 | tee "$LOG_DIR/libpng-install.log"
LIBRARY="$DEPS_PREFIX/lib/libpng16.a"
for artifact in "$LIBRARY" "$DEPS_PREFIX/lib/libpng.a" "$DEPS_PREFIX/include/png.h" "$DEPS_PREFIX/include/pngconf.h" "$DEPS_PREFIX/include/pnglibconf.h" "$DEPS_PREFIX/lib/pkgconfig/libpng.pc" "$DEPS_PREFIX/lib/pkgconfig/libpng16.pc"; do
  [[ -s "$artifact" ]] || { echo "Missing libpng artifact: $artifact" >&2; exit 1; }
done
[[ ! -e "$DEPS_PREFIX/lib/libpng16.so" ]] || { echo "Unexpected shared libpng library." >&2; exit 1; }
[[ "$("$PKG_CONFIG_WRAPPER" --modversion libpng)" == "$VERSION" ]] || { echo "libpng pkg-config version mismatch." >&2; exit 1; }
[[ "$(realpath -e "$("$PKG_CONFIG_WRAPPER" --variable=prefix libpng)")" == "$DEPS_PREFIX" ]] || { echo "libpng pkg-config prefix escapes target prefix." >&2; exit 1; }
"$PKG_CONFIG_WRAPPER" --exists libpng
llvm-nm -g --defined-only "$LIBRARY" | grep -E '[[:space:]](png_create_write_struct|png_destroy_write_struct|png_access_version_number)$' >/dev/null

if [[ -f "$SMOKE_DIR/CMakeCache.txt" ]]; then
  grep -Fxq "CMAKE_HOME_DIRECTORY:INTERNAL=$PROJECT_ROOT/toolchain/tests/libpng-orbis-smoke" "$SMOKE_DIR/CMakeCache.txt" &&
  grep -Eq "^CMAKE_TOOLCHAIN_FILE:[^=]+=$PROJECT_ROOT/toolchain/cmake/orbis-sdk-base.cmake$" "$SMOKE_DIR/CMakeCache.txt" &&
  grep -Eq "^ORBIS_DEPS_PREFIX:[^=]+=$DEPS_PREFIX$" "$SMOKE_DIR/CMakeCache.txt" || { echo "libpng smoke cache inputs differ." >&2; exit 1; }
elif [[ -d "$SMOKE_DIR" && -n "$(find "$SMOKE_DIR" -mindepth 1 -maxdepth 1 -print -quit)" ]]; then
  echo "Non-empty libpng smoke directory without CMake cache." >&2; exit 1
fi
cmake -S "$PROJECT_ROOT/toolchain/tests/libpng-orbis-smoke" -B "$SMOKE_DIR" -G Ninja \
  -DCMAKE_TOOLCHAIN_FILE="$PROJECT_ROOT/toolchain/cmake/orbis-sdk-base.cmake" \
  -DORBIS_SDK_BUNDLE_ROOT="$SDK_ROOT" -DORBIS_DEPS_PREFIX="$DEPS_PREFIX" \
  -DPNG_PNG_INCLUDE_DIR="$DEPS_PREFIX/include" -DPNG_LIBRARY_RELEASE="$LIBRARY" \
  -DZLIB_INCLUDE_DIR="$ZLIB_INCLUDE_DIR" -DZLIB_LIBRARY_RELEASE="$ZLIB_LIBRARY" \
  2>&1 | tee "$LOG_DIR/libpng-smoke-configure.log"
PNG_INCLUDE_PATH="$(sed -n 's/^PNG_PNG_INCLUDE_DIR:PATH=//p' "$SMOKE_DIR/CMakeCache.txt")"
PNG_LIBRARY_PATH="$(sed -n 's/^PNG_LIBRARY_RELEASE:FILEPATH=//p' "$SMOKE_DIR/CMakeCache.txt")"
ZLIB_INCLUDE_PATH="$(sed -n 's/^ZLIB_INCLUDE_DIR:PATH=//p' "$SMOKE_DIR/CMakeCache.txt")"
ZLIB_LIBRARY_PATH="$(sed -n 's/^ZLIB_LIBRARY_RELEASE:FILEPATH=//p' "$SMOKE_DIR/CMakeCache.txt")"
[[ -n "$PNG_INCLUDE_PATH" && -n "$PNG_LIBRARY_PATH" && "$(realpath -e "$PNG_INCLUDE_PATH")" == "$DEPS_PREFIX/include" && "$(realpath -e "$PNG_LIBRARY_PATH")" == "$LIBRARY" ]] || { echo "FindPNG resolved paths outside target prefix." >&2; exit 1; }
[[ -n "$ZLIB_INCLUDE_PATH" && -n "$ZLIB_LIBRARY_PATH" && "$(realpath -e "$ZLIB_INCLUDE_PATH")" == "$DEPS_PREFIX/include" && "$(realpath -e "$ZLIB_LIBRARY_PATH")" == "$ZLIB_LIBRARY" ]] || { echo "FindZLIB resolved paths outside target prefix." >&2; exit 1; }
cmake --build "$SMOKE_DIR" --parallel "$JOBS" --verbose 2>&1 | tee "$LOG_DIR/libpng-smoke-build.log"
SMOKE_BINARY="$SMOKE_DIR/libpng-orbis-smoke"
readelf -h "$SMOKE_BINARY" | grep -E 'Type:.*DYN.*Position-Independent Executable file' >/dev/null
readelf -d "$SMOKE_BINARY" | grep -F '[libkernel.so]' >/dev/null
llvm-nm "$SMOKE_BINARY" | grep -E '[[:space:]][tT] (png_create_write_struct|png_destroy_write_struct|png_access_version_number|zlibVersion)$' >/dev/null
{
  echo "libpng version: $VERSION"; echo "Archive SHA-512: $SHA512"; echo "Library: $LIBRARY"
  echo "Library size: $(stat -c %s "$LIBRARY") bytes"; echo "Library SHA-256: $(sha256sum "$LIBRARY" | awk '{print $1}')"
  echo "Headers: $DEPS_PREFIX/include/png.h, pngconf.h, pnglibconf.h"; echo "pkg-config: $DEPS_PREFIX/lib/pkgconfig/libpng.pc"
  echo "FindPNG include: $PNG_INCLUDE_PATH"; echo "FindPNG library: $PNG_LIBRARY_PATH"
  echo "FindZLIB include: $ZLIB_INCLUDE_PATH"; echo "FindZLIB library: $ZLIB_LIBRARY_PATH"; echo "Smoke ELF: $SMOKE_BINARY"
  echo "Compiler: $CLANG_VERSION"; echo "Build: SUCCESS"; echo "PS4 execution: NOT TESTED"
} | tee "$LOG_DIR/libpng-summary.txt"