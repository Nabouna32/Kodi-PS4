#!/usr/bin/env bash
set -Eeuo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
PROJECT_ROOT="$(cd -- "${SCRIPT_DIR}/../.." && pwd -P)"
SDK_ROOT="${ORBIS_SDK_BUNDLE:-${ORBIS_SDK_BUNDLE_ROOT:-}}"

if [[ -z "$SDK_ROOT" ]]; then
  printf 'Erreur : définissez ORBIS_SDK_BUNDLE vers la racine du bundle orbis-sdk-v1.\n' >&2
  exit 2
fi
SDK_ROOT="$(realpath -e -- "$SDK_ROOT")"
for tool in cmake ninja clang llvm-ar llvm-ranlib ld.lld readelf llvm-nm; do
  if ! command -v "$tool" >/dev/null 2>&1; then
    printf 'Erreur : outil requis introuvable : %s.\n' "$tool" >&2
    exit 2
  fi
done

BUILD_DIR="$PROJECT_ROOT/build/experiments/orbis-egl-zink-smoke"
mkdir -p "$BUILD_DIR"
cmake -S "$PROJECT_ROOT/toolchain/tests/orbis-egl-zink-smoke" -B "$BUILD_DIR/build" -G Ninja \
  -DCMAKE_TOOLCHAIN_FILE="$PROJECT_ROOT/toolchain/cmake/orbis-sdk-kodi.cmake" \
  -DORBIS_SDK_BUNDLE_ROOT="$SDK_ROOT" 2>&1 | tee "$BUILD_DIR/configure.log"
cmake --build "$BUILD_DIR/build" --verbose 2>&1 | tee "$BUILD_DIR/build.log"

artifact="$BUILD_DIR/build/orbis-egl-zink-smoke"
readelf -h "$artifact" | grep -Eq 'Type:.*DYN.*Position-Independent Executable file'
for dependency in libSceGnmDriver.so libSceVideoOut.so libkernel.so; do
  readelf -d "$artifact" | grep -Fq "[$dependency]"
done
symbols="$(llvm-nm "$artifact")"
for symbol in eglGetDisplay eglInitialize eglCreateWindowSurface eglSwapBuffers glGetString dri2_initialize_orbis zink_create_screen vk_icdGetInstanceProcAddr wsi_orbis_scanout_create; do
  grep -Fq "$symbol" <<< "$symbols"
done

printf 'Succès : ELF EGL/GLES lié avec les composants Orbis Zink/RADV attendus.\n'
printf 'ELF : %s\n' "$artifact"
printf 'PKG bootable (EBoot) : %s\n' "$BUILD_DIR/build/eboot.bin"
printf 'Journaux : %s/configure.log et %s/build.log\n' "$BUILD_DIR" "$BUILD_DIR"
printf 'Limite : seul un test sur PS4 confirmera le contexte EGL, GL_RENDERER et le rendu affiché.\n'
