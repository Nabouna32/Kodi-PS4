#!/usr/bin/env bash
set -Eeuo pipefail
SCRIPT_DIR="$(cd -- "$(dirname -- "$0")" && pwd -P)"
PROJECT_ROOT="$(cd -- "$SCRIPT_DIR/../.." && pwd -P)"
source "$SCRIPT_DIR/host-tools-env.sh"
LOCK_FILE="$PROJECT_ROOT/toolchain/rapidjson-1.1.0.lock"
SDK_ROOT="$(printenv ORBIS_SDK_BUNDLE || true)"
DEPS_PREFIX="${ORBIS_DEPS_PREFIX:-$PROJECT_ROOT/build/deps-orbis}"
lock_value() { awk -F= -v key="$1" '$1 == key {n++; v=substr($0,index($0,"=")+1)} END {if(n!=1 || v=="") exit 1; print v}' "$LOCK_FILE"; }
for key in version archive url sha512 patchset_sha256 kodi_commit; do lock_value "$key" >/dev/null; done
VERSION="$(lock_value version)"; ARCHIVE="$(lock_value archive)"; URL="$(lock_value url)"; SHA512="$(lock_value sha512)"; PATCH_HASH="$(lock_value patchset_sha256)"; KODI_COMMIT="$(lock_value kodi_commit)"
[[ "$VERSION" == 1.1.0 && "$ARCHIVE" == "rapidjson-$VERSION.tar.gz" && "$URL" == "https://mirrors.kodi.tv/build-deps/sources/$ARCHIVE" && "$SHA512" =~ ^[[:xdigit:]]{128}$ && "$PATCH_HASH" =~ ^[[:xdigit:]]{64}$ && "$KODI_COMMIT" =~ ^[[:xdigit:]]{40}$ ]] || { echo "Verrou RapidJSON incohérent." >&2; exit 1; }
[[ -n "$SDK_ROOT" ]] || { echo "ORBIS_SDK_BUNDLE est obligatoire." >&2; exit 2; }
SDK_ROOT="$(realpath -e "$SDK_ROOT")"
[[ -f "$SDK_ROOT/toolchain/orbis-sdk.cmake" && -f "$SDK_ROOT/sdk/lib/crt1.o" ]] || { echo "Bundle OrbisSDK incomplet." >&2; exit 1; }
for tool in curl sha512sum sha256sum tar patch cmake ninja clang++ readelf; do command -v "$tool" >/dev/null || { echo "Outil absent : $tool" >&2; exit 2; }; done
DEPS_PREFIX="$(mkdir -p "$DEPS_PREFIX" && realpath -e "$DEPS_PREFIX")"
[[ "$DEPS_PREFIX" != "$SDK_ROOT" && "$DEPS_PREFIX" != "$SDK_ROOT/"* ]] || { echo "Préfixe dépendances situé dans le SDK." >&2; exit 1; }
export ORBIS_DEPS_PREFIX="$DEPS_PREFIX"
bash "$SCRIPT_DIR/prepare-orbis-deps.sh"
CACHE="$PROJECT_ROOT/build/sources"; ARCHIVE_PATH="$CACHE/$ARCHIVE"; SOURCE="$CACHE/rapidjson-$VERSION"
WORK="$DEPS_PREFIX/work/rapidjson-orbis-$HOST_TOOLCHAIN_ID"; BUILD="$WORK/build"; SMOKE="$WORK/smoke"; LOG="$DEPS_PREFIX/logs"
PATCH_DIR="$PROJECT_ROOT/toolchain/patches/rapidjson"
mkdir -p "$CACHE" "$WORK" "$LOG"
verify_archive() { local actual; actual="$(sha512sum "$1" | awk '{print $1}')"; [[ "$actual" == "$SHA512" ]] || { echo "SHA-512 RapidJSON incorrect : $actual" >&2; return 1; }; }
ACTUAL_PATCH_HASH="$(cat "$PATCH_DIR"/*.patch | sha256sum | awk '{print $1}')"
[[ "$ACTUAL_PATCH_HASH" == "$PATCH_HASH" ]] || { echo "Empreinte du jeu de patches RapidJSON incorrecte : $ACTUAL_PATCH_HASH" >&2; exit 1; }
if [[ -f "$ARCHIVE_PATH" ]]; then verify_archive "$ARCHIVE_PATH"; else
  curl --fail --location --retry 2 --connect-timeout 15 --max-time 180 "$URL" -o "$ARCHIVE_PATH.part"
  verify_archive "$ARCHIVE_PATH.part"; mv "$ARCHIVE_PATH.part" "$ARCHIVE_PATH"
fi
if [[ -d "$SOURCE" ]]; then
  [[ -f "$SOURCE/.source-sha512" && "$(cat "$SOURCE/.source-sha512")" == "$SHA512" ]] || { echo "Provenance des sources RapidJSON invalide." >&2; exit 1; }
else
  TEMP="$SOURCE.part.$$"; mkdir -p "$TEMP"; tar -xzf "$ARCHIVE_PATH" --strip-components=1 -C "$TEMP"
  [[ -s "$TEMP/CMakeLists.txt" && -s "$TEMP/include/rapidjson/rapidjson.h" ]] || { echo "Archive RapidJSON incomplète." >&2; exit 1; }
  printf '%s\n' "$SHA512" > "$TEMP/.source-sha512"; mv "$TEMP" "$SOURCE"
fi
PATCHES=("$PATCH_DIR/0001-remove-host-native-flags.patch" "$PATCH_DIR/0002-canonical-cmake-install-path.patch" "$PATCH_DIR/0003-optional-docs-examples.patch")
PATCH_MARKER="$SOURCE/.orbis-patchset-$PATCH_HASH"
if [[ -f "$PATCH_MARKER" ]]; then
  for patch_file in "${PATCHES[@]}"; do patch -d "$SOURCE" -R -p1 --dry-run < "$patch_file" >/dev/null || { echo "Sources RapidJSON modifiées hors du jeu de patches : $patch_file" >&2; exit 1; }; done
else
  for patch_file in "${PATCHES[@]}"; do patch -d "$SOURCE" -p1 --dry-run < "$patch_file" >/dev/null || { echo "Patch RapidJSON non applicable : $patch_file" >&2; exit 1; }; done
  for patch_file in "${PATCHES[@]}"; do patch -d "$SOURCE" -p1 < "$patch_file"; done
  touch "$PATCH_MARKER"
fi
INPUTS="$WORK/build-inputs.txt"; EXPECTED="source=$SOURCE
sha512=$SHA512
patchset=$PATCH_HASH
sdk=$SDK_ROOT
prefix=$DEPS_PREFIX
host_toolchain=$HOST_TOOLCHAIN_ID"
if [[ -d "$BUILD" ]]; then [[ -f "$INPUTS" && "$(cat "$INPUTS")" == "$EXPECTED" ]] || { echo "Cache RapidJSON lié à d'autres entrées." >&2; exit 1; }
elif [[ -e "$BUILD" ]]; then echo "Cache RapidJSON invalide." >&2; exit 1
else mkdir -p "$BUILD"; printf '%s' "$EXPECTED" > "$INPUTS"; fi
JOBS="$(printenv JOBS || nproc)"; [[ "$JOBS" =~ ^[1-9][0-9]*$ ]] || { echo "JOBS doit être un entier positif." >&2; exit 2; }
cmake -S "$SOURCE" -B "$BUILD" -G Ninja \
  -DCMAKE_TOOLCHAIN_FILE="$PROJECT_ROOT/toolchain/cmake/orbis-sdk-base.cmake" \
  -DORBIS_SDK_BUNDLE_ROOT="$SDK_ROOT" -DORBIS_DEPS_PREFIX="$DEPS_PREFIX" \
  -DCMAKE_POLICY_VERSION_MINIMUM=3.5 -DCMAKE_BUILD_TYPE=Release \
  -DCMAKE_INSTALL_PREFIX="$DEPS_PREFIX" \
  -DRAPIDJSON_HAS_STDSTRING=ON -DRAPIDJSON_BUILD_DOC=OFF \
  -DRAPIDJSON_BUILD_EXAMPLES=OFF -DRAPIDJSON_BUILD_TESTS=OFF \
  -DRAPIDJSON_BUILD_THIRDPARTY_GTEST=OFF 2>&1 | tee "$LOG/rapidjson-configure.log"
for option in RAPIDJSON_HAS_STDSTRING:BOOL=ON RAPIDJSON_BUILD_DOC:BOOL=OFF RAPIDJSON_BUILD_EXAMPLES:BOOL=OFF RAPIDJSON_BUILD_TESTS:BOOL=OFF RAPIDJSON_BUILD_THIRDPARTY_GTEST:BOOL=OFF; do grep -Fxq "$option" "$BUILD/CMakeCache.txt" || { echo "Option CMake incorrecte : $option" >&2; exit 1; }; done
cmake --build "$BUILD" --parallel "$JOBS" 2>&1 | tee "$LOG/rapidjson-build.log"
cmake --install "$BUILD" 2>&1 | tee "$LOG/rapidjson-install.log"
HEADER="$DEPS_PREFIX/include/rapidjson/rapidjson.h"; CONFIG="$DEPS_PREFIX/lib/cmake/RapidJSON/RapidJSONConfig.cmake"; VERSION_FILE="$DEPS_PREFIX/lib/cmake/RapidJSON/RapidJSONConfigVersion.cmake"
for file in "$HEADER" "$CONFIG" "$VERSION_FILE"; do [[ -s "$file" ]] || { echo "Artefact RapidJSON absent : $file" >&2; exit 1; }; done
grep -Fq 'set(RAPIDJSON_INCLUDE_DIRS' "$CONFIG" || { echo "Configuration RapidJSON sans RAPIDJSON_INCLUDE_DIRS." >&2; exit 1; }
cmake -S "$PROJECT_ROOT/toolchain/tests/rapidjson-orbis-smoke" -B "$SMOKE" -G Ninja \
  -DCMAKE_TOOLCHAIN_FILE="$PROJECT_ROOT/toolchain/cmake/orbis-sdk-base.cmake" \
  -DORBIS_SDK_BUNDLE_ROOT="$SDK_ROOT" -DORBIS_DEPS_PREFIX="$DEPS_PREFIX" 2>&1 | tee "$LOG/rapidjson-smoke-configure.log"
cmake --build "$SMOKE" --parallel "$JOBS" 2>&1 | tee "$LOG/rapidjson-smoke-build.log"
readelf -h "$SMOKE/rapidjson-orbis-smoke" | grep -E 'Machine:[[:space:]]+Advanced Micro Devices X86-64' >/dev/null
readelf -d "$SMOKE/rapidjson-orbis-smoke" | grep -F '[libkernel.so]' >/dev/null
printf 'RapidJSON %s\nHeaders : %s\nConfig CMake : %s\nSHA-256 headers : %s\nSmoke ELF : %s\n' "$VERSION" "$HEADER" "$CONFIG" "$(sha256sum "$HEADER" | awk '{print $1}')" "$SMOKE/rapidjson-orbis-smoke" | tee "$LOG/rapidjson-summary.txt"
