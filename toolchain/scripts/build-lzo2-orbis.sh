#!/usr/bin/env bash
set -Eeuo pipefail
SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
PROJECT_ROOT="$(cd -- "$SCRIPT_DIR/../.." && pwd -P)"
source "$SCRIPT_DIR/host-tools-env.sh"
LOCK_FILE="$PROJECT_ROOT/toolchain/lzo2-2.10.lock"
SDK_ROOT="${ORBIS_SDK_BUNDLE:-}"
DEPS_PREFIX="${ORBIS_DEPS_PREFIX:-$PROJECT_ROOT/build/deps-orbis}"
lock_value() { awk -F= -v key="$1" '$1 == key {n++; v=substr($0,index($0,"=")+1)} END {if(n!=1 || v=="") exit 1; print v}' "$LOCK_FILE"; }
for key in version archive url sha512; do lock_value "$key" >/dev/null || { echo "Invalid LZO2 lock: $key" >&2; exit 1; }; done
VERSION="$(lock_value version)"; ARCHIVE="$(lock_value archive)"; URL="$(lock_value url)"; SHA512="$(lock_value sha512)"
[[ "$VERSION" == 2.10 && "$ARCHIVE" == "lzo-$VERSION.tar.gz" ]] || { echo "Unexpected LZO2 version/archive." >&2; exit 1; }
[[ "$URL" == "https://mirrors.kodi.tv/build-deps/sources/$ARCHIVE" && "$SHA512" =~ ^[[:xdigit:]]{128}$ ]] || { echo "Invalid LZO2 URL/SHA-512." >&2; exit 1; }
[[ -n "$SDK_ROOT" ]] || { echo "ORBIS_SDK_BUNDLE is required." >&2; exit 2; }
SDK_ROOT="$(realpath -e "$SDK_ROOT")"
for path in "$SDK_ROOT/toolchain/orbis-sdk.cmake" "$SDK_ROOT/sdk/include" "$SDK_ROOT/sdk/lib"; do [[ -e "$path" ]] || { echo "Missing SDK component: $path" >&2; exit 1; }; done
for tool in curl sha512sum sha256sum tar cmake ninja clang llvm-ar llvm-nm readelf; do command -v "$tool" >/dev/null || { echo "Missing tool: $tool" >&2; exit 2; }; done
DEPS_PREFIX="$(mkdir -p "$DEPS_PREFIX" && realpath -e "$DEPS_PREFIX")"
[[ "$DEPS_PREFIX" != "$SDK_ROOT" && "$DEPS_PREFIX" != "$SDK_ROOT/"* ]] || { echo "Dependency prefix must be outside SDK." >&2; exit 1; }
export ORBIS_DEPS_PREFIX="$DEPS_PREFIX"
bash "$SCRIPT_DIR/prepare-orbis-deps.sh"
SOURCE_CACHE="$PROJECT_ROOT/build/sources"; SOURCE_ARCHIVE="$SOURCE_CACHE/$ARCHIVE"; SOURCE_DIR="$SOURCE_CACHE/lzo-$VERSION"
BUILD_ROOT="$DEPS_PREFIX/work/lzo2-orbis-$HOST_TOOLCHAIN_ID-${SHA512:0:12}"
BUILD_DIR="$BUILD_ROOT/build"; SMOKE_DIR="$BUILD_ROOT/smoke"; LOG_DIR="$DEPS_PREFIX/logs"
mkdir -p "$SOURCE_CACHE" "$BUILD_ROOT" "$LOG_DIR"
if [[ -f "$SOURCE_ARCHIVE" ]]; then
  [[ "$(sha512sum "$SOURCE_ARCHIVE" | awk '{print $1}')" == "$SHA512" ]] || { echo "Cached LZO2 archive SHA-512 mismatch." >&2; exit 1; }
else
  TEMP_ARCHIVE="$SOURCE_ARCHIVE.part"
  curl --fail --location --retry 2 --connect-timeout 15 --max-time 180 "$URL" --output "$TEMP_ARCHIVE"
  [[ "$(sha512sum "$TEMP_ARCHIVE" | awk '{print $1}')" == "$SHA512" ]] || { rm -f "$TEMP_ARCHIVE"; echo "Downloaded LZO2 SHA-512 mismatch." >&2; exit 1; }
  mv "$TEMP_ARCHIVE" "$SOURCE_ARCHIVE"
fi
if [[ -d "$SOURCE_DIR" ]]; then
  [[ -f "$SOURCE_DIR/.source-sha512" && "$(cat "$SOURCE_DIR/.source-sha512")" == "$SHA512" ]] || { echo "Unverified existing LZO2 source." >&2; exit 1; }
else
  TEMP_SOURCE="$SOURCE_DIR.part.$$"; mkdir -p "$TEMP_SOURCE"; tar -xzf "$SOURCE_ARCHIVE" --strip-components=1 -C "$TEMP_SOURCE"
  [[ -s "$TEMP_SOURCE/CMakeLists.txt" && -s "$TEMP_SOURCE/include/lzo/lzo1x.h" ]] || { echo "Incomplete LZO2 source archive." >&2; exit 1; }
  printf '%s\n' "$SHA512" > "$TEMP_SOURCE/.source-sha512"; mv "$TEMP_SOURCE" "$SOURCE_DIR"
fi
CC="$(command -v clang)"; CLANG_VERSION="$("$CC" --version | awk 'NR==1 {print; exit}')"
EXPECTED_BUILD_ID="source=$SOURCE_DIR
sha512=$SHA512
sdk=$SDK_ROOT
prefix=$DEPS_PREFIX
toolchain=$HOST_TOOLCHAIN_ID
compiler=$CC
compiler_version=$CLANG_VERSION
cmake=$(cmake --version | head -n 1)
ninja=$(ninja --version)
options=ENABLE_STATIC=ON,ENABLE_SHARED=OFF,Release
install=liblzo2.a,include/lzo/*.h"
BUILD_ID_FILE="$BUILD_ROOT/build-inputs.txt"
if [[ -f "$BUILD_DIR/CMakeCache.txt" ]]; then
  [[ -f "$BUILD_ID_FILE" && "$(cat "$BUILD_ID_FILE")" == "$EXPECTED_BUILD_ID" ]] || { echo "LZO2 build cache inputs differ; refusing to reuse cache." >&2; exit 1; }
elif [[ -d "$BUILD_DIR" && -n "$(find "$BUILD_DIR" -mindepth 1 -maxdepth 1 -print -quit)" ]]; then
  echo "Non-empty LZO2 build directory without a valid cache." >&2; exit 1
fi
JOBS="${JOBS:-$(nproc)}"; [[ "$JOBS" =~ ^[1-9][0-9]*$ ]] || { echo "JOBS must be positive." >&2; exit 2; }
echo "=== Configure LZO2 $VERSION for Orbis ==="
cmake -S "$SOURCE_DIR" -B "$BUILD_DIR" -G Ninja \
  -DCMAKE_TOOLCHAIN_FILE="$PROJECT_ROOT/toolchain/cmake/orbis-sdk-base.cmake" \
  -DORBIS_SDK_BUNDLE_ROOT="$SDK_ROOT" -DORBIS_DEPS_PREFIX="$DEPS_PREFIX" \
  -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX="$DEPS_PREFIX" \
  -DCMAKE_INSTALL_LIBDIR=lib -DCMAKE_INSTALL_INCLUDEDIR=include \
  -DCMAKE_POLICY_VERSION_MINIMUM=3.5 -DENABLE_STATIC=ON -DENABLE_SHARED=OFF \
  2>&1 | tee "$LOG_DIR/lzo2-configure.log"
for option in ENABLE_STATIC:BOOL=ON ENABLE_SHARED:BOOL=OFF CMAKE_BUILD_TYPE:STRING=Release; do
  grep -Fxq "$option" "$BUILD_DIR/CMakeCache.txt" || { echo "Unexpected LZO2 CMake option: $option" >&2; exit 1; }
done
printf '%s\n' "$EXPECTED_BUILD_ID" > "$BUILD_ID_FILE"
cmake --build "$BUILD_DIR" --target lzo_static_lib --parallel "$JOBS" --verbose 2>&1 | tee "$LOG_DIR/lzo2-build.log"
BUILT_LIBRARY="$BUILD_DIR/liblzo2.a"
[[ -s "$BUILT_LIBRARY" ]] || { echo "LZO2 static archive was not produced at $BUILT_LIBRARY." >&2; exit 1; }
llvm-ar t "$BUILT_LIBRARY" >/dev/null
for symbol in __lzo_init_v2 lzo1x_1_compress lzo1x_decompress_safe; do
  llvm-nm -g --defined-only "$BUILT_LIBRARY" | grep -E "[[:space:]]$symbol$" >/dev/null || { echo "Missing LZO2 symbol: $symbol" >&2; exit 1; }
done
if llvm-ar t "$BUILT_LIBRARY" | grep -E 'liborbis-compat|crt1'; then echo "SDK objects found inside liblzo2.a." >&2; exit 1; fi
install -d "$DEPS_PREFIX/lib" "$DEPS_PREFIX/include/lzo"
install -m 0644 "$BUILT_LIBRARY" "$DEPS_PREFIX/lib/liblzo2.a"
find "$SOURCE_DIR/include/lzo" -maxdepth 1 -type f -name '*.h' -exec install -m 0644 {} "$DEPS_PREFIX/include/lzo/" \;
LIBRARY="$DEPS_PREFIX/lib/liblzo2.a"
for artifact in "$LIBRARY" "$DEPS_PREFIX/include/lzo/lzo1x.h" "$DEPS_PREFIX/include/lzo/lzoconf.h"; do
  [[ -s "$artifact" ]] || { echo "Missing LZO2 target artifact: $artifact" >&2; exit 1; }
done
if find "$DEPS_PREFIX/lib" -maxdepth 1 -type f \( -name 'liblzo2.so*' -o -name 'liblzo2.dylib*' \) | grep -q .; then
  echo "Unexpected shared LZO2 library." >&2; exit 1
fi
if [[ -f "$SMOKE_DIR/CMakeCache.txt" ]]; then
  grep -Fxq "CMAKE_HOME_DIRECTORY:INTERNAL=$PROJECT_ROOT/toolchain/tests/lzo2-orbis-smoke" "$SMOKE_DIR/CMakeCache.txt" &&
    grep -Eq "^CMAKE_TOOLCHAIN_FILE:[^=]+=$PROJECT_ROOT/toolchain/cmake/orbis-sdk-base.cmake$" "$SMOKE_DIR/CMakeCache.txt" &&
    grep -Eq "^ORBIS_DEPS_PREFIX:[^=]+=$DEPS_PREFIX$" "$SMOKE_DIR/CMakeCache.txt" || { echo "LZO2 smoke cache inputs differ." >&2; exit 1; }
elif [[ -d "$SMOKE_DIR" && -n "$(find "$SMOKE_DIR" -mindepth 1 -maxdepth 1 -print -quit)" ]]; then
  echo "Non-empty LZO2 smoke directory without CMake cache." >&2; exit 1
fi
cmake -S "$PROJECT_ROOT/toolchain/tests/lzo2-orbis-smoke" -B "$SMOKE_DIR" -G Ninja \
  -DCMAKE_TOOLCHAIN_FILE="$PROJECT_ROOT/toolchain/cmake/orbis-sdk-base.cmake" \
  -DORBIS_SDK_BUNDLE_ROOT="$SDK_ROOT" -DORBIS_DEPS_PREFIX="$DEPS_PREFIX" \
  -DCMAKE_MODULE_PATH="$PROJECT_ROOT/upstream/kodi/cmake/modules" \
  2>&1 | tee "$LOG_DIR/lzo2-smoke-configure.log"
grep -Fxq "LZO2_LIBRARY:FILEPATH=$LIBRARY" "$SMOKE_DIR/CMakeCache.txt" || { echo "FindLzo2 did not select the target static archive." >&2; exit 1; }
grep -Fxq "LZO2_INCLUDE_DIR:PATH=$DEPS_PREFIX/include/lzo" "$SMOKE_DIR/CMakeCache.txt" || { echo "FindLzo2 did not select the target headers." >&2; exit 1; }
cmake --build "$SMOKE_DIR" --parallel "$JOBS" --verbose 2>&1 | tee "$LOG_DIR/lzo2-smoke-build.log"
SMOKE_BINARY="$SMOKE_DIR/lzo2-orbis-smoke"
readelf -h "$SMOKE_BINARY" | grep -E 'Machine:[[:space:]]+Advanced Micro Devices X86-64' >/dev/null
readelf -d "$SMOKE_BINARY" | grep -F '[libkernel.so]' >/dev/null
for symbol in __lzo_init_v2 lzo1x_1_compress lzo1x_decompress_safe; do
  llvm-nm "$SMOKE_BINARY" | grep -E "[[:space:]]T $symbol$" >/dev/null || { echo "Missing LZO2 symbol in smoke ELF: $symbol" >&2; exit 1; }
done
{
  echo "version=$VERSION"; echo "archive_sha512=$SHA512"; echo "library=$LIBRARY"
  echo "library_size=$(stat -c %s "$LIBRARY") bytes"; echo "library_sha256=$(sha256sum "$LIBRARY" | awk '{print $1}')"
  echo "headers=$DEPS_PREFIX/include/lzo"; echo "find_lzo2_library=$LIBRARY"; echo "find_lzo2_include=$DEPS_PREFIX/include/lzo"
  echo "smoke_elf=$SMOKE_BINARY"; echo "smoke_sha256=$(sha256sum "$SMOKE_BINARY" | awk '{print $1}')"
  echo "compiler=$CLANG_VERSION"; echo "build=SUCCESS"; echo "ps4_execution=NOT_TESTED"
} | tee "$LOG_DIR/lzo2-summary.txt"
echo "LZO2 $VERSION compiled and linked into an Orbis ELF."
