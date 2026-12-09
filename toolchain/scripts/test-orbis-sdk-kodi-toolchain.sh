#!/usr/bin/env bash
set -Eeuo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
PROJECT_ROOT="$(cd -- "${SCRIPT_DIR}/../.." && pwd -P)"
SDK_ROOT="${ORBIS_SDK_BUNDLE:-${ORBIS_SDK_BUNDLE_ROOT:-}}"
DEPENDS_PATH="${KODI_DEPENDS_PATH:-${PROJECT_ROOT}/build/dependencies/kodi-omega/x86_64-pc-freebsd12-release}"
NATIVEPREFIX="${KODI_NATIVE_PREFIX:-${PROJECT_ROOT}/build/dependencies/kodi-omega/x86_64-linux-gnu-native}"

if [[ -z "$SDK_ROOT" ]]; then
  printf 'Erreur : définissez ORBIS_SDK_BUNDLE vers la racine du bundle orbis-sdk-v1.\n' >&2
  exit 2
fi
if ! SDK_ROOT="$(realpath -e -- "$SDK_ROOT")"; then
  printf 'Erreur : bundle orbis-sdk-v1 introuvable : %s\n' "$SDK_ROOT" >&2
  exit 2
fi
for directory in "$DEPENDS_PATH" "$NATIVEPREFIX"; do
  if [[ ! -d "$directory" ]]; then
    printf 'Erreur : préfixe de dépendances Kodi absent : %s. Lancez tools/depends/configure avant ce test.\n' "$directory" >&2
    exit 2
  fi
done
for required_file in "$DEPENDS_PATH/share/Toolchain.cmake" "$NATIVEPREFIX/share/Toolchain-Native.cmake"; do
  if [[ ! -f "$required_file" ]]; then
    printf 'Erreur : configuration Kodi incomplète, fichier absent : %s\n' "$required_file" >&2
    exit 2
  fi
done
for tool in cmake ninja clang++ readelf; do
  if ! command -v "$tool" >/dev/null 2>&1; then
    printf 'Erreur : outil requis introuvable : %s.\n' "$tool" >&2
    exit 2
  fi
done

BUILD_DIR="$PROJECT_ROOT/build/experiments/orbis-sdk-kodi-toolchain-smoke"
mkdir -p "$BUILD_DIR"
export ORBIS_SDK_BUNDLE="$SDK_ROOT"

cmake -S "$PROJECT_ROOT/toolchain/tests/orbis-sdk-kodi-smoke" -B "$BUILD_DIR/build" -G Ninja \
  -DCMAKE_MAKE_PROGRAM="$(command -v ninja)" \
  -DCMAKE_TOOLCHAIN_FILE="$PROJECT_ROOT/toolchain/cmake/orbis-sdk-kodi.cmake" \
  -DORBIS_SDK_BUNDLE_ROOT="$SDK_ROOT" \
  -DDEPENDS_PATH="$DEPENDS_PATH" \
  -DNATIVEPREFIX="$NATIVEPREFIX" \
  -DAPP_RENDER_SYSTEM=gles -DCMAKE_EXPORT_COMPILE_COMMANDS=ON 2>&1 | tee "$BUILD_DIR/configure.log"
cmake --build "$BUILD_DIR/build" --verbose 2>&1 | tee "$BUILD_DIR/build.log"

artifact="$BUILD_DIR/build/orbis-sdk-kodi-abi-smoke"
readelf -h "$artifact" | grep -Eq 'Type:.*DYN.*Position-Independent Executable file'
readelf -p .interp "$artifact" | grep -Fq '/libexec/ld-elf.so.1'
grep -Fq -- '-fshort-wchar' "$BUILD_DIR/build/compile_commands.json"

OVERLAY_BUILD_DIR="$BUILD_DIR/overlay"
mkdir -p "$OVERLAY_BUILD_DIR"
cmake -S "$PROJECT_ROOT/toolchain/tests/orbis-kodi-overlay-smoke" -B "$OVERLAY_BUILD_DIR/build" -G Ninja \
  -DCMAKE_MAKE_PROGRAM="$(command -v ninja)" \
  -DCMAKE_TOOLCHAIN_FILE="$PROJECT_ROOT/toolchain/cmake/orbis-sdk-kodi.cmake" \
  -DORBIS_SDK_BUNDLE_ROOT="$SDK_ROOT" \
  -DDEPENDS_PATH="$DEPENDS_PATH" \
  -DNATIVEPREFIX="$NATIVEPREFIX" \
  -DAPP_RENDER_SYSTEM=gles 2>&1 | tee "$OVERLAY_BUILD_DIR/configure.log"
rm -f "$OVERLAY_BUILD_DIR/build/orbis-kodi-overlay-smoke"
cmake --build "$OVERLAY_BUILD_DIR/build" --verbose 2>&1 | tee "$OVERLAY_BUILD_DIR/build.log"
overlay_artifact="$OVERLAY_BUILD_DIR/build/orbis-kodi-overlay-smoke"
readelf -h "$overlay_artifact" | grep -Eq 'Type:.*DYN.*Position-Independent Executable file'
readelf -p .interp "$overlay_artifact" | grep -Fq '/libexec/ld-elf.so.1'
grep -Fq -- '-Wl,--whole-archive' "$OVERLAY_BUILD_DIR/build.log"
grep -Fq 'libvulkan_radeon.a' "$OVERLAY_BUILD_DIR/build.log"
grep -Fq -- '-Wl,--allow-multiple-definition' "$OVERLAY_BUILD_DIR/build.log"
grep -Fq 'Kodi PS4 renderer: GLES2 via Mesa EGL/Zink/RADV; RADV ICD linked whole-archive' "$OVERLAY_BUILD_DIR/configure.log"
if grep -Fq 'vkloader' "$OVERLAY_BUILD_DIR/build.log"; then
  printf 'Erreur : le shim vkloader ne doit pas être lié au renderer Zink.\n' >&2
  exit 1
fi

if cmake -S "$PROJECT_ROOT/toolchain/tests/orbis-sdk-kodi-smoke" -B "$BUILD_DIR/reject-desktop-gl" -G Ninja \
    -DCMAKE_MAKE_PROGRAM="$(command -v ninja)" \
    -DCMAKE_TOOLCHAIN_FILE="$PROJECT_ROOT/toolchain/cmake/orbis-sdk-kodi.cmake" \
    -DORBIS_SDK_BUNDLE_ROOT="$SDK_ROOT" \
    -DDEPENDS_PATH="$DEPENDS_PATH" \
    -DNATIVEPREFIX="$NATIVEPREFIX" \
    -DAPP_RENDER_SYSTEM=gl > "$BUILD_DIR/reject-desktop-gl.log" 2>&1; then
  printf 'Erreur : le frontend desktop GL a été accepté alors que le bundle ne le fournit pas.\n' >&2
  exit 1
fi
grep -Fq 'GLES2 frontend only' "$BUILD_DIR/reject-desktop-gl.log"

printf 'Succès : toolchain Kodi FreeBSD/Orbis, ABI C++ 16 bits, lien EGL/GLES/RADV et garde GLES2 validés.\n'
printf 'ELF : %s\n' "$artifact"
printf 'Journaux : %s/configure.log, %s/build.log, %s/overlay/ et %s/reject-desktop-gl.log\n' "$BUILD_DIR" "$BUILD_DIR" "$BUILD_DIR" "$BUILD_DIR"
printf 'Limite : ce smoke test ne compile pas encore Kodi lui-même et ne remplace pas un test sur PS4.\n'
