#!/usr/bin/env bash
set -Eeuo pipefail
SCRIPT_DIR="$(cd -- "$(dirname -- "$0")" && pwd -P)"
PROJECT_ROOT="$(cd -- "$SCRIPT_DIR/../.." && pwd -P)"
source "$SCRIPT_DIR/host-tools-env.sh"
LOCK_FILE="$PROJECT_ROOT/toolchain/fribidi-1.0.11.lock"
SDK_ROOT="$(printenv ORBIS_SDK_BUNDLE || true)"
DEPS_PREFIX="$(printenv ORBIS_DEPS_PREFIX || true)"
[[ -n "$DEPS_PREFIX" ]] || DEPS_PREFIX="$PROJECT_ROOT/build/deps-orbis"

lock_value() {
  awk -F= -v key="$1" '$1 == key {n++; v=substr($0,index($0,"=")+1)} END {if(n!=1 || v=="") exit 1; print v}' "$LOCK_FILE"
}
for key in version archive url sha512; do
  lock_value "$key" >/dev/null || { echo "Invalid FriBidi lock: $key" >&2; exit 1; }
done
VERSION="$(lock_value version)"
ARCHIVE="$(lock_value archive)"
URL="$(lock_value url)"
SHA512="$(lock_value sha512)"
[[ "$ARCHIVE" == "fribidi-$VERSION.tar.xz" ]] || { echo "Unexpected FriBidi archive." >&2; exit 1; }
[[ "$URL" == "https://github.com/fribidi/fribidi/releases/download/v$VERSION/$ARCHIVE" ]] || { echo "Unexpected FriBidi URL." >&2; exit 1; }
[[ "$SHA512" =~ ^[[:xdigit:]]{128}$ ]] || { echo "Invalid FriBidi SHA-512." >&2; exit 1; }
[[ -n "$SDK_ROOT" ]] || { echo "ORBIS_SDK_BUNDLE is required." >&2; exit 2; }
SDK_ROOT="$(realpath -e -- "$SDK_ROOT")"
[[ -f "$SDK_ROOT/toolchain/orbis-sdk.cmake" ]] || { echo "OrbisSDK toolchain missing." >&2; exit 1; }
for tool in curl sha512sum tar git meson ninja clang clang++ llvm-ar llvm-strip pkg-config cmake readelf llvm-nm; do
  command -v "$tool" >/dev/null 2>&1 || { echo "Required tool missing: $tool" >&2; exit 2; }
done

DEPS_PREFIX="$(mkdir -p "$DEPS_PREFIX" && realpath -e -- "$DEPS_PREFIX")"
[[ "$DEPS_PREFIX" != "$SDK_ROOT" && "$DEPS_PREFIX" != "$SDK_ROOT/"* ]] || { echo "Dependency prefix must be outside OrbisSDK." >&2; exit 1; }
export ORBIS_DEPS_PREFIX="$DEPS_PREFIX"
bash "$PROJECT_ROOT/toolchain/scripts/prepare-orbis-deps.sh"
PKG_CONFIG_WRAPPER="$DEPS_PREFIX/bin/orbis-pkg-config"
MESON_CROSS_FILE="$DEPS_PREFIX/meson/orbis.ini"
[[ -x "$PKG_CONFIG_WRAPPER" && -s "$MESON_CROSS_FILE" ]] || { echo "Orbis Meson cross-file or pkg-config wrapper missing." >&2; exit 1; }
export PKG_CONFIG="$PKG_CONFIG_WRAPPER"
export PKG_CONFIG_LIBDIR="$DEPS_PREFIX/lib/pkgconfig"
unset PKG_CONFIG_PATH PKG_CONFIG_SYSROOT_DIR

MESON_VERSION="$(meson --version)"
python3 - "$MESON_VERSION" <<'PY'
import sys
if tuple(int(part) for part in sys.argv[1].split(".")[:2]) < (0, 48):
    raise SystemExit("FriBidi 1.0.11 requires Meson >= 0.48.")
PY
CC="$(command -v clang)"
CLANG_VERSION="$("$CC" --version | awk 'NR == 1 {print; exit}')"
SOURCE_CACHE="$PROJECT_ROOT/build/sources"
SOURCE_ARCHIVE="$SOURCE_CACHE/$ARCHIVE"
SOURCE_DIR="$SOURCE_CACHE/fribidi-$VERSION"
LOG_DIR="$DEPS_PREFIX/logs"
mkdir -p "$SOURCE_CACHE" "$LOG_DIR"

if [[ -f "$SOURCE_ARCHIVE" ]]; then
  ACTUAL_SHA512="$(sha512sum "$SOURCE_ARCHIVE" | awk '{print $1}')"
  [[ "$ACTUAL_SHA512" == "$SHA512" ]] || { echo "Cached FriBidi archive SHA-512 mismatch." >&2; exit 1; }
else
  TEMP_ARCHIVE="$SOURCE_ARCHIVE.part"
  curl --fail --location --retry 2 --connect-timeout 15 --max-time 180 "$URL" --output "$TEMP_ARCHIVE"
  ACTUAL_SHA512="$(sha512sum "$TEMP_ARCHIVE" | awk '{print $1}')"
  if [[ "$ACTUAL_SHA512" != "$SHA512" ]]; then
    rm -f -- "$TEMP_ARCHIVE"
    echo "Downloaded FriBidi archive SHA-512 mismatch." >&2
    exit 1
  fi
  mv -- "$TEMP_ARCHIVE" "$SOURCE_ARCHIVE"
fi

if [[ -d "$SOURCE_DIR" ]]; then
  [[ -f "$SOURCE_DIR/.source-sha512" && "$(cat "$SOURCE_DIR/.source-sha512")" == "$SHA512" ]] || {
    echo "Existing FriBidi source has no matching integrity marker: $SOURCE_DIR" >&2; exit 1;
  }
else
  TEMP_SOURCE="$SOURCE_DIR.part.$$"
  mkdir -p "$TEMP_SOURCE"
  tar -xf "$SOURCE_ARCHIVE" --strip-components=1 -C "$TEMP_SOURCE"
  [[ -f "$TEMP_SOURCE/meson.build" && -f "$TEMP_SOURCE/meson_options.txt" && -f "$TEMP_SOURCE/lib/fribidi.h" ]] || {
    echo "Incomplete FriBidi source archive." >&2; exit 1;
  }
  printf '%s\n' "$SHA512" > "$TEMP_SOURCE/.source-sha512"
  mv -- "$TEMP_SOURCE" "$SOURCE_DIR"
fi
for option in docs tests bin; do
  grep -Eq "^option\\('$option'," "$SOURCE_DIR/meson_options.txt" || {
    echo "Expected FriBidi Meson option missing: $option" >&2; exit 1;
  }
done

PATCH_FILE="$PROJECT_ROOT/toolchain/patches/fribidi/0001-force-canonical-pkgconfig-dir.patch"
PATCH_SHA256="$(sha256sum "$PATCH_FILE" | awk '{print $1}')"
PATCH_MARKER="$SOURCE_DIR/.project-patch-sha256"
if [[ -f "$PATCH_MARKER" ]]; then
  [[ "$(cat "$PATCH_MARKER")" == "$PATCH_SHA256" ]] &&
    git -C "$PROJECT_ROOT" apply --reverse --check --directory="build/sources/fribidi-$VERSION" "$PATCH_FILE" || {
      echo "FriBidi source patch marker or applied content differs." >&2; exit 1;
    }
else
  git -C "$PROJECT_ROOT" apply --check --directory="build/sources/fribidi-$VERSION" "$PATCH_FILE" || {
    echo "FriBidi patch does not apply to the locked source." >&2; exit 1;
  }
  git -C "$PROJECT_ROOT" apply --directory="build/sources/fribidi-$VERSION" "$PATCH_FILE"
  printf '%s\n' "$PATCH_SHA256" > "$PATCH_MARKER"
fi

PATCH_ID="$(printf '%s' "$PATCH_SHA256" | cut -c1-12)"
BUILD_ROOT="$DEPS_PREFIX/work/fribidi-orbis-$HOST_TOOLCHAIN_ID-$PATCH_ID"
BUILD_DIR="$BUILD_ROOT/build"
SMOKE_DIR="$BUILD_ROOT/smoke"
mkdir -p "$BUILD_ROOT"

BUILD_ID_FILE="$BUILD_ROOT/build-inputs.txt"
EXPECTED_BUILD_ID="source=$SOURCE_DIR
sha512=$SHA512
patch_sha256=$PATCH_SHA256
sdk=$SDK_ROOT
prefix=$DEPS_PREFIX
target=x86_64-pc-freebsd12-elf
cc=$CC
clang_version=$CLANG_VERSION
meson=$MESON_VERSION
cross=$MESON_CROSS_FILE
cross_sha256=$(sha256sum "$MESON_CROSS_FILE" | awk '{print $1}')
options=docs=false,tests=false,bin=false,default_library=static,buildtype=release"
if [[ -f "$BUILD_DIR/meson-private/coredata.dat" ]]; then
  [[ -f "$BUILD_ID_FILE" && "$(cat "$BUILD_ID_FILE")" == "$EXPECTED_BUILD_ID" ]] || {
    echo "FriBidi Meson cache inputs differ; refusing to delete it: $BUILD_DIR" >&2; exit 1;
  }
elif [[ -d "$BUILD_DIR" ]] && [[ -n "$(find "$BUILD_DIR" -mindepth 1 -maxdepth 1 -print -quit)" ]]; then
  echo "Non-empty Meson directory has no valid cache: $BUILD_DIR" >&2
  exit 1
fi

JOBS="$(printenv JOBS || nproc)"
[[ "$JOBS" =~ ^[1-9][0-9]*$ ]] || { echo "JOBS must be a positive integer." >&2; exit 2; }

echo "=== Configure FriBidi $VERSION for Orbis ==="
meson setup "$BUILD_DIR" "$SOURCE_DIR" \
  --cross-file "$MESON_CROSS_FILE" --prefix "$DEPS_PREFIX" --libdir lib \
  --buildtype release --wrap-mode nodownload \
  -Ddocs=false -Dtests=false -Dbin=false -Ddefault_library=static \
  2>&1 | tee "$LOG_DIR/fribidi-configure.log"
printf '%s' "$EXPECTED_BUILD_ID" > "$BUILD_ID_FILE"

echo "=== Build FriBidi ==="
ninja -C "$BUILD_DIR" -v -j "$JOBS" 2>&1 | tee "$LOG_DIR/fribidi-build.log"
echo "=== Install FriBidi ==="
meson install -C "$BUILD_DIR" 2>&1 | tee "$LOG_DIR/fribidi-install.log"

LIBRARY="$DEPS_PREFIX/lib/libfribidi.a"
PKG_CONFIG_FILE="$DEPS_PREFIX/lib/pkgconfig/fribidi.pc"
for artifact in "$LIBRARY" "$PKG_CONFIG_FILE" \
  "$DEPS_PREFIX/include/fribidi/fribidi.h" \
  "$DEPS_PREFIX/include/fribidi/fribidi-bidi.h" \
  "$DEPS_PREFIX/include/fribidi/fribidi-config.h"; do
  [[ -s "$artifact" ]] || { echo "Missing FriBidi artifact: $artifact" >&2; exit 1; }
done
PKG_PREFIX="$("$PKG_CONFIG_WRAPPER" --variable=prefix fribidi)"
[[ "$(realpath -e -- "$PKG_PREFIX")" == "$DEPS_PREFIX" ]] || { echo "fribidi.pc resolved outside Orbis prefix." >&2; exit 1; }
"$PKG_CONFIG_WRAPPER" --exists fribidi || { echo "pkg-config cannot resolve target FriBidi." >&2; exit 1; }
PKG_FLAGS="$("$PKG_CONFIG_WRAPPER" --cflags --libs fribidi)"
[[ "$PKG_FLAGS" == *"-I$DEPS_PREFIX/include/fribidi"* && "$PKG_FLAGS" == *"-L$DEPS_PREFIX/lib"* ]] || {
  echo "FriBidi pkg-config flags escape target prefix: $PKG_FLAGS" >&2; exit 1;
}
for symbol in fribidi_log2vis fribidi_get_bidi_type; do
  llvm-nm -g --defined-only "$LIBRARY" | grep -E "[[:space:]]$symbol$" >/dev/null || {
    echo "Public FriBidi symbol missing: $symbol" >&2; exit 1;
  }
done

if [[ -f "$SMOKE_DIR/CMakeCache.txt" ]]; then
  grep -Fxq "CMAKE_HOME_DIRECTORY:INTERNAL=$PROJECT_ROOT/toolchain/tests/fribidi-orbis-smoke" "$SMOKE_DIR/CMakeCache.txt" &&
  grep -Eq "^CMAKE_TOOLCHAIN_FILE:[^=]+=$PROJECT_ROOT/toolchain/cmake/orbis-sdk-base.cmake$" "$SMOKE_DIR/CMakeCache.txt" &&
  grep -Eq "^ORBIS_DEPS_PREFIX:[^=]+=$DEPS_PREFIX$" "$SMOKE_DIR/CMakeCache.txt" || {
    echo "FriBidi smoke CMake cache inputs differ: $SMOKE_DIR" >&2; exit 1;
  }
elif [[ -d "$SMOKE_DIR" ]] && [[ -n "$(find "$SMOKE_DIR" -mindepth 1 -maxdepth 1 -print -quit)" ]]; then
  echo "Non-empty FriBidi smoke directory has no CMake cache: $SMOKE_DIR" >&2
  exit 1
fi

echo "=== Link Orbis FriBidi smoke test ==="
cmake -S "$PROJECT_ROOT/toolchain/tests/fribidi-orbis-smoke" -B "$SMOKE_DIR" -G Ninja \
  -DCMAKE_TOOLCHAIN_FILE="$PROJECT_ROOT/toolchain/cmake/orbis-sdk-base.cmake" \
  -DORBIS_SDK_BUNDLE_ROOT="$SDK_ROOT" -DORBIS_DEPS_PREFIX="$DEPS_PREFIX" \
  2>&1 | tee "$LOG_DIR/fribidi-smoke-configure.log"
cmake --build "$SMOKE_DIR" --parallel "$JOBS" --verbose \
  2>&1 | tee "$LOG_DIR/fribidi-smoke-build.log"

SMOKE_BINARY="$SMOKE_DIR/fribidi-orbis-smoke"
[[ -s "$SMOKE_BINARY" ]] || { echo "Orbis FriBidi smoke ELF missing." >&2; exit 1; }
readelf -h "$SMOKE_BINARY" | grep -E 'Machine:[[:space:]]+Advanced Micro Devices X86-64' >/dev/null
llvm-nm "$SMOKE_BINARY" | grep -E '[[:space:]]T fribidi_log2vis || {
  echo "Smoke ELF does not reference fribidi_log2vis." >&2; exit 1;
}

SUMMARY_FILE="$LOG_DIR/fribidi-summary.txt"
{
  printf 'version=%s\n' "$VERSION"
  printf 'archive=%s\n' "$ARCHIVE"
  printf 'sha512=%s\n' "$SHA512"
  printf 'library=%s\n' "$LIBRARY"
  printf 'library_size=%s\n' "$(stat -c '%s' "$LIBRARY")"
  printf 'library_sha256=%s\n' "$(sha256sum "$LIBRARY" | awk '{print $1}')"
  printf 'target=x86_64-pc-freebsd12-elf\n'
  printf 'clang=%s\n' "$CLANG_VERSION"
  printf 'meson=%s\n' "$MESON_VERSION"
  printf 'smoke=%s\n' "$SMOKE_BINARY"
  printf 'smoke_sha256=%s\n' "$(sha256sum "$SMOKE_BINARY" | awk '{print $1}')"
} > "$SUMMARY_FILE"

echo "FriBidi $VERSION installed and linked into an Orbis ELF."
echo "Archive SHA-512: $SHA512"
echo "Library SHA-256: $(sha256sum "$LIBRARY" | awk '{print $1}')"
echo "Smoke ELF: $SMOKE_BINARY"
echo "Summary: $SUMMARY_FILE"
 >/dev/null || {
  echo "Smoke ELF does not reference fribidi_log2vis." >&2; exit 1;
}

SUMMARY_FILE="$LOG_DIR/fribidi-summary.txt"
{
  printf 'version=%s\n' "$VERSION"
  printf 'archive=%s\n' "$ARCHIVE"
  printf 'sha512=%s\n' "$SHA512"
  printf 'library=%s\n' "$LIBRARY"
  printf 'library_size=%s\n' "$(stat -c '%s' "$LIBRARY")"
  printf 'library_sha256=%s\n' "$(sha256sum "$LIBRARY" | awk '{print $1}')"
  printf 'target=x86_64-pc-freebsd12-elf\n'
  printf 'clang=%s\n' "$CLANG_VERSION"
  printf 'meson=%s\n' "$MESON_VERSION"
  printf 'smoke=%s\n' "$SMOKE_BINARY"
  printf 'smoke_sha256=%s\n' "$(sha256sum "$SMOKE_BINARY" | awk '{print $1}')"
} > "$SUMMARY_FILE"

echo "FriBidi $VERSION installed and linked into an Orbis ELF."
echo "Archive SHA-512: $SHA512"
echo "Library SHA-256: $(sha256sum "$LIBRARY" | awk '{print $1}')"
echo "Smoke ELF: $SMOKE_BINARY"
echo "Summary: $SUMMARY_FILE"
