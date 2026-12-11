#!/usr/bin/env bash
set -Eeuo pipefail
SCRIPT_DIR="$(cd -- "$(dirname -- "$0")" && pwd -P)"
PROJECT_ROOT="$(cd -- "$SCRIPT_DIR/../.." && pwd -P)"
source "$SCRIPT_DIR/host-tools-env.sh"
LOCK_FILE="$PROJECT_ROOT/toolchain/fmt-9.1.0.lock"
SDK_ROOT="$(printenv ORBIS_SDK_BUNDLE || true)"
DEPS_PREFIX="${ORBIS_DEPS_PREFIX:-}"
if [[ -z "$DEPS_PREFIX" ]]; then DEPS_PREFIX="$PROJECT_ROOT/build/deps-orbis"; fi
lock_value() { awk -F= -v key="$1" '$1 == key { count++; value=substr($0,index($0,"=")+1) } END { if (count != 1 || value == "") exit 1; print value }' "$LOCK_FILE"; }
for key in version archive url sha512; do lock_value "$key" >/dev/null; done
VERSION="$(lock_value version)"; ARCHIVE="$(lock_value archive)"; URL="$(lock_value url)"; SHA512="$(lock_value sha512)"
[[ "$VERSION" == 9.1.0 && "$ARCHIVE" == "fmt-$VERSION.tar.gz" && "$URL" == "https://mirrors.kodi.tv/build-deps/sources/$ARCHIVE" && "$SHA512" =~ ^[[:xdigit:]]{128}$ ]] || { echo "Verrou Fmt incohérent." >&2; exit 1; }
[[ -n "$SDK_ROOT" ]] || { echo "ORBIS_SDK_BUNDLE est obligatoire." >&2; exit 2; }
SDK_ROOT="$(realpath -e "$SDK_ROOT")"
[[ -e "$SDK_ROOT/toolchain/orbis-sdk.cmake" && -e "$SDK_ROOT/sdk/lib/crt1.o" ]] || { echo "Bundle OrbisSDK incomplet." >&2; exit 1; }
for tool in curl sha512sum tar cmake ninja clang++ readelf sha256sum git; do command -v "$tool" >/dev/null || { echo "Outil absent : $tool" >&2; exit 2; }; done
DEPS_PREFIX="$(mkdir -p "$DEPS_PREFIX" && realpath -e "$DEPS_PREFIX")"
[[ "$DEPS_PREFIX" != "$SDK_ROOT" && "$DEPS_PREFIX" != "$SDK_ROOT/"* ]] || { echo "Préfixe dépendances situé dans le SDK." >&2; exit 1; }
export ORBIS_DEPS_PREFIX="$DEPS_PREFIX"
bash "$SCRIPT_DIR/prepare-orbis-deps.sh"
CACHE="$PROJECT_ROOT/build/sources"; ARCHIVE_PATH="$CACHE/$ARCHIVE"; SOURCE="$CACHE/fmt-$VERSION"
PATCH_FILE="$PROJECT_ROOT/toolchain/patches/fmt/0001-disambiguate-integral-chrono-isfinite.patch"
[[ -s "$PATCH_FILE" ]] || { echo "Patch de compatibilité Fmt absent." >&2; exit 1; }
PATCH_SHA256="$(sha256sum "$PATCH_FILE" | cut -d" " -f1)"
PATCH_ID="${PATCH_SHA256:0:12}"
WORK="$DEPS_PREFIX/work/fmt-orbis-$HOST_TOOLCHAIN_ID-$PATCH_ID"; BUILD="$WORK/build"; SMOKE="$WORK/smoke"; LOG="$DEPS_PREFIX/logs"
mkdir -p "$CACHE" "$WORK" "$LOG"
verify() { local actual; actual="$(sha512sum "$1" | awk '{print $1}')"; [[ "$actual" == "$SHA512" ]] || { echo "SHA-512 Fmt incorrect : $actual" >&2; return 1; }; }
if [[ -f "$ARCHIVE_PATH" ]]; then verify "$ARCHIVE_PATH"; else
  curl --fail --location --retry 2 --connect-timeout 15 --max-time 180 "$URL" -o "$ARCHIVE_PATH.part"
  verify "$ARCHIVE_PATH.part"; mv "$ARCHIVE_PATH.part" "$ARCHIVE_PATH"
fi
if [[ -d "$SOURCE" ]]; then
  [[ -f "$SOURCE/.source-sha512" && "$(cat "$SOURCE/.source-sha512")" == "$SHA512" ]] || { echo "Provenance des sources Fmt invalide." >&2; exit 1; }
else
  TEMP="$SOURCE.part.$$"; mkdir -p "$TEMP"; tar -xzf "$ARCHIVE_PATH" --strip-components=1 -C "$TEMP"
  [[ -s "$TEMP/CMakeLists.txt" && -s "$TEMP/include/fmt/format.h" ]] || { echo "Archive Fmt incomplète." >&2; exit 1; }
  printf '%s\n' "$SHA512" > "$TEMP/.source-sha512"; mv "$TEMP" "$SOURCE"
fi
PATCH_MARKER="$SOURCE/.project-patch-sha256"
if [[ -f "$PATCH_MARKER" ]]; then
  [[ "$(cat "$PATCH_MARKER")" == "$PATCH_SHA256" ]] || { echo "Empreinte du patch Fmt différente." >&2; exit 1; }
  git -C "$PROJECT_ROOT" apply --reverse --check --directory="build/sources/fmt-$VERSION" "$PATCH_FILE"
else
  git -C "$PROJECT_ROOT" apply --check --directory="build/sources/fmt-$VERSION" "$PATCH_FILE"
  git -C "$PROJECT_ROOT" apply --directory="build/sources/fmt-$VERSION" "$PATCH_FILE"
  printf "%s\n" "$PATCH_SHA256" > "$PATCH_MARKER"
fi
INPUTS="$WORK/build-inputs.txt"; EXPECTED="source=$SOURCE
sha512=$SHA512
patch_sha256=$PATCH_SHA256
sdk=$SDK_ROOT
prefix=$DEPS_PREFIX
host_toolchain=$HOST_TOOLCHAIN_ID"
if [[ -d "$BUILD" ]]; then
  [[ -f "$INPUTS" && "$(cat "$INPUTS")" == "$EXPECTED" ]] || { echo "Cache Fmt lié à d'autres entrées." >&2; exit 1; }
elif [[ -e "$BUILD" ]]; then echo "Cache Fmt invalide." >&2; exit 1
else mkdir -p "$BUILD"; printf '%s' "$EXPECTED" > "$INPUTS"; fi
JOBS="$(printenv JOBS || nproc)"
[[ "$JOBS" =~ ^[1-9][0-9]*$ ]] || { echo "JOBS doit être un entier positif." >&2; exit 2; }
cmake -S "$SOURCE" -B "$BUILD" -G Ninja \
  -DCMAKE_TOOLCHAIN_FILE="$PROJECT_ROOT/toolchain/cmake/orbis-sdk-base.cmake" \
  -DORBIS_SDK_BUNDLE_ROOT="$SDK_ROOT" -DORBIS_DEPS_PREFIX="$DEPS_PREFIX" \
  -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX="$DEPS_PREFIX" -DCMAKE_INSTALL_LIBDIR=lib \
  -DCMAKE_CXX_STANDARD=17 -DCMAKE_CXX_EXTENSIONS=OFF -DBUILD_SHARED_LIBS=OFF \
  -DFMT_DOC=OFF -DFMT_INSTALL=ON -DFMT_TEST=OFF 2>&1 | tee "$LOG/fmt-configure.log"
for option in BUILD_SHARED_LIBS:BOOL=OFF FMT_DOC:BOOL=OFF FMT_INSTALL:BOOL=ON FMT_TEST:BOOL=OFF; do
  grep -Fxq "$option" "$BUILD/CMakeCache.txt" || { echo "Option CMake incorrecte : $option" >&2; exit 1; }
done
cmake --build "$BUILD" --target fmt --parallel "$JOBS" 2>&1 | tee "$LOG/fmt-build.log"
cmake --install "$BUILD" 2>&1 | tee "$LOG/fmt-install.log"
LIB="$DEPS_PREFIX/lib/libfmt.a"; HEADER="$DEPS_PREFIX/include/fmt/format.h"; CONFIG="$DEPS_PREFIX/lib/cmake/fmt/fmt-config.cmake"
for file in "$LIB" "$HEADER" "$CONFIG"; do [[ -s "$file" ]] || { echo "Artefact Fmt absent : $file" >&2; exit 1; }; done
if find "$DEPS_PREFIX/lib" -maxdepth 1 -type f -name 'libfmt.so*' | grep -q .; then echo "Bibliothèque Fmt partagée inattendue." >&2; exit 1; fi
cmake -S "$PROJECT_ROOT/toolchain/tests/fmt-orbis-smoke" -B "$SMOKE" -G Ninja \
  -DCMAKE_TOOLCHAIN_FILE="$PROJECT_ROOT/toolchain/cmake/orbis-sdk-base.cmake" \
  -DORBIS_SDK_BUNDLE_ROOT="$SDK_ROOT" -DORBIS_DEPS_PREFIX="$DEPS_PREFIX" 2>&1 | tee "$LOG/fmt-smoke-configure.log"
cmake --build "$SMOKE" --parallel "$JOBS" 2>&1 | tee "$LOG/fmt-smoke-build.log"
readelf -h "$SMOKE/fmt-orbis-smoke" | grep -E 'Machine:[[:space:]]+Advanced Micro Devices X86-64' >/dev/null
readelf -d "$SMOKE/fmt-orbis-smoke" | grep -F '[libkernel.so]' >/dev/null
printf 'Fmt %s\nBibliothèque : %s octets\nSHA-256 : %s\nHeaders : %s\nSmoke ELF : %s\n' "$VERSION" "$(stat -c '%s' "$LIB")" "$(sha256sum "$LIB" | awk '{print $1}')" "$HEADER" "$SMOKE/fmt-orbis-smoke" | tee "$LOG/fmt-summary.txt"
