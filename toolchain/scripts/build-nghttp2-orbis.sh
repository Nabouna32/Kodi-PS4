#!/usr/bin/env bash
set -Eeuo pipefail
SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
PROJECT_ROOT="$(cd -- "$SCRIPT_DIR/../.." && pwd -P)"
source "$SCRIPT_DIR/host-tools-env.sh"
LOCK_FILE="$PROJECT_ROOT/toolchain/nghttp2-1.46.0.lock"
SDK_ROOT="${ORBIS_SDK_BUNDLE:-}"
DEPS_PREFIX="${ORBIS_DEPS_PREFIX:-$PROJECT_ROOT/build/deps-orbis}"
lock_value() {
  awk -F= -v key="$1" '$1 == key { count++; value=substr($0, index($0, "=") + 1) } END { if (count != 1 || value == "") exit 1; print value }' "$LOCK_FILE"
}
for key in version archive url sha512 sha256; do
  lock_value "$key" >/dev/null || { echo "Invalid nghttp2 lock key: $key" >&2; exit 1; }
done
VERSION="$(lock_value version)"; ARCHIVE="$(lock_value archive)"; URL="$(lock_value url)"
SHA512="$(lock_value sha512)"; SHA256="$(lock_value sha256)"
[[ "$VERSION" == 1.46.0 && "$ARCHIVE" == "nghttp2-$VERSION.tar.xz" ]] || { echo "Unexpected nghttp2 source identity." >&2; exit 1; }
[[ "$URL" == "https://github.com/nghttp2/nghttp2/releases/download/v$VERSION/$ARCHIVE" ]] || { echo "Unexpected nghttp2 source URL." >&2; exit 1; }
[[ "$SHA512" =~ ^[[:xdigit:]]{128}$ && "$SHA256" =~ ^[[:xdigit:]]{64}$ ]] || { echo "Invalid nghttp2 checksum." >&2; exit 1; }
[[ -n "$SDK_ROOT" ]] || { echo "ORBIS_SDK_BUNDLE is required." >&2; exit 2; }
SDK_ROOT="$(realpath -e "$SDK_ROOT")"
for path in "$SDK_ROOT/toolchain/orbis-sdk.cmake" "$SDK_ROOT/sdk/lib/crt1.o" "$SDK_ROOT/orbis-compat/cmake/orbis-tls.ld" "$SDK_ROOT/orbis-compat/build/liborbis-compat.a"; do
  [[ -e "$path" ]] || { echo "Missing SDK component: $path" >&2; exit 1; }
done
for tool in curl sha512sum sha256sum tar cmake ninja clang llvm-ar llvm-ranlib llvm-nm readelf pkg-config; do
  command -v "$tool" >/dev/null || { echo "Missing host tool: $tool" >&2; exit 2; }
done
DEPS_PREFIX="$(mkdir -p "$DEPS_PREFIX" && realpath -e "$DEPS_PREFIX")"
[[ "$DEPS_PREFIX" != "$SDK_ROOT" && "$DEPS_PREFIX" != "$SDK_ROOT/"* ]] || { echo "Orbis prefix must be separate from SDK." >&2; exit 1; }
export ORBIS_DEPS_PREFIX="$DEPS_PREFIX"
bash "$PROJECT_ROOT/toolchain/scripts/prepare-orbis-deps.sh"
PKG_CONFIG_WRAPPER="$DEPS_PREFIX/bin/orbis-pkg-config"
[[ -x "$PKG_CONFIG_WRAPPER" ]] || { echo "Orbis pkg-config wrapper is missing." >&2; exit 1; }
unset PKG_CONFIG_PATH PKG_CONFIG_SYSROOT_DIR
export PKG_CONFIG="$PKG_CONFIG_WRAPPER" PKG_CONFIG_LIBDIR="$DEPS_PREFIX/lib/pkgconfig"
SOURCE_CACHE="$PROJECT_ROOT/build/sources"; SOURCE_ARCHIVE="$SOURCE_CACHE/$ARCHIVE"
BUILD_ROOT="$DEPS_PREFIX/work/nghttp2-$VERSION-$HOST_TOOLCHAIN_ID-${SHA512:0:12}"
SOURCE_DIR="$BUILD_ROOT/source"; CMAKE_BUILD_DIR="$BUILD_ROOT/cmake"; SMOKE_DIR="$BUILD_ROOT/smoke"
LOG_DIR="$DEPS_PREFIX/logs"
mkdir -p "$SOURCE_CACHE" "$BUILD_ROOT" "$LOG_DIR"
verify_archive() {
  [[ "$(sha512sum "$1" | awk '{print $1}')" == "$SHA512" ]] || { echo "nghttp2 SHA-512 mismatch." >&2; return 1; }
  [[ "$(sha256sum "$1" | awk '{print $1}')" == "$SHA256" ]] || { echo "nghttp2 SHA-256 mismatch." >&2; return 1; }
}
if [[ -f "$SOURCE_ARCHIVE" ]]; then
  verify_archive "$SOURCE_ARCHIVE"
else
  TEMP_ARCHIVE="$SOURCE_ARCHIVE.part"
  curl --fail --location --retry 2 --connect-timeout 15 --max-time 180 "$URL" --output "$TEMP_ARCHIVE"
  verify_archive "$TEMP_ARCHIVE" || { rm -f "$TEMP_ARCHIVE"; exit 1; }
  mv "$TEMP_ARCHIVE" "$SOURCE_ARCHIVE"
fi
SOURCE_MARKER="$SOURCE_DIR/.source-inputs.txt"
EXPECTED_SOURCE_MARKER="archive_sha512=$SHA512
archive_sha256=$SHA256"
if [[ -d "$SOURCE_DIR" ]]; then
  [[ -f "$SOURCE_MARKER" && "$(cat "$SOURCE_MARKER")" == "$EXPECTED_SOURCE_MARKER" ]] || {
    echo "Existing nghttp2 sources do not match locked archive." >&2; exit 1;
  }
else
  TEMP_SOURCE="$SOURCE_DIR.part.$$"
  trap 'if [[ -n "${TEMP_SOURCE:-}" && -d "$TEMP_SOURCE" ]]; then rm -rf "$TEMP_SOURCE"; fi' EXIT
  mkdir -p "$TEMP_SOURCE"
  tar -xf "$SOURCE_ARCHIVE" --strip-components=1 -C "$TEMP_SOURCE"
  [[ -s "$TEMP_SOURCE/CMakeLists.txt" && -s "$TEMP_SOURCE/lib/includes/nghttp2/nghttp2.h" ]] || {
    echo "Incomplete nghttp2 source archive." >&2; exit 1;
  }
  printf '%s\n' "$EXPECTED_SOURCE_MARKER" > "$TEMP_SOURCE/.source-inputs.txt"
  mv "$TEMP_SOURCE" "$SOURCE_DIR"; TEMP_SOURCE=""; trap - EXIT
fi
BUILD_INPUTS="archive_sha512=$SHA512
archive_sha256=$SHA256
sdk=$SDK_ROOT
prefix=$DEPS_PREFIX
toolchain=$HOST_TOOLCHAIN_ID
cmake=$(cmake --version | head -1)
cmake_policy_version_minimum=3.5
ninja=$(ninja --version)
clang=$(clang --version | head -1)
options=ENABLE_DEBUG=OFF,ENABLE_FAILMALLOC=OFF,ENABLE_LIB_ONLY=ON,ENABLE_STATIC_LIB=ON,ENABLE_SHARED_LIB=OFF"
BUILD_INPUTS_FILE="$BUILD_ROOT/build-inputs.txt"
if [[ -f "$BUILD_INPUTS_FILE" ]]; then
  [[ "$(cat "$BUILD_INPUTS_FILE")" == "$BUILD_INPUTS" ]] || { echo "nghttp2 build inputs changed; refusing stale cache." >&2; exit 1; }
else
  printf '%s' "$BUILD_INPUTS" > "$BUILD_INPUTS_FILE"
fi
JOBS="${JOBS:-$(nproc)}"
[[ "$JOBS" =~ ^[1-9][0-9]*$ ]] || { echo "Invalid JOBS value." >&2; exit 2; }
if [[ -f "$CMAKE_BUILD_DIR/CMakeCache.txt" ]]; then
  grep -Fxq "CMAKE_HOME_DIRECTORY:INTERNAL=$SOURCE_DIR" "$CMAKE_BUILD_DIR/CMakeCache.txt" &&
    grep -Fxq "CMAKE_TOOLCHAIN_FILE:UNINITIALIZED=$PROJECT_ROOT/toolchain/cmake/orbis-sdk-base.cmake" "$CMAKE_BUILD_DIR/CMakeCache.txt" &&
    grep -Fxq "ORBIS_DEPS_PREFIX:PATH=$DEPS_PREFIX" "$CMAKE_BUILD_DIR/CMakeCache.txt" || {
      echo "nghttp2 CMake cache does not match locked inputs." >&2; exit 1;
    }
elif [[ -d "$CMAKE_BUILD_DIR" && -n "$(find "$CMAKE_BUILD_DIR" -mindepth 1 -maxdepth 1 -print -quit)" ]]; then
  echo "nghttp2 CMake build directory is non-empty without a cache." >&2; exit 1
fi

echo "=== Configure nghttp2 $VERSION for Orbis ==="
cmake -S "$SOURCE_DIR" -B "$CMAKE_BUILD_DIR" -G Ninja \
  -DCMAKE_TOOLCHAIN_FILE="$PROJECT_ROOT/toolchain/cmake/orbis-sdk-base.cmake" \
  -DORBIS_SDK_BUNDLE_ROOT="$SDK_ROOT" \
  -DORBIS_DEPS_PREFIX="$DEPS_PREFIX" \
  -DCMAKE_BUILD_TYPE=Release \
  -DCMAKE_POLICY_VERSION_MINIMUM=3.5 \
  -DCMAKE_INSTALL_PREFIX="$DEPS_PREFIX" \
  -DCMAKE_INSTALL_LIBDIR=lib \
  -DENABLE_DEBUG=OFF \
  -DENABLE_FAILMALLOC=OFF \
  -DENABLE_LIB_ONLY=ON \
  -DENABLE_STATIC_LIB=ON \
  -DENABLE_SHARED_LIB=OFF \
  -DENABLE_APP=OFF \
  -DENABLE_HPACK_TOOLS=OFF \
  -DENABLE_EXAMPLES=OFF \
  -DENABLE_PYTHON_BINDINGS=OFF \
  -DENABLE_ASIO_LIB=OFF \
  -DENABLE_HTTP3=OFF \
  -DWITH_LIBXML2=OFF \
  -DWITH_JEMALLOC=OFF \
  2>&1 | tee "$LOG_DIR/nghttp2-configure.log"

for expected in \
  "ENABLE_DEBUG:BOOL=OFF" "ENABLE_FAILMALLOC:BOOL=OFF" \
  "ENABLE_LIB_ONLY:BOOL=ON" "ENABLE_STATIC_LIB:BOOL=ON" \
  "ENABLE_SHARED_LIB:BOOL=OFF" "ENABLE_APP:BOOL=OFF" \
  "ENABLE_HPACK_TOOLS:BOOL=OFF" "ENABLE_EXAMPLES:BOOL=OFF" \
  "ENABLE_PYTHON_BINDINGS:BOOL=OFF" "ENABLE_ASIO_LIB:BOOL=OFF" \
  "ENABLE_HTTP3:BOOL=OFF" "WITH_LIBXML2:BOOL=OFF" \
  "WITH_JEMALLOC:BOOL=OFF" "CMAKE_INSTALL_PREFIX:PATH=$DEPS_PREFIX"; do
  grep -Fxq "$expected" "$CMAKE_BUILD_DIR/CMakeCache.txt" || {
    echo "Unexpected or missing nghttp2 CMake option: $expected" >&2; exit 1;
  }
done
echo "=== Build static nghttp2 library ==="
cmake --build "$CMAKE_BUILD_DIR" --parallel "$JOBS" --verbose 2>&1 | tee "$LOG_DIR/nghttp2-build.log"
BUILT_LIBRARY="$CMAKE_BUILD_DIR/lib/libnghttp2.a"
[[ -s "$BUILT_LIBRARY" ]] || { echo "libnghttp2.a missing after build." >&2; exit 1; }
if llvm-ar t "$BUILT_LIBRARY" | grep -E 'liborbis-compat|crt1' >/dev/null; then
  echo "libnghttp2.a contains SDK objects that must not be embedded." >&2; exit 1
fi
echo "=== Install nghttp2 into Orbis prefix ==="
cmake --install "$CMAKE_BUILD_DIR" 2>&1 | tee "$LOG_DIR/nghttp2-install.log"
INSTALLED_LIBRARY="$DEPS_PREFIX/lib/libnghttp2.a"
for artifact in "$INSTALLED_LIBRARY" "$DEPS_PREFIX/include/nghttp2/nghttp2.h" "$DEPS_PREFIX/lib/pkgconfig/libnghttp2.pc"; do
  [[ -s "$artifact" ]] || { echo "Missing nghttp2 artifact: $artifact" >&2; exit 1; }
done
[[ ! -e "$DEPS_PREFIX/lib/libnghttp2.so" ]] || { echo "Shared nghttp2 library was installed." >&2; exit 1; }
[[ "$("$PKG_CONFIG" --modversion libnghttp2)" == "$VERSION" ]] || { echo "Incorrect nghttp2 pkg-config version." >&2; exit 1; }
[[ "$(realpath -e "$("$PKG_CONFIG" --variable=prefix libnghttp2)")" == "$DEPS_PREFIX" ]] || {
  echo "Incorrect nghttp2 pkg-config prefix." >&2; exit 1;
}
STATIC_LIBS="$("$PKG_CONFIG" --static --libs libnghttp2)"
[[ " $STATIC_LIBS " == *" -lnghttp2 "* ]] || { echo "libnghttp2.pc does not expose the static library." >&2; exit 1; }
for symbol in nghttp2_hd_deflate_new nghttp2_hd_deflate_del nghttp2_session_client_new nghttp2_session_del; do
  llvm-nm -g --defined-only "$INSTALLED_LIBRARY" | grep -E "[[:space:]]$symbol$" >/dev/null || {
    echo "Missing public nghttp2 symbol: $symbol" >&2; exit 1;
  }
done
if llvm-ar t "$INSTALLED_LIBRARY" | grep -E 'liborbis-compat|crt1' >/dev/null; then
  echo "Installed libnghttp2.a contains SDK objects." >&2; exit 1
fi
if [[ -f "$SMOKE_DIR/CMakeCache.txt" ]]; then
  grep -Fxq "CMAKE_HOME_DIRECTORY:INTERNAL=$PROJECT_ROOT/toolchain/tests/nghttp2-orbis-smoke" "$SMOKE_DIR/CMakeCache.txt" &&
    grep -Fxq "CMAKE_TOOLCHAIN_FILE:UNINITIALIZED=$PROJECT_ROOT/toolchain/cmake/orbis-sdk-base.cmake" "$SMOKE_DIR/CMakeCache.txt" &&
    grep -Fxq "ORBIS_DEPS_PREFIX:PATH=$DEPS_PREFIX" "$SMOKE_DIR/CMakeCache.txt" || {
      echo "nghttp2 smoke cache is incompatible." >&2; exit 1;
    }
elif [[ -d "$SMOKE_DIR" && -n "$(find "$SMOKE_DIR" -mindepth 1 -maxdepth 1 -print -quit)" ]]; then
  echo "nghttp2 smoke directory is non-empty without a CMake cache." >&2; exit 1
fi
echo "=== Configure and build Orbis ELF smoke test ==="
cmake -S "$PROJECT_ROOT/toolchain/tests/nghttp2-orbis-smoke" -B "$SMOKE_DIR" -G Ninja \
  -DCMAKE_TOOLCHAIN_FILE="$PROJECT_ROOT/toolchain/cmake/orbis-sdk-base.cmake" \
  -DORBIS_SDK_BUNDLE_ROOT="$SDK_ROOT" -DORBIS_DEPS_PREFIX="$DEPS_PREFIX" \
  2>&1 | tee "$LOG_DIR/nghttp2-smoke-configure.log"
cmake --build "$SMOKE_DIR" --parallel "$JOBS" --verbose 2>&1 | tee "$LOG_DIR/nghttp2-smoke-build.log"
SMOKE_BINARY="$SMOKE_DIR/nghttp2-orbis-smoke"
readelf -h "$SMOKE_BINARY" | grep -E 'Machine:[[:space:]]+Advanced Micro Devices X86-64' >/dev/null
readelf -d "$SMOKE_BINARY" | grep -F '[libkernel.so]' >/dev/null
for symbol in nghttp2_hd_deflate_new nghttp2_hd_deflate_del; do
  llvm-nm "$SMOKE_BINARY" | grep -E "[[:space:]]T $symbol$" >/dev/null || {
    echo "nghttp2 symbol missing from smoke ELF: $symbol" >&2; exit 1;
  }
done
{
  echo "Version: $VERSION"
  echo "URL: $URL"
  echo "SHA-512 archive: $SHA512"
  echo "SHA-256 archive: $SHA256"
  echo "Library: $INSTALLED_LIBRARY"
  echo "Size: $(stat -c %s "$INSTALLED_LIBRARY") bytes"
  echo "Library SHA-256: $(sha256sum "$INSTALLED_LIBRARY" | awk '{print $1}')"
  echo "Headers: $DEPS_PREFIX/include/nghttp2/nghttp2.h"
  echo "Static pkg-config: $STATIC_LIBS"
  echo "Target: x86_64-pc-freebsd12-elf / Orbis"
  echo "Smoke ELF: $SMOKE_BINARY"
  echo "Build: SUCCESS"
  echo "PS4 execution: NOT TESTED"
} | tee "$LOG_DIR/nghttp2-summary.txt"
