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
for tool in cmake ninja clang llvm-ar llvm-ranlib ld.lld readelf llvm-nm awk; do
  if ! command -v "$tool" >/dev/null 2>&1; then
    printf 'Erreur : outil requis introuvable : %s.\n' "$tool" >&2
    exit 2
  fi
done

BUILD_DIR="$PROJECT_ROOT/build/experiments/orbis-egl-zink-smoke-radv-linkfix"
mkdir -p "$BUILD_DIR"
cmake -S "$PROJECT_ROOT/toolchain/tests/orbis-egl-zink-smoke" -B "$BUILD_DIR/build" -G Ninja \
  -DCMAKE_TOOLCHAIN_FILE="$PROJECT_ROOT/toolchain/cmake/orbis-sdk-base.cmake" \
  -DORBIS_SDK_BUNDLE_ROOT="$SDK_ROOT" 2>&1 | tee "$BUILD_DIR/configure.log"
cmake --build "$BUILD_DIR/build" --verbose 2>&1 | tee "$BUILD_DIR/build.log"

artifact="$BUILD_DIR/build/orbis-egl-zink-smoke"
readelf -h "$artifact" | grep -Eq 'Type:.*DYN.*Position-Independent Executable file'
for dependency in libSceGnmDriver.so libSceVideoOut.so libkernel.so; do
  readelf -d "$artifact" | grep -Fq "[$dependency]"
done
symbols="$(llvm-nm "$artifact")"
for symbol in eglGetDisplay eglInitialize eglCreateWindowSurface eglSwapBuffers glGetString glFinish dri2_initialize_orbis zink_create_screen vk_icdGetInstanceProcAddr wsi_orbis_scanout_create sceKernelUsleep; do
  grep -Fq "$symbol" <<< "$symbols"
done

# RADV's generated dispatch table uses weak references. Ensure the implementation
# reached through vk_tramp_GetPhysicalDeviceProperties2 was extracted from the ICD.
if llvm-nm -u "$artifact" | awk '$NF == "vk_common_GetPhysicalDeviceProperties2" { found = 1 } END { exit !found }'; then
  printf 'Erreur : vk_common_GetPhysicalDeviceProperties2 reste non résolu dans RADV.\n' >&2
  exit 1
fi
if ! llvm-nm --defined-only "$artifact" | awk '$NF == "vk_common_GetPhysicalDeviceProperties2" { found = 1 } END { exit !found }'; then
  printf 'Erreur : la définition RADV de vk_common_GetPhysicalDeviceProperties2 est absente.\n' >&2
  exit 1
fi

printf 'Succès : ELF EGL/GLES lié avec les composants Orbis Zink/RADV attendus.\n'
printf 'ELF : %s\n' "$artifact"
printf 'PKG bootable (EBoot) : %s\n' "$BUILD_DIR/build/eboot.bin"
printf 'Journaux : %s/configure.log et %s/build.log\n' "$BUILD_DIR" "$BUILD_DIR"
printf 'Limite : seul un test sur PS4 confirmera le contexte EGL, GL_RENDERER et le rendu affiché.\n'
