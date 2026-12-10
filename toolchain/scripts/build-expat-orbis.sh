#!/usr/bin/env bash
set -Eeuo pipefail
SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
PROJECT_ROOT="$(cd -- "$SCRIPT_DIR/../.." && pwd -P)"
source "$SCRIPT_DIR/host-tools-env.sh"
LOCK_FILE="$PROJECT_ROOT/toolchain/expat-2.4.9.lock"
SDK_ROOT="${ORBIS_SDK_BUNDLE:-}"
DEPS_PREFIX="${ORBIS_DEPS_PREFIX:-$PROJECT_ROOT/build/deps-orbis}"
lock_value() { awk -F= -v key="$1" '$1 == key {n++; v=substr($0,index($0,"=")+1)} END {if(n!=1 || v=="") exit 1; print v}' "$LOCK_FILE"; }
for key in version archive url sha512; do lock_value "$key" >/dev/null || { echo "Invalid Expat lock: $key" >&2; exit 1; }; done
VERSION="$(lock_value version)"; ARCHIVE="$(lock_value archive)"; URL="$(lock_value url)"; SHA512="$(lock_value sha512)"
[[ "$VERSION" == 2.4.9 && "$ARCHIVE" == "expat-$VERSION.tar.xz" && "$URL" == "https://mirrors.kodi.tv/build-deps/sources/$ARCHIVE" && "$SHA512" =~ ^[[:xdigit:]]{128}$ ]] || { echo "Invalid Expat source lock." >&2; exit 1; }
[[ -n "$SDK_ROOT" ]] || { echo "ORBIS_SDK_BUNDLE is required." >&2; exit 2; }
SDK_ROOT="$(realpath -e "$SDK_ROOT")"
for path in "$SDK_ROOT/toolchain/orbis-sdk.cmake" "$SDK_ROOT/sdk/include" "$SDK_ROOT/sdk/lib"; do [[ -e "$path" ]] || { echo "Missing SDK component: $path" >&2; exit 1; }; done
for tool in curl sha512sum tar cmake ninja clang llvm-nm readelf; do command -v "$tool" >/dev/null || { echo "Missing tool: $tool" >&2; exit 2; }; done
DEPS_PREFIX="$(mkdir -p "$DEPS_PREFIX" && realpath -e "$DEPS_PREFIX")"
[[ "$DEPS_PREFIX" != "$SDK_ROOT" && "$DEPS_PREFIX" != "$SDK_ROOT/"* ]] || { echo "Dependency prefix must be outside SDK." >&2; exit 1; }
export ORBIS_DEPS_PREFIX="$DEPS_PREFIX"
bash "$PROJECT_ROOT/toolchain/scripts/prepare-orbis-deps.sh"
PKG_CONFIG_WRAPPER="$DEPS_PREFIX/bin/orbis-pkg-config"
[[ -x "$PKG_CONFIG_WRAPPER" ]] || { echo "Missing Orbis pkg-config wrapper." >&2; exit 1; }
SOURCE_CACHE="$PROJECT_ROOT/build/sources"; SOURCE_ARCHIVE="$SOURCE_CACHE/$ARCHIVE"; SOURCE_DIR="$SOURCE_CACHE/expat-$VERSION"
BUILD_ROOT="$DEPS_PREFIX/work/expat-orbis-$HOST_TOOLCHAIN_ID-${SHA512:0:12}-entropy-verified"
BUILD_DIR="$BUILD_ROOT/build"; SMOKE_DIR="$BUILD_ROOT/smoke-static-expat"; LOG_DIR="$DEPS_PREFIX/logs"
mkdir -p "$SOURCE_CACHE" "$BUILD_ROOT" "$LOG_DIR"
if [[ -f "$SOURCE_ARCHIVE" ]]; then
  [[ "$(sha512sum "$SOURCE_ARCHIVE" | awk '{print $1}')" == "$SHA512" ]] || { echo "Cached Expat archive SHA-512 mismatch." >&2; exit 1; }
else
  TEMP_ARCHIVE="$SOURCE_ARCHIVE.part"
  curl --fail --location --retry 2 --connect-timeout 15 --max-time 180 "$URL" --output "$TEMP_ARCHIVE"
  [[ "$(sha512sum "$TEMP_ARCHIVE" | awk '{print $1}')" == "$SHA512" ]] || { rm -f "$TEMP_ARCHIVE"; echo "Downloaded Expat SHA-512 mismatch." >&2; exit 1; }
  mv "$TEMP_ARCHIVE" "$SOURCE_ARCHIVE"
fi
if [[ -d "$SOURCE_DIR" ]]; then
  [[ -f "$SOURCE_DIR/.source-sha512" && "$(cat "$SOURCE_DIR/.source-sha512")" == "$SHA512" ]] || { echo "Unverified existing Expat source." >&2; exit 1; }
else
  TEMP_SOURCE="$SOURCE_DIR.part.$$"; mkdir -p "$TEMP_SOURCE"
  tar -xf "$SOURCE_ARCHIVE" --strip-components=1 -C "$TEMP_SOURCE"
  [[ -f "$TEMP_SOURCE/CMakeLists.txt" && -f "$TEMP_SOURCE/lib/expat.h" && -f "$TEMP_SOURCE/lib/expat_external.h" ]] || { echo "Incomplete Expat source archive." >&2; exit 1; }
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
options=EXPAT_BUILD_TOOLS=OFF,EXPAT_BUILD_EXAMPLES=OFF,EXPAT_BUILD_TESTS=OFF,EXPAT_SHARED_LIBS=OFF,EXPAT_BUILD_DOCS=OFF,EXPAT_BUILD_PKGCONFIG=ON,EXPAT_DEV_URANDOM=ON"
BUILD_ID_FILE="$BUILD_ROOT/build-inputs.txt"
if [[ -f "$BUILD_DIR/CMakeCache.txt" ]]; then
  [[ -f "$BUILD_ID_FILE" && "$(cat "$BUILD_ID_FILE")" == "$EXPECTED_BUILD_ID" ]] || { echo "Expat cache inputs differ; refusing to delete cache." >&2; exit 1; }
elif [[ -d "$BUILD_DIR" && -n "$(find "$BUILD_DIR" -mindepth 1 -maxdepth 1 -print -quit)" ]]; then
  echo "Non-empty Expat build directory without a valid cache." >&2; exit 1
fi
JOBS="${JOBS:-$(nproc)}"; [[ "$JOBS" =~ ^[1-9][0-9]*$ ]] || { echo "JOBS must be positive." >&2; exit 2; }
echo "=== Configure Expat $VERSION for Orbis ==="
cmake -S "$SOURCE_DIR" -B "$BUILD_DIR" -G Ninja \
  -DCMAKE_TOOLCHAIN_FILE="$PROJECT_ROOT/toolchain/cmake/orbis-sdk-base.cmake" \
  -DORBIS_SDK_BUNDLE_ROOT="$SDK_ROOT" -DORBIS_DEPS_PREFIX="$DEPS_PREFIX" \
  -DCMAKE_INSTALL_PREFIX="$DEPS_PREFIX" -DCMAKE_INSTALL_LIBDIR=lib -DCMAKE_INSTALL_INCLUDEDIR=include \
  -DCMAKE_POLICY_VERSION_MINIMUM=3.5 \
  -DEXPAT_BUILD_TOOLS=OFF -DEXPAT_BUILD_EXAMPLES=OFF -DEXPAT_BUILD_TESTS=OFF \
  -DEXPAT_SHARED_LIBS=OFF -DEXPAT_BUILD_DOCS=OFF -DEXPAT_BUILD_PKGCONFIG=ON \
  -DEXPAT_DEV_URANDOM:BOOL=ON \
  2>&1 | tee "$LOG_DIR/expat-configure.log"
grep -Eq "^EXPAT_DEV_URANDOM:[^=]+=ON$" "$BUILD_DIR/CMakeCache.txt" || { echo "Secure /dev/urandom entropy source is not enabled." >&2; exit 1; }
grep -Fxq "#define XML_DEV_URANDOM" "$BUILD_DIR/expat_config.h" || { echo "Expat config does not enable XML_DEV_URANDOM." >&2; exit 1; }
printf '%s\n' "$EXPECTED_BUILD_ID" > "$BUILD_ID_FILE"
cmake --build "$BUILD_DIR" --target expat --parallel "$JOBS" --verbose 2>&1 | tee "$LOG_DIR/expat-build.log"
cmake --install "$BUILD_DIR" 2>&1 | tee "$LOG_DIR/expat-install.log"
LIBRARY="$DEPS_PREFIX/lib/libexpat.a"
for artifact in "$LIBRARY" "$DEPS_PREFIX/include/expat.h" "$DEPS_PREFIX/include/expat_external.h" "$DEPS_PREFIX/lib/pkgconfig/expat.pc"; do
  [[ -s "$artifact" ]] || { echo "Missing Expat artifact: $artifact" >&2; exit 1; }
done
if compgen -G "$DEPS_PREFIX/lib/libexpat.so*" >/dev/null; then echo "Unexpected shared Expat library." >&2; exit 1; fi
[[ ! -e "$DEPS_PREFIX/bin/xmlwf" ]] || { echo "Unexpected host Expat tool installed." >&2; exit 1; }
[[ "$("$PKG_CONFIG_WRAPPER" --modversion expat)" == "$VERSION" ]] || { echo "Expat pkg-config version mismatch." >&2; exit 1; }
[[ "$(realpath -e "$("$PKG_CONFIG_WRAPPER" --variable=prefix expat)")" == "$DEPS_PREFIX" ]] || { echo "Expat pkg-config prefix escapes target prefix." >&2; exit 1; }
"$PKG_CONFIG_WRAPPER" --exists expat
llvm-nm -g --defined-only "$LIBRARY" | grep -E '[[:space:]](XML_ParserCreate|XML_Parse|XML_ParserFree)$' >/dev/null
if [[ -f "$SMOKE_DIR/CMakeCache.txt" ]]; then
  grep -Fxq "CMAKE_HOME_DIRECTORY:INTERNAL=$PROJECT_ROOT/toolchain/tests/expat-orbis-smoke" "$SMOKE_DIR/CMakeCache.txt" &&
  grep -Eq "^CMAKE_TOOLCHAIN_FILE:[^=]+=$PROJECT_ROOT/toolchain/cmake/orbis-sdk-base.cmake$" "$SMOKE_DIR/CMakeCache.txt" &&
  grep -Eq "^ORBIS_DEPS_PREFIX:[^=]+=$DEPS_PREFIX$" "$SMOKE_DIR/CMakeCache.txt" || { echo "Expat smoke cache inputs differ." >&2; exit 1; }
elif [[ -d "$SMOKE_DIR" && -n "$(find "$SMOKE_DIR" -mindepth 1 -maxdepth 1 -print -quit)" ]]; then
  echo "Non-empty Expat smoke directory without CMake cache." >&2; exit 1
fi
cmake -S "$PROJECT_ROOT/toolchain/tests/expat-orbis-smoke" -B "$SMOKE_DIR" -G Ninja \
  -DCMAKE_TOOLCHAIN_FILE="$PROJECT_ROOT/toolchain/cmake/orbis-sdk-base.cmake" \
  -DORBIS_SDK_BUNDLE_ROOT="$SDK_ROOT" -DORBIS_DEPS_PREFIX="$DEPS_PREFIX" -DEXPAT_USE_STATIC_LIBS=ON \
  2>&1 | tee "$LOG_DIR/expat-smoke-configure.log"
EXPAT_INCLUDE_PATH="$(sed -n 's/^EXPAT_INCLUDE_DIR:PATH=//p' "$SMOKE_DIR/CMakeCache.txt")"
EXPAT_LIBRARY_PATH="$(sed -n 's/^EXPAT_LIBRARY_RELEASE:FILEPATH=//p' "$SMOKE_DIR/CMakeCache.txt")"
[[ -n "$EXPAT_INCLUDE_PATH" && -n "$EXPAT_LIBRARY_PATH" && "$(realpath -e "$EXPAT_INCLUDE_PATH")" == "$DEPS_PREFIX/include" && "$(realpath -e "$EXPAT_LIBRARY_PATH")" == "$LIBRARY" ]] || {
  echo "FindEXPAT resolved paths outside target prefix: include=$EXPAT_INCLUDE_PATH library=$EXPAT_LIBRARY_PATH" >&2; exit 1;
}
cmake --build "$SMOKE_DIR" --parallel "$JOBS" --verbose 2>&1 | tee "$LOG_DIR/expat-smoke-build.log"
SMOKE_BINARY="$SMOKE_DIR/expat-orbis-smoke"
readelf -h "$SMOKE_BINARY" | grep -E 'Type:.*DYN.*Position-Independent Executable file' >/dev/null
readelf -d "$SMOKE_BINARY" | grep -F '[libkernel.so]' >/dev/null
llvm-nm "$SMOKE_BINARY" | grep -E '[[:space:]][tT] (XML_ParserCreate|XML_Parse|XML_ParserFree)$' >/dev/null
{
  echo "Expat version: $VERSION"; echo "Archive SHA-512: $SHA512"; echo "Library: $LIBRARY"
  echo "Library size: $(stat -c %s "$LIBRARY") bytes"; echo "Library SHA-256: $(sha256sum "$LIBRARY" | awk '{print $1}')"
  echo "Headers: $DEPS_PREFIX/include/expat.h, $DEPS_PREFIX/include/expat_external.h"
  echo "pkg-config: $DEPS_PREFIX/lib/pkgconfig/expat.pc"; echo "FindEXPAT include: $EXPAT_INCLUDE_PATH"
  echo "FindEXPAT library: $EXPAT_LIBRARY_PATH"; echo "Smoke ELF: $SMOKE_BINARY"
  echo "Compiler: $CLANG_VERSION"; echo "Build: SUCCESS"; echo "PS4 execution: NOT TESTED"
} | tee "$LOG_DIR/expat-summary.txt"
