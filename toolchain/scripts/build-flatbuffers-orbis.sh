#!/usr/bin/env bash
set -Eeuo pipefail
SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
PROJECT_ROOT="$(cd -- "$SCRIPT_DIR/../.." && pwd -P)"
source "$SCRIPT_DIR/host-tools-env.sh"
LOCK="$PROJECT_ROOT/toolchain/flatbuffers-23.3.3.lock"
SDK="${ORBIS_SDK_BUNDLE:-}"
PREFIX="${ORBIS_DEPS_PREFIX:-$PROJECT_ROOT/build/deps-orbis}"
lock() { awk -F= -v key="$1" '{sub(/\r$/, "")} $1 == key {n++; value=substr($0,index($0,"=")+1)} END {if(n!=1 || value=="") exit 1; print value}' "$LOCK"; }
for key in version archive url sha512 flatc_archive flatc_url flatc_sha256; do lock "$key" >/dev/null; done
VERSION="$(lock version)"; ARCHIVE="$(lock archive)"; URL="$(lock url)"; SHA512="$(lock sha512)"; FLATC_ARCHIVE="$(lock flatc_archive)"; FLATC_URL="$(lock flatc_url)"; FLATC_SHA256="$(lock flatc_sha256)"
[[ "$VERSION" == 23.3.3 && "$ARCHIVE" == "flatbuffers-$VERSION.tar.gz" && "$URL" == "https://mirrors.kodi.tv/build-deps/sources/$ARCHIVE" && "$SHA512" =~ ^[[:xdigit:]]{128}$ && "$FLATC_ARCHIVE" == "Linux.flatc.binary.clang++-12.zip" && "$FLATC_URL" == "https://github.com/google/flatbuffers/releases/download/v$VERSION/Linux.flatc.binary.clang%2B%2B-12.zip" && "$FLATC_SHA256" =~ ^[[:xdigit:]]{64}$ ]]
[[ -n "$SDK" ]] || { echo "ORBIS_SDK_BUNDLE obligatoire." >&2; exit 2; }
SDK="$(realpath -e "$SDK")"; PREFIX="$(mkdir -p "$PREFIX" && realpath -e "$PREFIX")"
for path in "$SDK/toolchain/orbis-sdk.cmake" "$SDK/sdk/lib/crt1.o"; do [[ -e "$path" ]] || { echo "Composant SDK absent: $path" >&2; exit 1; }; done
for tool in curl sha512sum tar cmake ninja clang clang++ readelf python3; do command -v "$tool" >/dev/null || { echo "Outil hôte absent: $tool" >&2; exit 2; }; done
[[ "$PREFIX" != "$SDK" && "$PREFIX" != "$SDK/"* ]]
CACHE="$PROJECT_ROOT/build/sources"; ARCHIVE_PATH="$CACHE/$ARCHIVE"; SOURCE="$CACHE/flatbuffers-$VERSION"
WORK="$PROJECT_ROOT/build/work/flatbuffers-$VERSION-$HOST_TOOLCHAIN_ID"; TARGET_BUILD="$WORK/orbis"
HOST_PREFIX="${KODI_HOST_TOOLS_ROOT:-/opt/kodi-host-tools}/flatbuffers-$VERSION"; HOST_FLATC="$HOST_PREFIX/bin/flatc"; LOG="$PREFIX/logs"
mkdir -p "$CACHE" "$WORK" "$LOG"
verify() { [[ "$(sha512sum "$1" | awk '{print $1}')" == "$SHA512" ]] || { echo "SHA-512 FlatBuffers incorrect." >&2; return 1; }; }
if [[ -f "$ARCHIVE_PATH" ]]; then verify "$ARCHIVE_PATH"; else curl --fail --location --retry 2 --connect-timeout 15 --max-time 180 "$URL" -o "$ARCHIVE_PATH.part"; verify "$ARCHIVE_PATH.part"; mv "$ARCHIVE_PATH.part" "$ARCHIVE_PATH"; fi
SOURCE_MARKER="$SOURCE/.source-sha512"
if [[ ! -d "$SOURCE" ]]; then
  TEMP_SOURCE="$SOURCE.part.$$"
  mkdir -p "$TEMP_SOURCE"
  trap 'rm -rf "$TEMP_SOURCE"' EXIT
  tar -xf "$ARCHIVE_PATH" --strip-components=1 -C "$TEMP_SOURCE"
  printf '%s\n' "$SHA512" > "$TEMP_SOURCE/.source-sha512"
  mv "$TEMP_SOURCE" "$SOURCE"
  trap - EXIT
else
  [[ -f "$SOURCE_MARKER" && "$(cat "$SOURCE_MARKER")" == "$SHA512" ]] || { echo "Sources FlatBuffers sans provenance SHA-512 vérifiable." >&2; exit 1; }
fi
[[ -s "$SOURCE/CMakeLists.txt" && -s "$SOURCE/include/flatbuffers/flatbuffers.h" ]]
JOBS="${JOBS:-$(nproc)}"
FLATC_ARCHIVE_PATH="$CACHE/$FLATC_ARCHIVE"
verify_flatc() { [[ "$(sha256sum "$1" | awk '{print $1}')" == "$FLATC_SHA256" ]] || { echo "SHA-256 flatc officiel incorrect." >&2; return 1; }; }
if [[ -f "$FLATC_ARCHIVE_PATH" ]]; then verify_flatc "$FLATC_ARCHIVE_PATH"; else curl --fail --location --retry 2 --connect-timeout 15 --max-time 180 "$FLATC_URL" -o "$FLATC_ARCHIVE_PATH.part"; verify_flatc "$FLATC_ARCHIVE_PATH.part"; mv "$FLATC_ARCHIVE_PATH.part" "$FLATC_ARCHIVE_PATH"; fi
if [[ ! -x "$HOST_FLATC" || "$("$HOST_FLATC" --version 2>/dev/null || true)" != "flatc version $VERSION" ]]; then
  TMP_FLATC="$(mktemp)"
  trap 'rm -f "$TMP_FLATC"' EXIT
  python3 -c 'import sys, zipfile; archive, output = sys.argv[1:]; z = zipfile.ZipFile(archive); info = z.getinfo("flatc"); data = z.read(info); open(output, "wb").write(data)' "$FLATC_ARCHIVE_PATH" "$TMP_FLATC"
  if [[ "$EUID" -eq 0 ]]; then install -D -m 0755 "$TMP_FLATC" "$HOST_FLATC"; else sudo install -D -m 0755 "$TMP_FLATC" "$HOST_FLATC"; fi
  rm -f "$TMP_FLATC"
  trap - EXIT
fi
[[ -x "$HOST_FLATC" && "$("$HOST_FLATC" --version)" == "flatc version $VERSION" ]]
echo "flatc officiel précompilé installé : $HOST_FLATC"
echo "=== Headers FlatBuffers pour Orbis (header-only) ==="
cmake -S "$SOURCE" -B "$TARGET_BUILD" -G Ninja -DCMAKE_TOOLCHAIN_FILE="$PROJECT_ROOT/toolchain/cmake/orbis-sdk-base.cmake" -DORBIS_SDK_BUNDLE_ROOT="$SDK" -DORBIS_DEPS_PREFIX="$PREFIX" -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX="$PREFIX" -DCMAKE_INSTALL_INCLUDEDIR=include -DCMAKE_INSTALL_LIBDIR=lib -DFLATBUFFERS_CODE_COVERAGE=OFF -DFLATBUFFERS_BUILD_TESTS=OFF -DFLATBUFFERS_INSTALL=ON -DFLATBUFFERS_BUILD_FLATLIB=OFF -DFLATBUFFERS_BUILD_FLATC=OFF -DFLATBUFFERS_BUILD_FLATHASH=OFF -DFLATBUFFERS_BUILD_GRPCTEST=OFF -DFLATBUFFERS_BUILD_SHAREDLIB=OFF 2>&1 | tee "$LOG/flatbuffers-orbis-configure.log"
for option in FLATBUFFERS_BUILD_FLATLIB:BOOL=OFF FLATBUFFERS_BUILD_FLATC:BOOL=OFF FLATBUFFERS_BUILD_TESTS:BOOL=OFF FLATBUFFERS_BUILD_SHAREDLIB:BOOL=OFF FLATBUFFERS_INSTALL:BOOL=ON; do grep -Fxq "$option" "$TARGET_BUILD/CMakeCache.txt"; done
cmake --install "$TARGET_BUILD" 2>&1 | tee "$LOG/flatbuffers-orbis-install.log"
[[ -s "$PREFIX/include/flatbuffers/flatbuffers.h" ]]
if find "$PREFIX/lib" -maxdepth 1 -type f -iname '*flatbuffer*' | grep -q .; then echo "Bibliothèque FlatBuffers inutile installée." >&2; exit 1; fi
SMOKE="$WORK/smoke"
cmake -S "$PROJECT_ROOT/toolchain/tests/flatbuffers-orbis-smoke" -B "$SMOKE" -G Ninja -DCMAKE_TOOLCHAIN_FILE="$PROJECT_ROOT/toolchain/cmake/orbis-sdk-base.cmake" -DORBIS_SDK_BUNDLE_ROOT="$SDK" -DORBIS_DEPS_PREFIX="$PREFIX" 2>&1 | tee "$LOG/flatbuffers-smoke-configure.log"
cmake --build "$SMOKE" --parallel "$JOBS" 2>&1 | tee "$LOG/flatbuffers-smoke-build.log"
readelf -h "$SMOKE/flatbuffers-orbis-smoke" | grep -E 'Machine:[[:space:]]+Advanced Micro Devices X86-64' >/dev/null
readelf -d "$SMOKE/flatbuffers-orbis-smoke" | grep -F '[libkernel.so]' >/dev/null
printf 'FlatBuffers %s\nflatc hôte: %s\nHeaders Orbis: %s\n' "$VERSION" "$HOST_FLATC" "$PREFIX/include/flatbuffers/flatbuffers.h" | tee "$LOG/flatbuffers-summary.txt"
