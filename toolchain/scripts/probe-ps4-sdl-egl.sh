#!/usr/bin/env bash
set -Eeuo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
PROJECT_ROOT="$(cd -- "${SCRIPT_DIR}/../.." && pwd -P)"

if [[ -z "${OO_PS4_TOOLCHAIN:-}" ]]; then
  printf 'Erreur : définissez OO_PS4_TOOLCHAIN vers la racine du SDK OpenOrbis 0.5.4.\n' >&2
  exit 2
fi

SDK_ROOT="$(realpath -e -- "${OO_PS4_TOOLCHAIN}")"
CXX="${KODI_PS4_CXX:-clang++}"
LD="${KODI_PS4_LD:-ld.lld}"
READELF="${KODI_PS4_READELF:-readelf}"

for tool in "$CXX" "$LD" "$READELF" realpath; do
  if ! command -v "$tool" >/dev/null 2>&1; then
    printf 'Erreur : outil requis introuvable : %s\n' "$tool" >&2
    exit 2
  fi
done

required_files=(
  "$SDK_ROOT/include/SDL2/SDL.h"
  "$SDK_ROOT/include/SDL2/SDL_opengles2.h"
  "$SDK_ROOT/lib/libSDL2.a"
  "$SDK_ROOT/lib/libScePigletv2VSH.so"
  "$SDK_ROOT/lib/libSceAudioOut.so"
  "$SDK_ROOT/lib/libScePad.so"
  "$SDK_ROOT/lib/libSceVideoOut.so"
  "$SDK_ROOT/lib/libSceUserService.so"
  "$SDK_ROOT/lib/libSceImeDialog.so"
  "$SDK_ROOT/lib/libSceSysmodule.so"
  "$SDK_ROOT/lib/crt1.o"
  "$SDK_ROOT/link.x"
)

for file in "${required_files[@]}"; do
  if [[ ! -f "$file" ]]; then
    printf 'Erreur : fichier SDK requis absent : %s\n' "$file" >&2
    exit 2
  fi
done

BUILD_DIR="$PROJECT_ROOT/build/experiments/ps4-sdl-egl-probe"
mkdir -p "$BUILD_DIR"

cat > "$BUILD_DIR/main.cpp" <<'CPP'
#include <SDL.h>
#include <SDL_opengles2.h>

int main(int argc, char** argv)
{
  if (SDL_Init(SDL_INIT_VIDEO | SDL_INIT_AUDIO | SDL_INIT_JOYSTICK) != 0)
    return 1;

  SDL_Window* window = SDL_CreateWindow("Kodi PS4 probe", SDL_WINDOWPOS_UNDEFINED,
                                        SDL_WINDOWPOS_UNDEFINED, 1280, 720,
                                        SDL_WINDOW_OPENGL | SDL_WINDOW_FULLSCREEN);
  if (!window)
    return 2;

  SDL_GLContext context = SDL_GL_CreateContext(window);
  if (!context)
    return 3;

  const GLubyte* version = glGetString(GL_VERSION);
  SDL_GL_SwapWindow(window);
  SDL_GL_DeleteContext(context);
  SDL_DestroyWindow(window);
  SDL_Quit();
  return version ? 0 : 4;
}
CPP

printf 'Compilateur : '
"$CXX" --version | head -n 1
printf 'SDK OpenOrbis : %s\n' "$SDK_ROOT"

"$CXX" --target=x86_64-pc-freebsd12-elf --sysroot="$SDK_ROOT" \
  -fPIC -funwind-tables \
  -isystem "$SDK_ROOT/include" \
  -isystem "$SDK_ROOT/include/c++/v1" \
  -I"$SDK_ROOT/include/SDL2" \
  -c "$BUILD_DIR/main.cpp" -o "$BUILD_DIR/main.o"

"$LD" -m elf_x86_64 -pie --script "$SDK_ROOT/link.x" --eh-frame-hdr \
  -L"$SDK_ROOT/lib" "$BUILD_DIR/main.o" -o "$BUILD_DIR/probe.elf" \
  -lSDL2 -lScePigletv2VSH -lSceAudioOut -lScePad -lSceVideoOut \
  -lSceUserService -lSceImeDialog -lSceSysmodule -lc -lkernel -lc++ \
  "$SDK_ROOT/lib/crt1.o"

"$READELF" -h "$BUILD_DIR/probe.elf" | grep -q 'Type:.*DYN'
"$READELF" -h "$BUILD_DIR/probe.elf" | grep -q 'Machine:.*X86-64'
for library in libScePigletv2VSH.so libSceAudioOut.so libScePad.so libSceVideoOut.so; do
  "$READELF" -d "$BUILD_DIR/probe.elf" | grep -Fq "[$library]" || {
    printf 'Erreur : dépendance dynamique absente : %s\n' "$library" >&2
    exit 1
  }
done

printf 'Succès : ELF PS4 PIE compilé et lié avec SDL2 / Piglet / OpenOrbis.\n'
printf 'Artefact : %s\n' "$BUILD_DIR/probe.elf"
printf 'Limite : ce test ne lance pas le programme sur une console PS4.\n'
