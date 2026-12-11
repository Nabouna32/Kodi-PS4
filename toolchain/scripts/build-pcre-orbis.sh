#!/usr/bin/env bash
set -Eeuo pipefail
SCRIPT_DIR="$(cd -- "$(dirname -- "$0")" && pwd -P)"
PROJECT_ROOT="$(cd -- "$SCRIPT_DIR/../.." && pwd -P)"
source "$SCRIPT_DIR/host-tools-env.sh"
LOCK="$PROJECT_ROOT/toolchain/pcre-8.45.lock"
SDK_ROOT="${ORBIS_SDK_BUNDLE:-}"
PREFIX="${ORBIS_DEPS_PREFIX:-}"
[[ -n "$PREFIX" ]] || PREFIX="$PROJECT_ROOT/build/deps-orbis"
value() { awk -F= -v k="$1" '$1==k {n++;v=substr($0,index($0,"=")+1)} END {if(n!=1||v=="")exit 1;print v}' "$LOCK"; }
VERSION="$(value version)"; ARCHIVE="$(value archive)"; URL="$(value url)"; SHA512="$(value sha512)"
[[ "$VERSION" == 8.45 && "$ARCHIVE" == pcre-8.45.tar.bz2 && "$URL" == "https://mirrors.kodi.tv/build-deps/sources/$ARCHIVE" && "$SHA512" =~ ^[[:xdigit:]]{128}$ ]]
[[ -n "$SDK_ROOT" ]] || { echo "ORBIS_SDK_BUNDLE required." >&2; exit 2; }
SDK_ROOT="$(realpath -e "$SDK_ROOT")"
for f in "$SDK_ROOT/toolchain/orbis-sdk.cmake" "$SDK_ROOT/sdk/lib/crt1.o" "$SDK_ROOT/orbis-compat/build/liborbis-compat.a"; do [[ -e "$f" ]] || { echo "Missing SDK component: $f" >&2; exit 1; }; done
for t in curl sha512sum sha256sum tar patch cmake ninja clang llvm-ar llvm-nm readelf; do command -v "$t" >/dev/null || { echo "Missing tool: $t" >&2; exit 2; }; done
mkdir -p "$PREFIX"; PREFIX="$(realpath -e "$PREFIX")"
[[ "$PREFIX" != "$SDK_ROOT" && "$PREFIX" != "$SDK_ROOT/"* ]] || { echo "Dependency prefix is inside SDK." >&2; exit 1; }
export ORBIS_DEPS_PREFIX="$PREFIX"
bash "$SCRIPT_DIR/prepare-orbis-deps.sh"
CACHE="$PROJECT_ROOT/build/sources"; ARCHIVE_PATH="$CACHE/$ARCHIVE"
WORK="$PREFIX/work/pcre-orbis-$HOST_TOOLCHAIN_ID-$(printf '%s' "$SHA512" | cut -c1-12)"
SRC="$WORK/source"; BUILD="$WORK/build-policy-3.5-cmp0026"; SMOKE="$WORK/smoke-policy-3.5-cmp0026"; LOG="$PREFIX/logs"
mkdir -p "$CACHE" "$WORK" "$LOG"
check_hash() { echo "$SHA512  $1" | sha512sum -c -; }
if [[ -f "$ARCHIVE_PATH" ]]; then check_hash "$ARCHIVE_PATH"; else
  curl --fail --location --retry 2 --connect-timeout 15 --max-time 180 "$URL" -o "$ARCHIVE_PATH.part"
  check_hash "$ARCHIVE_PATH.part"; mv "$ARCHIVE_PATH.part" "$ARCHIVE_PATH"
fi
if [[ ! -d "$SRC" ]]; then
  mkdir -p "$SRC"; tar -xjf "$ARCHIVE_PATH" --strip-components=1 -C "$SRC"
  [[ -s "$SRC/CMakeLists.txt" && -s "$SRC/pcre.h.generic" ]] || { echo "Incomplete PCRE archive." >&2; exit 1; }
  echo "$SHA512" > "$SRC/.source-sha512"
fi
[[ "$(cat "$SRC/.source-sha512")" == "$SHA512" ]] || { echo "Unverified PCRE source." >&2; exit 1; }
PATCH="$PROJECT_ROOT/toolchain/patches/pcre/kodi"
PROJECT_PATCH="$PROJECT_ROOT/toolchain/patches/pcre/0001-cmake4-cmp0026.patch"
KODI_COMMIT="$(value kodi_commit)"
LOCK_PATCH_HASH="$(value patchset_sha256)"
PATCH_HASH="$(cd "$PATCH" && sha256sum 001-all-cmakeconfig.patch 002-all-enable_docs_pc.patch 003-all-postfix.patch 004-win-pdb.patch tvos-bitcode-fix.patch jit_aarch64.patch ios-clear_cache.patch | awk '{print $1}' | sha256sum | awk '{print $1}')"
[[ "$KODI_COMMIT" == a3a448d26b8d560a65655dab2cd122994dc4e146 && "$PATCH_HASH" == "$LOCK_PATCH_HASH" ]] || { echo "PCRE Kodi patchset differs from the locked source commit." >&2; exit 1; }
PROJECT_PATCH_HASH="$(sha256sum "$PROJECT_PATCH" | awk '{print $1}')"
if [[ ! -f "$SRC/.project-patches-applied" ]]; then
  patch --directory="$SRC" -p1 --forward --batch < "$PROJECT_PATCH" | tee "$LOG/pcre-project-patches.log"
  echo "$PROJECT_PATCH_HASH" > "$SRC/.project-patches-applied"
fi
[[ "$(cat "$SRC/.project-patches-applied")" == "$PROJECT_PATCH_HASH" ]] || { echo "Project PCRE patch hash mismatch." >&2; exit 1; }
if [[ ! -f "$SRC/.patches-applied" ]]; then
  for p in 001-all-cmakeconfig.patch 002-all-enable_docs_pc.patch 003-all-postfix.patch 004-win-pdb.patch tvos-bitcode-fix.patch jit_aarch64.patch ios-clear_cache.patch; do
    patch --directory="$SRC" -p1 --forward --batch < "$PATCH/$p" | tee -a "$LOG/pcre-patches.log"
  done
  echo "$PATCH_HASH" > "$SRC/.patches-applied"
fi
[[ "$(cat "$SRC/.patches-applied")" == "$PATCH_HASH" ]] || { echo "PCRE patch hash mismatch." >&2; exit 1; }
OPTIONS="PCRE_NEWLINE=ANYCRLF PCRE_NO_RECURSE=ON PCRE_MATCH_LIMIT_RECURSION=1500 PCRE_BUILD_PCRE8=ON PCRE_BUILD_PCRE16=OFF PCRE_BUILD_PCRE32=OFF PCRE_BUILD_PCRECPP=ON PCRE_SUPPORT_JIT=ON PCRE_SUPPORT_PCREGREP_JIT=ON PCRE_SUPPORT_UTF=ON PCRE_SUPPORT_UNICODE_PROPERTIES=ON PCRE_SUPPORT_LIBZ=OFF PCRE_SUPPORT_LIBBZ2=OFF PCRE_BUILD_PCREGREP=OFF PCRE_BUILD_TESTS=OFF ENABLE_DOCS=OFF ENABLE_PKGCONFIG=ON BUILD_SHARED_LIBS=OFF"
INPUTS="sha512=$SHA512 patch=$PATCH_HASH project_patch=$PROJECT_PATCH_HASH options=$OPTIONS sdk=$SDK_ROOT prefix=$PREFIX toolchain=$HOST_TOOLCHAIN_ID clang=$(clang --version | head -1) cmake=$(cmake --version | head -1) ninja=$(ninja --version)"
if [[ -f "$BUILD/CMakeCache.txt" ]]; then
  [[ -f "$WORK/build-inputs.txt" && "$(cat "$WORK/build-inputs.txt")" == "$INPUTS" ]] || { echo "PCRE cache inputs changed." >&2; exit 1; }
elif [[ -d "$BUILD" && -n "$(find "$BUILD" -mindepth 1 -maxdepth 1 -print -quit)" ]]; then echo "Invalid non-empty PCRE build directory." >&2; exit 1; fi
cmake -S "$SRC" -B "$BUILD" -G Ninja \
  -DCMAKE_TOOLCHAIN_FILE="$PROJECT_ROOT/toolchain/cmake/orbis-sdk-base.cmake" \
  -DORBIS_SDK_BUNDLE_ROOT="$SDK_ROOT" -DORBIS_DEPS_PREFIX="$PREFIX" \
  -DCMAKE_POLICY_VERSION_MINIMUM=3.5 -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX="$PREFIX" \
  -DCMAKE_INSTALL_LIBDIR=lib -DCMAKE_INSTALL_INCLUDEDIR=include \
  -DBUILD_SHARED_LIBS=OFF -DPCRE_NEWLINE=ANYCRLF -DPCRE_NO_RECURSE=ON \
  -DPCRE_MATCH_LIMIT_RECURSION=1500 -DPCRE_BUILD_PCRE8=ON \
  -DPCRE_BUILD_PCRE16=OFF -DPCRE_BUILD_PCRE32=OFF -DPCRE_BUILD_PCRECPP=ON \
  -DPCRE_BUILD_PCREGREP=OFF -DPCRE_BUILD_TESTS=OFF \
  -DPCRE_SUPPORT_JIT=ON -DPCRE_SUPPORT_PCREGREP_JIT=ON \
  -DPCRE_SUPPORT_UTF=ON -DPCRE_SUPPORT_UNICODE_PROPERTIES=ON \
  -DPCRE_SUPPORT_LIBZ=OFF -DPCRE_SUPPORT_LIBBZ2=OFF \
  -DENABLE_DOCS=OFF -DENABLE_PKGCONFIG=ON 2>&1 | tee "$LOG/pcre-configure.log"
printf '%s' "$INPUTS" > "$WORK/build-inputs.txt"
for option in BUILD_SHARED_LIBS:BOOL=OFF PCRE_NEWLINE:STRING=ANYCRLF PCRE_NO_RECURSE:BOOL=ON PCRE_MATCH_LIMIT_RECURSION:STRING=1500 PCRE_BUILD_PCRE8:BOOL=ON PCRE_BUILD_PCRE16:BOOL=OFF PCRE_BUILD_PCRE32:BOOL=OFF PCRE_BUILD_PCRECPP:BOOL=ON PCRE_BUILD_PCREGREP:BOOL=OFF PCRE_BUILD_TESTS:BOOL=OFF PCRE_SUPPORT_JIT:BOOL=ON PCRE_SUPPORT_PCREGREP_JIT:BOOL=ON PCRE_SUPPORT_UTF:BOOL=ON PCRE_SUPPORT_UNICODE_PROPERTIES:BOOL=ON PCRE_SUPPORT_LIBZ:BOOL=OFF PCRE_SUPPORT_LIBBZ2:BOOL=OFF ENABLE_DOCS:UNINITIALIZED=OFF ENABLE_PKGCONFIG:UNINITIALIZED=ON; do
  grep -Fxq "$option" "$BUILD/CMakeCache.txt" || { echo "Unexpected PCRE option: $option" >&2; exit 1; }
done
cmake --build "$BUILD" --parallel "$(nproc)" --verbose 2>&1 | tee "$LOG/pcre-build.log"
LIB="$BUILD/libpcre.a"; [[ -s "$LIB" ]] || { echo "libpcre.a missing." >&2; exit 1; }
for sym in pcre_compile pcre_exec pcre_fullinfo; do llvm-nm -g --defined-only "$LIB" | grep -E "[[:space:]]$sym$" >/dev/null || { echo "Missing PCRE symbol: $sym" >&2; exit 1; }; done
for library in libpcre.a libpcrecpp.a libpcreposix.a; do
  [[ -s "$BUILD/$library" ]] || { echo "Missing PCRE recipe archive: $library" >&2; exit 1; }
  if llvm-ar t "$BUILD/$library" | grep -E 'liborbis-compat|crt1'; then echo "SDK objects found in $library." >&2; exit 1; fi
done
cmake --install "$BUILD" 2>&1 | tee "$LOG/pcre-install.log"
LIB="$PREFIX/lib/libpcre.a"; [[ -s "$LIB" && -s "$PREFIX/include/pcre.h" && -s "$PREFIX/lib/libpcrecpp.a" && -s "$PREFIX/lib/libpcreposix.a" && -s "$PREFIX/include/pcrecpp.h" ]] || { echo "Incomplete PCRE installation." >&2; exit 1; }
for library in libpcre.a libpcrecpp.a libpcreposix.a; do
  [[ -s "$PREFIX/lib/$library" ]] || { echo "Installed PCRE archive missing: $library" >&2; exit 1; }
  if llvm-ar t "$PREFIX/lib/$library" | grep -E 'liborbis-compat|crt1'; then echo "SDK objects installed in $library." >&2; exit 1; fi
done
cmake -S "$PROJECT_ROOT/toolchain/tests/pcre-orbis-smoke" -B "$SMOKE" -G Ninja \
  -DCMAKE_TOOLCHAIN_FILE="$PROJECT_ROOT/toolchain/cmake/orbis-sdk-base.cmake" \
  -DORBIS_SDK_BUNDLE_ROOT="$SDK_ROOT" -DORBIS_DEPS_PREFIX="$PREFIX" 2>&1 | tee "$LOG/pcre-smoke-configure.log"
grep -Fxq "PCRE_INCLUDE_DIR:PATH=$PREFIX/include" "$SMOKE/CMakeCache.txt"
grep -Fxq "PCRE_LIBRARY_RELEASE:FILEPATH=$LIB" "$SMOKE/CMakeCache.txt"
grep -Fxq "PCRECPP_LIBRARY_RELEASE:FILEPATH=$PREFIX/lib/libpcrecpp.a" "$SMOKE/CMakeCache.txt"
cmake --build "$SMOKE" --parallel "$(nproc)" --verbose 2>&1 | tee "$LOG/pcre-smoke-build.log"
BIN="$SMOKE/pcre-orbis-smoke"
CPP_BIN="$SMOKE/pcrecpp-orbis-smoke"
for binary in "$BIN" "$CPP_BIN"; do
  readelf -h "$binary" | grep -E 'Machine:[[:space:]]+Advanced Micro Devices X86-64' >/dev/null
  readelf -d "$binary" | grep -F '[libkernel.so]' >/dev/null
done
{
  echo "version=$VERSION"; echo "archive_sha512=$SHA512"; echo "patch_sha256=$PATCH_HASH"; echo "project_patch_sha256=$PROJECT_PATCH_HASH"
  for library in libpcre.a libpcrecpp.a libpcreposix.a; do
    echo "$library size=$(stat -c %s "$PREFIX/lib/$library") sha256=$(sha256sum "$PREFIX/lib/$library" | awk '{print $1}')"
  done
  echo "smoke_elf_c=$BIN"; echo "smoke_sha256_c=$(sha256sum "$BIN" | awk '{print $1}')"
  echo "smoke_elf_cpp=$CPP_BIN"; echo "smoke_sha256_cpp=$(sha256sum "$CPP_BIN" | awk '{print $1}')"
  echo "build=SUCCESS"; echo "ps4_execution=NOT_TESTED"
} | tee "$LOG/pcre-summary.txt"
