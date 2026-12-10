#!/usr/bin/env bash
set -Eeuo pipefail
SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
PROJECT_ROOT="$(cd -- "$SCRIPT_DIR/../.." && pwd -P)"
source "$SCRIPT_DIR/host-tools-env.sh"
LOCK_FILE="$PROJECT_ROOT/toolchain/zlib-1.3.lock"
SDK_ROOT="${ORBIS_SDK_BUNDLE:-}"
DEPS_PREFIX="${ORBIS_DEPS_PREFIX:-$PROJECT_ROOT/build/deps-orbis}"
lock_value() {
  awk -F= -v key="$1" '$1 == key {n++; v=substr($0,index($0,"=")+1)} END {if(n!=1 || v=="") exit 1; print v}' "$LOCK_FILE"
}
for key in version archive url sha512; do lock_value "$key" >/dev/null || { echo "Invalid zlib lock: $key" >&2; exit 1; }; done
VERSION="$(lock_value version)"; ARCHIVE="$(lock_value archive)"; URL="$(lock_value url)"; SHA512="$(lock_value sha512)"
[[ "$VERSION" == 1.3 && "$ARCHIVE" == "zlib-$VERSION.tar.xz" && "$URL" == "https://mirrors.kodi.tv/build-deps/sources/$ARCHIVE" && "$SHA512" =~ ^[[:xdigit:]]{128}$ ]] || { echo "Invalid zlib source lock." >&2; exit 1; }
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

SOURCE_CACHE="$PROJECT_ROOT/build/sources"; SOURCE_ARCHIVE="$SOURCE_CACHE/$ARCHIVE"; SOURCE_DIR="$SOURCE_CACHE/zlib-$VERSION"
PATCH_FILES=(
  "$PROJECT_ROOT/toolchain/patches/zlib/0001-disable-example-programs.patch"
  "$PROJECT_ROOT/toolchain/patches/zlib/0002-install-static-library-only.patch"
  "$PROJECT_ROOT/toolchain/patches/zlib/0003-name-static-library-libz.patch"
)
PATCH_SHA256="$(cat "${PATCH_FILES[@]}" | sha256sum | awk '{print $1}')"; PATCH_ID="${PATCH_SHA256:0:12}"
BUILD_ROOT="$DEPS_PREFIX/work/zlib-orbis-$HOST_TOOLCHAIN_ID-$PATCH_ID"; BUILD_DIR="$BUILD_ROOT/build"; SMOKE_DIR="$BUILD_ROOT/smoke-static-libz"; LOG_DIR="$DEPS_PREFIX/logs"
mkdir -p "$SOURCE_CACHE" "$BUILD_ROOT" "$LOG_DIR"
if [[ -f "$SOURCE_ARCHIVE" ]]; then
  [[ "$(sha512sum "$SOURCE_ARCHIVE" | awk '{print $1}')" == "$SHA512" ]] || { echo "Cached zlib archive SHA-512 mismatch." >&2; exit 1; }
else
  TEMP_ARCHIVE="$SOURCE_ARCHIVE.part"
  curl --fail --location --retry 2 --connect-timeout 15 --max-time 180 "$URL" --output "$TEMP_ARCHIVE"
  [[ "$(sha512sum "$TEMP_ARCHIVE" | awk '{print $1}')" == "$SHA512" ]] || { rm -f "$TEMP_ARCHIVE"; echo "Downloaded zlib SHA-512 mismatch." >&2; exit 1; }
  mv "$TEMP_ARCHIVE" "$SOURCE_ARCHIVE"
fi
if [[ -d "$SOURCE_DIR" ]]; then
  [[ -f "$SOURCE_DIR/.source-sha512" && "$(cat "$SOURCE_DIR/.source-sha512")" == "$SHA512" ]] || { echo "Unverified existing zlib source: $SOURCE_DIR" >&2; exit 1; }
else
  TEMP_SOURCE="$SOURCE_DIR.part.$$"; mkdir -p "$TEMP_SOURCE"; tar -xf "$SOURCE_ARCHIVE" --strip-components=1 -C "$TEMP_SOURCE"
  [[ -f "$TEMP_SOURCE/CMakeLists.txt" && -f "$TEMP_SOURCE/zlib.h" && -f "$TEMP_SOURCE/zconf.h.cmakein" ]] || { echo "Incomplete zlib source archive." >&2; exit 1; }
  echo "$SHA512" > "$TEMP_SOURCE/.source-sha512"; mv "$TEMP_SOURCE" "$SOURCE_DIR"
fi
PATCH_MARKER="$SOURCE_DIR/.project-patch-sha256"
if [[ -f "$PATCH_MARKER" ]]; then
  [[ "$(cat "$PATCH_MARKER")" == "$PATCH_SHA256" ]] || { echo "zlib patch digest mismatch." >&2; exit 1; }
  for ((i=${#PATCH_FILES[@]}-1; i>=0; i--)); do
    patch_file="${PATCH_FILES[$i]}"
    git -C "$PROJECT_ROOT" apply --reverse --check --directory="build/sources/zlib-$VERSION" "$patch_file"
  done
else
  for patch_file in "${PATCH_FILES[@]}"; do
    git -C "$PROJECT_ROOT" apply --check --directory="build/sources/zlib-$VERSION" "$patch_file"
    git -C "$PROJECT_ROOT" apply --directory="build/sources/zlib-$VERSION" "$patch_file"
  done
  echo "$PATCH_SHA256" > "$PATCH_MARKER"
fi

CC="$(command -v clang)"; CLANG_VERSION="$("$CC" --version | awk 'NR==1 {print; exit}')"
EXPECTED_BUILD_ID="source=$SOURCE_DIR
sha512=$SHA512
patch_sha256=$PATCH_SHA256
sdk=$SDK_ROOT
prefix=$DEPS_PREFIX
toolchain=$HOST_TOOLCHAIN_ID
compiler=$CC
compiler_version=$CLANG_VERSION
cmake=$(cmake --version | head -n 1)
ninja=$(ninja --version)
options=ENABLE_TESTS=OFF,INSTALL_PKGCONFIG_DIR=$DEPS_PREFIX/lib/pkgconfig,static-only-install"
BUILD_ID_FILE="$BUILD_ROOT/build-inputs.txt"
if [[ -f "$BUILD_DIR/CMakeCache.txt" ]]; then
  [[ -f "$BUILD_ID_FILE" && "$(cat "$BUILD_ID_FILE")" == "$EXPECTED_BUILD_ID" ]] || { echo "zlib cache inputs differ; refusing to delete $BUILD_DIR" >&2; exit 1; }
elif [[ -d "$BUILD_DIR" && -n "$(find "$BUILD_DIR" -mindepth 1 -maxdepth 1 -print -quit)" ]]; then
  echo "Non-empty zlib build directory without a valid cache: $BUILD_DIR" >&2; exit 1
fi
JOBS="${JOBS:-$(nproc)}"; [[ "$JOBS" =~ ^[1-9][0-9]*$ ]] || { echo "JOBS must be positive." >&2; exit 2; }

echo "=== Configure zlib $VERSION for Orbis ==="
cmake -S "$SOURCE_DIR" -B "$BUILD_DIR" -G Ninja \
  -DCMAKE_TOOLCHAIN_FILE="$PROJECT_ROOT/toolchain/cmake/orbis-sdk-base.cmake" \
  -DORBIS_SDK_BUNDLE_ROOT="$SDK_ROOT" -DORBIS_DEPS_PREFIX="$DEPS_PREFIX" \
  -DCMAKE_INSTALL_PREFIX="$DEPS_PREFIX" -DINSTALL_PKGCONFIG_DIR="$DEPS_PREFIX/lib/pkgconfig" -DENABLE_TESTS=OFF \
  2>&1 | tee "$LOG_DIR/zlib-configure.log"
echo "$EXPECTED_BUILD_ID" > "$BUILD_ID_FILE"
echo "=== Build static zlib ==="
cmake --build "$BUILD_DIR" --target zlibstatic --parallel "$JOBS" --verbose 2>&1 | tee "$LOG_DIR/zlib-build.log"
cmake --install "$BUILD_DIR" 2>&1 | tee "$LOG_DIR/zlib-install.log"

LIBRARY="$DEPS_PREFIX/lib/libz.a"
for artifact in "$LIBRARY" "$DEPS_PREFIX/include/zlib.h" "$DEPS_PREFIX/include/zconf.h" "$DEPS_PREFIX/lib/pkgconfig/zlib.pc"; do [[ -s "$artifact" ]] || { echo "Missing zlib artifact: $artifact" >&2; exit 1; }; done
[[ ! -e "$DEPS_PREFIX/lib/libz.so" ]] || { echo "Unexpected shared zlib library." >&2; exit 1; }
[[ "$(realpath -e "$("$PKG_CONFIG_WRAPPER" --variable=prefix zlib)")" == "$DEPS_PREFIX" ]] || { echo "zlib.pc escapes target prefix." >&2; exit 1; }
"$PKG_CONFIG_WRAPPER" --exists zlib
llvm-nm -g --defined-only "$LIBRARY" | grep -E '[[:space:]](compress2|uncompress)$' >/dev/null

if [[ -f "$SMOKE_DIR/CMakeCache.txt" ]]; then
  grep -Fxq "CMAKE_HOME_DIRECTORY:INTERNAL=$PROJECT_ROOT/toolchain/tests/zlib-orbis-smoke" "$SMOKE_DIR/CMakeCache.txt" &&
  grep -Eq "^CMAKE_TOOLCHAIN_FILE:[^=]+=$PROJECT_ROOT/toolchain/cmake/orbis-sdk-base.cmake$" "$SMOKE_DIR/CMakeCache.txt" &&
  grep -Eq "^ORBIS_DEPS_PREFIX:[^=]+=$DEPS_PREFIX$" "$SMOKE_DIR/CMakeCache.txt" || { echo "zlib smoke cache inputs differ." >&2; exit 1; }
elif [[ -d "$SMOKE_DIR" && -n "$(find "$SMOKE_DIR" -mindepth 1 -maxdepth 1 -print -quit)" ]]; then
  echo "Non-empty zlib smoke directory without CMake cache." >&2; exit 1
fi
echo "=== Configure Orbis smoke test via FindZLIB ==="
cmake -S "$PROJECT_ROOT/toolchain/tests/zlib-orbis-smoke" -B "$SMOKE_DIR" -G Ninja \
  -DCMAKE_TOOLCHAIN_FILE="$PROJECT_ROOT/toolchain/cmake/orbis-sdk-base.cmake" \
  -DORBIS_SDK_BUNDLE_ROOT="$SDK_ROOT" -DORBIS_DEPS_PREFIX="$DEPS_PREFIX" -DZLIB_USE_STATIC_LIBS=ON \
  2>&1 | tee "$LOG_DIR/zlib-smoke-configure.log"
ZLIB_INCLUDE_PATH="$(sed -n 's/^ZLIB_INCLUDE_DIR:PATH=//p' "$SMOKE_DIR/CMakeCache.txt")"
ZLIB_LIBRARY_PATH="$(sed -n 's/^ZLIB_LIBRARY_RELEASE:FILEPATH=//p' "$SMOKE_DIR/CMakeCache.txt")"
[[ -n "$ZLIB_INCLUDE_PATH" && -n "$ZLIB_LIBRARY_PATH" && "$(realpath -e "$ZLIB_INCLUDE_PATH")" == "$DEPS_PREFIX/include" && "$(realpath -e "$ZLIB_LIBRARY_PATH")" == "$LIBRARY" ]] || {
  echo "FindZLIB resolved paths outside target prefix: include=$ZLIB_INCLUDE_PATH library=$ZLIB_LIBRARY_PATH" >&2; exit 1;
}
cmake --build "$SMOKE_DIR" --parallel "$JOBS" --verbose 2>&1 | tee "$LOG_DIR/zlib-smoke-build.log"
SMOKE_BINARY="$SMOKE_DIR/zlib-orbis-smoke"
readelf -h "$SMOKE_BINARY" | grep -E 'Type:.*DYN.*Position-Independent Executable file' >/dev/null
readelf -d "$SMOKE_BINARY" | grep -F '[libkernel.so]' >/dev/null
llvm-nm -g "$SMOKE_BINARY" | grep -E '[[:space:]]T (compress2|uncompress)$' >/dev/null
{
  echo "zlib version: $VERSION"; echo "Archive SHA-512: $SHA512"; echo "Library: $LIBRARY"
  echo "Library size: $(stat -c %s "$LIBRARY") bytes"; echo "Library SHA-256: $(sha256sum "$LIBRARY" | awk '{print $1}')"
  echo "Header: $DEPS_PREFIX/include/zlib.h"; echo "pkg-config: $DEPS_PREFIX/lib/pkgconfig/zlib.pc"
  echo "FindZLIB include: $ZLIB_INCLUDE_PATH"; echo "FindZLIB library: $ZLIB_LIBRARY_PATH"; echo "Smoke ELF: $SMOKE_BINARY"
  echo "Compiler: $CLANG_VERSION"; echo "Build: SUCCESS"; echo "PS4 execution: NOT TESTED"
} | tee "$LOG_DIR/zlib-summary.txt"
