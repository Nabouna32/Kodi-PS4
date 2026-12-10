#!/usr/bin/env bash
set -Eeuo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "$0")" && pwd -P)"
PROJECT_ROOT="$(cd -- "$SCRIPT_DIR/../.." && pwd -P)"
source "$SCRIPT_DIR/host-tools-env.sh"

LOCK_FILE="$PROJECT_ROOT/toolchain/fontconfig-2.14.0.lock"
PATCH_FILE="$PROJECT_ROOT/toolchain/patches/fontconfig/0001-force-canonical-pkgconfig-dir.patch"
SDK_ROOT="$(printenv ORBIS_SDK_BUNDLE || true)"
DEPS_PREFIX="$(printenv ORBIS_DEPS_PREFIX || true)"
[[ -n "$DEPS_PREFIX" ]] || DEPS_PREFIX="$PROJECT_ROOT/build/deps-orbis"

lock_value() {
  awk -F= -v key="$1" '$1 == key {n++; v=substr($0,index($0,"=")+1)} END {if(n!=1 || v=="") exit 1; print v}' "$LOCK_FILE"
}

for key in version archive url sha512; do
  lock_value "$key" >/dev/null || { echo "Invalid Fontconfig lock: $key" >&2; exit 1; }
done
VERSION="$(lock_value version)"
ARCHIVE="$(lock_value archive)"
URL="$(lock_value url)"
SHA512="$(lock_value sha512)"
[[ "$VERSION" == 2.14.0 && "$ARCHIVE" == "fontconfig-$VERSION.tar.xz" ]] || {
  echo "Unexpected Fontconfig source lock." >&2; exit 1;
}
[[ "$URL" == "https://www.freedesktop.org/software/fontconfig/release/$ARCHIVE" ]] || {
  echo "Unexpected Fontconfig source URL." >&2; exit 1;
}
[[ "$SHA512" =~ ^[[:xdigit:]]{128}$ ]] || { echo "Invalid Fontconfig SHA-512." >&2; exit 1; }

[[ -n "$SDK_ROOT" ]] || { echo "ORBIS_SDK_BUNDLE is required." >&2; exit 2; }
SDK_ROOT="$(realpath -e -- "$SDK_ROOT")"
for path in "$SDK_ROOT/toolchain/orbis-sdk.cmake" "$SDK_ROOT/sdk/include" "$SDK_ROOT/sdk/lib"; do
  [[ -e "$path" ]] || { echo "Missing SDK component: $path" >&2; exit 1; }
done
for tool in curl sha512sum tar meson ninja clang llvm-ar llvm-strip llvm-nm readelf pkg-config cmake python3 gperf; do
  command -v "$tool" >/dev/null 2>&1 || { echo "Required tool missing: $tool" >&2; exit 2; }
done

DEPS_PREFIX="$(mkdir -p "$DEPS_PREFIX" && realpath -e "$DEPS_PREFIX")"
[[ "$DEPS_PREFIX" != "$SDK_ROOT" && "$DEPS_PREFIX" != "$SDK_ROOT/"* ]] || {
  echo "Dependency prefix must be outside OrbisSDK." >&2; exit 1;
}
export ORBIS_DEPS_PREFIX="$DEPS_PREFIX"
bash "$PROJECT_ROOT/toolchain/scripts/prepare-orbis-deps.sh"
PKG_CONFIG_WRAPPER="$DEPS_PREFIX/bin/orbis-pkg-config"
MESON_CROSS_FILE="$DEPS_PREFIX/meson/orbis.ini"
[[ -x "$PKG_CONFIG_WRAPPER" && -s "$MESON_CROSS_FILE" ]] || {
  echo "Orbis Meson cross-file or pkg-config wrapper missing." >&2; exit 1;
}
export PKG_CONFIG="$PKG_CONFIG_WRAPPER"
export PKG_CONFIG_LIBDIR="$DEPS_PREFIX/lib/pkgconfig"
unset PKG_CONFIG_PATH PKG_CONFIG_SYSROOT_DIR

"$PKG_CONFIG_WRAPPER" --exists "freetype2 >= 21.0.15" || {
  echo "Missing target prerequisite: FreeType >= 21.0.15." >&2; exit 1;
}
"$PKG_CONFIG_WRAPPER" --exists "expat >= 2.0.0" || {
  echo "Missing target prerequisite: Expat >= 2.0.0." >&2; exit 1;
}
for package in freetype2 expat; do
  PACKAGE_PREFIX="$("$PKG_CONFIG_WRAPPER" --variable=prefix "$package")"
  [[ "$(realpath -e "$PACKAGE_PREFIX")" == "$DEPS_PREFIX" ]] || {
    echo "$package pkg-config prefix escapes target prefix: $PACKAGE_PREFIX" >&2; exit 1;
  }
done

SOURCE_CACHE="$PROJECT_ROOT/build/sources"
SOURCE_ARCHIVE="$SOURCE_CACHE/$ARCHIVE"
SOURCE_DIR="$SOURCE_CACHE/fontconfig-$VERSION"
LOG_DIR="$DEPS_PREFIX/logs"
mkdir -p "$SOURCE_CACHE" "$LOG_DIR"

if [[ -f "$SOURCE_ARCHIVE" ]]; then
  [[ "$(sha512sum "$SOURCE_ARCHIVE" | awk '{print $1}')" == "$SHA512" ]] || {
    echo "Cached Fontconfig archive SHA-512 mismatch." >&2; exit 1;
  }
else
  TEMP_ARCHIVE="$SOURCE_ARCHIVE.part"
  curl --fail --location --retry 2 --connect-timeout 15 --max-time 180 "$URL" --output "$TEMP_ARCHIVE"
  if [[ "$(sha512sum "$TEMP_ARCHIVE" | awk '{print $1}')" != "$SHA512" ]]; then
    rm -f "$TEMP_ARCHIVE"
    echo "Downloaded Fontconfig SHA-512 mismatch." >&2
    exit 1
  fi
  mv "$TEMP_ARCHIVE" "$SOURCE_ARCHIVE"
fi

if [[ -d "$SOURCE_DIR" ]]; then
  [[ -f "$SOURCE_DIR/.source-sha512" && "$(cat "$SOURCE_DIR/.source-sha512")" == "$SHA512" ]] || {
    echo "Existing Fontconfig source has no matching integrity marker." >&2; exit 1;
  }
else
  TEMP_SOURCE="$SOURCE_DIR.part.$$"
  mkdir -p "$TEMP_SOURCE"
  tar -xf "$SOURCE_ARCHIVE" --strip-components=1 -C "$TEMP_SOURCE"
  [[ -f "$TEMP_SOURCE/meson.build" && -f "$TEMP_SOURCE/src/meson.build" && -f "$TEMP_SOURCE/fontconfig/fontconfig.h" ]] || {
    echo "Incomplete Fontconfig source archive." >&2; exit 1;
  }
  printf '%s\n' "$SHA512" > "$TEMP_SOURCE/.source-sha512"
  mv "$TEMP_SOURCE" "$SOURCE_DIR"
fi

PATCH_SHA256="$(sha256sum "$PATCH_FILE" | awk '{print $1}')"
PATCH_MARKER="$SOURCE_DIR/.project-patch-sha256"
if [[ -f "$PATCH_MARKER" ]]; then
  [[ "$(cat "$PATCH_MARKER")" == "$PATCH_SHA256" ]] &&
    git -C "$PROJECT_ROOT" apply --reverse --check --directory="build/sources/fontconfig-$VERSION" "$PATCH_FILE" || {
      echo "Fontconfig patch marker or applied content differs." >&2; exit 1;
    }
else
  git -C "$PROJECT_ROOT" apply --check --directory="build/sources/fontconfig-$VERSION" "$PATCH_FILE" || {
    echo "Fontconfig patch does not apply to the locked source." >&2; exit 1;
  }
  git -C "$PROJECT_ROOT" apply --directory="build/sources/fontconfig-$VERSION" "$PATCH_FILE"
  printf '%s\n' "$PATCH_SHA256" > "$PATCH_MARKER"
fi
CC="$(command -v clang)"
CLANG_VERSION="$("$CC" --version | awk 'NR == 1 {print; exit}')"
MESON_VERSION="$(meson --version)"
GPERF_VERSION="$(gperf --version | grep -oE "[0-9]+([.][0-9]+)+" | head -1)"
PATCH_ID="$(printf '%s' "$PATCH_SHA256" | cut -c1-12)"
BUILD_ROOT="$DEPS_PREFIX/work/fontconfig-orbis-$HOST_TOOLCHAIN_ID-$PATCH_ID-nls-disabled"
BUILD_DIR="$BUILD_ROOT/build"
SMOKE_DIR="$BUILD_ROOT/smoke"
BUILD_ID_FILE="$BUILD_ROOT/build-inputs.txt"
EXPECTED_BUILD_ID="source=$SOURCE_DIR
sha512=$SHA512
patch_sha256=$PATCH_SHA256
sdk=$SDK_ROOT
prefix=$DEPS_PREFIX
target=x86_64-pc-freebsd12-elf
compiler=$CC
compiler_version=$CLANG_VERSION
meson=$MESON_VERSION
gperf=$GPERF_VERSION
cross=$MESON_CROSS_FILE
cross_sha256=$(sha256sum "$MESON_CROSS_FILE" | awk '{print $1}')
options=doc=disabled,nls=disabled,tests=disabled,tools=disabled,default_library=static,cache-build=disabled,buildtype=release"

if [[ -f "$BUILD_DIR/meson-private/coredata.dat" ]]; then
  [[ -f "$BUILD_ID_FILE" && "$(cat "$BUILD_ID_FILE")" == "$EXPECTED_BUILD_ID" ]] || {
    echo "Fontconfig Meson cache inputs differ; refusing to delete it: $BUILD_DIR" >&2; exit 1;
  }
elif [[ -d "$BUILD_DIR" ]] && [[ -n "$(find "$BUILD_DIR" -mindepth 1 -maxdepth 1 -print -quit)" ]]; then
  echo "Non-empty Fontconfig build directory has no valid Meson cache." >&2
  exit 1
fi

JOBS="$(printenv JOBS || nproc)"
[[ "$JOBS" =~ ^[1-9][0-9]*$ ]] || { echo "JOBS must be a positive integer." >&2; exit 2; }

echo "=== Configure Fontconfig $VERSION for Orbis ==="
meson setup "$BUILD_DIR" "$SOURCE_DIR" \
  --cross-file "$MESON_CROSS_FILE" --prefix "$DEPS_PREFIX" --libdir lib \
  --buildtype release --wrap-mode nodownload \
  -Ddoc=disabled -Dnls=disabled -Dtests=disabled -Dtools=disabled -Ddefault_library=static \
  -Dcache-build=disabled \
  2>&1 | tee "$LOG_DIR/fontconfig-configure.log"
printf '%s' "$EXPECTED_BUILD_ID" > "$BUILD_ID_FILE"

echo "=== Build Fontconfig ==="
ninja -C "$BUILD_DIR" -v -j "$JOBS" 2>&1 | tee "$LOG_DIR/fontconfig-build.log"

echo "=== Install Fontconfig ==="
meson install -C "$BUILD_DIR" 2>&1 | tee "$LOG_DIR/fontconfig-install.log"

LIBRARY="$DEPS_PREFIX/lib/libfontconfig.a"
PKG_CONFIG_FILE="$DEPS_PREFIX/lib/pkgconfig/fontconfig.pc"
for artifact in "$LIBRARY" "$PKG_CONFIG_FILE" \
  "$DEPS_PREFIX/include/fontconfig/fontconfig.h" \
  "$DEPS_PREFIX/include/fontconfig/fcfreetype.h" \
  "$DEPS_PREFIX/etc/fonts/fonts.conf"; do
  [[ -s "$artifact" ]] || { echo "Missing Fontconfig artifact: $artifact" >&2; exit 1; }
done
if compgen -G "$DEPS_PREFIX/lib/libfontconfig.so*" >/dev/null; then
  echo "Unexpected shared Fontconfig library." >&2; exit 1
fi

[[ "$("$PKG_CONFIG_WRAPPER" --modversion fontconfig)" == "$VERSION" ]] || {
  echo "Fontconfig pkg-config version mismatch." >&2; exit 1;
}
[[ "$(realpath -e "$("$PKG_CONFIG_WRAPPER" --variable=prefix fontconfig)")" == "$DEPS_PREFIX" ]] || {
  echo "Fontconfig pkg-config prefix escapes target prefix." >&2; exit 1;
}
PKG_FLAGS="$("$PKG_CONFIG_WRAPPER" --cflags --libs fontconfig)"
[[ "$PKG_FLAGS" == *"-I$DEPS_PREFIX/include"* && "$PKG_FLAGS" == *"-L$DEPS_PREFIX/lib"* &&
   "$PKG_FLAGS" == *"-lfontconfig"* && "$PKG_FLAGS" == *"-lfreetype"* && "$PKG_FLAGS" == *"-lexpat"* ]] || {
  echo "Fontconfig pkg-config flags are incomplete or escape target prefix: $PKG_FLAGS" >&2; exit 1;
}

if [[ -f "$SMOKE_DIR/CMakeCache.txt" ]]; then
  grep -Fxq "CMAKE_HOME_DIRECTORY:INTERNAL=$PROJECT_ROOT/toolchain/tests/fontconfig-orbis-smoke" "$SMOKE_DIR/CMakeCache.txt" &&
  grep -Eq "^CMAKE_TOOLCHAIN_FILE:[^=]+=$PROJECT_ROOT/toolchain/cmake/orbis-sdk-base.cmake$" "$SMOKE_DIR/CMakeCache.txt" &&
  grep -Eq "^ORBIS_DEPS_PREFIX:[^=]+=$DEPS_PREFIX$" "$SMOKE_DIR/CMakeCache.txt" || {
    echo "Fontconfig smoke CMake cache inputs differ: $SMOKE_DIR" >&2; exit 1;
  }
elif [[ -d "$SMOKE_DIR" ]] && [[ -n "$(find "$SMOKE_DIR" -mindepth 1 -maxdepth 1 -print -quit)" ]]; then
  echo "Non-empty Fontconfig smoke directory has no CMake cache." >&2
  exit 1
fi

echo "=== Link Orbis Fontconfig smoke test ==="
cmake -S "$PROJECT_ROOT/toolchain/tests/fontconfig-orbis-smoke" -B "$SMOKE_DIR" -G Ninja \
  -DCMAKE_TOOLCHAIN_FILE="$PROJECT_ROOT/toolchain/cmake/orbis-sdk-base.cmake" \
  -DORBIS_SDK_BUNDLE_ROOT="$SDK_ROOT" -DORBIS_DEPS_PREFIX="$DEPS_PREFIX" \
  2>&1 | tee "$LOG_DIR/fontconfig-smoke-configure.log"
cmake --build "$SMOKE_DIR" --parallel "$JOBS" --verbose \
  2>&1 | tee "$LOG_DIR/fontconfig-smoke-build.log"

SMOKE_BINARY="$SMOKE_DIR/fontconfig-orbis-smoke"
[[ -s "$SMOKE_BINARY" ]] || { echo "Orbis Fontconfig smoke ELF missing." >&2; exit 1; }
readelf -h "$SMOKE_BINARY" | grep -E 'Machine:[[:space:]]+Advanced Micro Devices X86-64' >/dev/null
readelf -d "$SMOKE_BINARY" | grep -F '[libkernel.so]' >/dev/null
llvm-nm "$SMOKE_BINARY" | grep -E '[[:space:]][tT] (FcInitLoadConfigAndFonts|FcPatternCreate|FcPatternDestroy)$' >/dev/null || {
  echo "Smoke ELF does not contain the expected Fontconfig API symbols." >&2; exit 1;
}

SUMMARY_FILE="$LOG_DIR/fontconfig-summary.txt"
{
  printf 'version=%s\n' "$VERSION"
  printf 'archive=%s\n' "$ARCHIVE"
  printf 'sha512=%s\n' "$SHA512"
  printf 'patch_sha256=%s\n' "$PATCH_SHA256"
  printf 'library=%s\n' "$LIBRARY"
  printf 'library_size=%s\n' "$(stat -c '%s' "$LIBRARY")"
  printf 'library_sha256=%s\n' "$(sha256sum "$LIBRARY" | awk '{print $1}')"
  printf 'pkg_config=%s\n' "$PKG_CONFIG_FILE"
  printf 'pkg_config_flags=%s\n' "$PKG_FLAGS"
  printf 'target=x86_64-pc-freebsd12-elf\n'
  printf 'clang=%s\n' "$CLANG_VERSION"
  printf 'meson=%s\n' "$MESON_VERSION"
  printf 'gperf=%s\n' "$GPERF_VERSION"
  printf 'smoke=%s\n' "$SMOKE_BINARY"
  printf 'smoke_sha256=%s\n' "$(sha256sum "$SMOKE_BINARY" | awk '{print $1}')"
  printf 'ps4_execution=NOT_TESTED\n'
} | tee "$SUMMARY_FILE"

echo "Fontconfig $VERSION installed and linked into an Orbis ELF."
echo "Library SHA-256: $(sha256sum "$LIBRARY" | awk '{print $1}')"
echo "Smoke ELF: $SMOKE_BINARY"
echo "Summary: $SUMMARY_FILE"
