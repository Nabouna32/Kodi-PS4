#!/usr/bin/env bash
set -Eeuo pipefail
source "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)/host-tools-env.sh"

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
PROJECT_ROOT="$(cd -- "${SCRIPT_DIR}/../.." && pwd -P)"
DEPS_PREFIX="${ORBIS_DEPS_PREFIX:-${PROJECT_ROOT}/build/deps-orbis}"
MESON_CROSS_FILE="$DEPS_PREFIX/meson/orbis.ini"

for tool in cmake meson pkg-config python3; do
  if ! command -v "$tool" >/dev/null 2>&1; then
    printf 'Erreur : outil de test requis introuvable : %s\n' "$tool" >&2
    exit 2
  fi
done
if [[ ! -f "$MESON_CROSS_FILE" ]]; then
  printf 'Erreur : cross-file Meson Orbis absent : %s\n' "$MESON_CROSS_FILE" >&2
  exit 1
fi

WORK_DIR="$(mktemp -d)"
trap 'rm -rf -- "$WORK_DIR"' EXIT
TEST_PREFIX="$WORK_DIR/target-prefix"
HOST_PREFIX="$WORK_DIR/host-prefix"
FFMPEG_PREFIX="$WORK_DIR/ffmpeg-prefix"
PKG_CONFIG_HOST="$(command -v pkg-config)"
mkdir -p \
  "$TEST_PREFIX/bin" \
  "$TEST_PREFIX/include" \
  "$TEST_PREFIX/lib" \
  "$TEST_PREFIX/lib/pkgconfig" \
  "$TEST_PREFIX/lib/cmake/TargetOnly" \
  "$HOST_PREFIX/bin" \
  "$HOST_PREFIX/include" \
  "$HOST_PREFIX/lib" \
  "$HOST_PREFIX/lib/pkgconfig" \
  "$HOST_PREFIX/libdata/pkgconfig" \
  "$HOST_PREFIX/lib/cmake/HostOnly" \
  "$FFMPEG_PREFIX/lib" \
  "$FFMPEG_PREFIX/lib/pkgconfig"

cat > "$TEST_PREFIX/include/target-only.h" <<'EOF'
#define TARGET_ONLY_HEADER 1
EOF
cat > "$HOST_PREFIX/include/host-only.h" <<'EOF'
#define HOST_ONLY_HEADER 1
EOF
: > "$TEST_PREFIX/lib/libtarget-only.a"
: > "$HOST_PREFIX/lib/libhost-only.a"

cat > "$TEST_PREFIX/lib/pkgconfig/target-only.pc" <<EOF
prefix=$TEST_PREFIX
libdir=\${prefix}/lib
includedir=\${prefix}/include

Name: target-only
Description: isolated target-only test package
Version: 1.0
Libs: -L\${libdir} -ltarget-only
Cflags: -I\${includedir}
EOF

cat > "$HOST_PREFIX/libdata/pkgconfig/host-only.pc" <<EOF
prefix=$HOST_PREFIX
libdir=\${prefix}/lib

Name: host-only
Description: host-only test package that must never leak into Orbis
Version: 9.9
Libs: -L\${libdir} -lhost-only
EOF

: > "$FFMPEG_PREFIX/lib/libavcodec.a"
cat > "$FFMPEG_PREFIX/lib/pkgconfig/libavcodec.pc" <<EOF
prefix=$FFMPEG_PREFIX
libdir=\${prefix}/lib

Name: libavcodec
Description: isolated internal FFmpeg metadata fixture
Version: 60.31
Requires.private: target-only
Libs: -L\${libdir} -lavcodec
EOF

cat > "$TEST_PREFIX/bin/orbis-pkg-config" <<EOF
#!/usr/bin/env bash
set -Eeuo pipefail
source "$PROJECT_ROOT/build/host-tools/activate.sh"
unset PKG_CONFIG_PATH PKG_CONFIG_SYSROOT_DIR
export PKG_CONFIG_LIBDIR="$TEST_PREFIX/lib/pkgconfig"
exec "$PKG_CONFIG_HOST" "\$@"
EOF
chmod 755 "$TEST_PREFIX/bin/orbis-pkg-config"

cat > "$TEST_PREFIX/lib/cmake/TargetOnly/TargetOnlyConfig.cmake" <<'EOF'
set(TargetOnly_FOUND TRUE)
EOF
cat > "$HOST_PREFIX/lib/cmake/HostOnly/HostOnlyConfig.cmake" <<'EOF'
set(HostOnly_FOUND TRUE)
EOF
cat > "$HOST_PREFIX/bin/host-tool" <<'EOF'
#!/usr/bin/env sh
exit 0
EOF
chmod +x "$HOST_PREFIX/bin/host-tool"

cat > "$WORK_DIR/toolchain.cmake" <<EOF
set(CMAKE_SYSTEM_NAME Generic)
include("$PROJECT_ROOT/toolchain/cmake/orbis-deps.cmake")
EOF

cat > "$WORK_DIR/CMakeLists.txt" <<'EOF'
cmake_minimum_required(VERSION 3.20)
project(OrbisDependencyIsolation NONE)

find_package(TargetOnly CONFIG REQUIRED)
find_package(HostOnly CONFIG QUIET)
if(HostOnly_FOUND)
  message(FATAL_ERROR "CMake selected a host-only package for the Orbis target")
endif()

find_path(TARGET_ONLY_INCLUDE_DIR NAMES target-only.h REQUIRED)
if(NOT TARGET_ONLY_INCLUDE_DIR STREQUAL EXPECTED_TARGET_INCLUDE_DIR)
  message(FATAL_ERROR "CMake selected an unexpected target include directory: ${TARGET_ONLY_INCLUDE_DIR}")
endif()
find_path(HOST_ONLY_INCLUDE_DIR NAMES host-only.h)
if(HOST_ONLY_INCLUDE_DIR)
  message(FATAL_ERROR "CMake selected a host-only include directory")
endif()

find_library(TARGET_ONLY_LIBRARY NAMES target-only REQUIRED)
if(NOT TARGET_ONLY_LIBRARY STREQUAL EXPECTED_TARGET_LIBRARY)
  message(FATAL_ERROR "CMake selected an unexpected target library: ${TARGET_ONLY_LIBRARY}")
endif()
find_library(HOST_ONLY_LIBRARY NAMES host-only)
if(HOST_ONLY_LIBRARY)
  message(FATAL_ERROR "CMake selected a host-only library")
endif()

find_package(PkgConfig REQUIRED)
pkg_check_modules(TARGET_ONLY REQUIRED target-only)
pkg_check_modules(HOST_ONLY QUIET host-only)
if(HOST_ONLY_FOUND)
  message(FATAL_ERROR "FindPkgConfig selected a host-only package for Orbis")
endif()

find_program(HOST_TOOL NAMES host-tool REQUIRED)
if(NOT HOST_TOOL STREQUAL EXPECTED_HOST_TOOL)
  message(FATAL_ERROR "Host program lookup was redirected: ${HOST_TOOL}")
endif()

execute_process(
  COMMAND pkg-config --modversion target-only
  RESULT_VARIABLE TARGET_PKG_RESULT
  OUTPUT_VARIABLE TARGET_PKG_VERSION
  OUTPUT_STRIP_TRAILING_WHITESPACE)
if(NOT TARGET_PKG_RESULT EQUAL 0 OR NOT TARGET_PKG_VERSION STREQUAL "1.0")
  message(FATAL_ERROR "pkg-config did not find the target-only package")
endif()

execute_process(
  COMMAND pkg-config --exists host-only
  RESULT_VARIABLE HOST_PKG_RESULT)
if(HOST_PKG_RESULT EQUAL 0)
  message(FATAL_ERROR "pkg-config selected a host-only package for the Orbis target")
endif()
EOF

if env -u ORBIS_DEPS_PREFIX cmake -P "$PROJECT_ROOT/toolchain/cmake/orbis-deps.cmake" >"$WORK_DIR/missing-prefix.log" 2>&1; then
  printf 'Erreur : le helper CMake a accepté un préfixe Orbis absent.\n' >&2
  exit 1
fi

PKG_CONFIG_PATH="$HOST_PREFIX/lib/pkgconfig" \
PKG_CONFIG_LIBDIR="$HOST_PREFIX/lib/pkgconfig:$HOST_PREFIX/libdata/pkgconfig" \
cmake -S "$WORK_DIR" -B "$WORK_DIR/cmake-build" \
  -G Ninja \
  -DCMAKE_TOOLCHAIN_FILE="$WORK_DIR/toolchain.cmake" \
  -DORBIS_DEPS_PREFIX="$TEST_PREFIX" \
  -DCMAKE_PREFIX_PATH="$HOST_PREFIX" \
  -DCMAKE_PROGRAM_PATH="$HOST_PREFIX/bin" \
  -DEXPECTED_TARGET_INCLUDE_DIR="$TEST_PREFIX/include" \
  -DEXPECTED_TARGET_LIBRARY="$TEST_PREFIX/lib/libtarget-only.a" \
  -DEXPECTED_HOST_TOOL="$HOST_PREFIX/bin/host-tool"

MESON_TEST_CROSS_FILE="$WORK_DIR/orbis-test.ini"
python3 - "$MESON_CROSS_FILE" "$MESON_TEST_CROSS_FILE" "$DEPS_PREFIX" "$TEST_PREFIX" <<'PY'
from pathlib import Path
import sys

source, destination, deps_prefix, test_prefix = sys.argv[1:]
content = Path(source).read_text(encoding="utf-8")
replacements = {
    f"pkg_config_libdir = ['{deps_prefix}/lib/pkgconfig']":
        f"pkg_config_libdir = ['{test_prefix}/lib/pkgconfig']",
    f"pkg-config = '{deps_prefix}/bin/orbis-pkg-config'":
        f"pkg-config = '{test_prefix}/bin/orbis-pkg-config'",
}
for original, replacement in replacements.items():
    if content.count(original) != 1:
        raise SystemExit(f"Erreur : entrée de cross-file Meson absente ou ambiguë : {original}")
    content = content.replace(original, replacement)
Path(destination).write_text(content, encoding="utf-8")
PY

cat > "$WORK_DIR/meson.build" <<'EOF'
project('orbis-dependency-isolation', 'c', meson_version: '>=1.3.0')

target_dep = dependency('target-only', method: 'pkg-config', required: true)
if target_dep.version() != '1.0'
  error('Meson selected an unexpected target-only package version')
endif

host_dep = dependency('host-only', method: 'pkg-config', required: false)
if host_dep.found()
  error('Meson selected a host-only package for the Orbis target')
endif
EOF

PKG_CONFIG_PATH="$HOST_PREFIX/lib/pkgconfig" \
PKG_CONFIG_LIBDIR="$HOST_PREFIX/lib/pkgconfig:$HOST_PREFIX/libdata/pkgconfig" \
meson setup "$WORK_DIR/meson-build" "$WORK_DIR" \
  --cross-file "$MESON_TEST_CROSS_FILE" \
  --prefix "$TEST_PREFIX" \
  --libdir lib \
  --buildtype release

FFMPEG_PKG_CONFIG_LIBDIR="$FFMPEG_PREFIX/lib/pkgconfig:$TEST_PREFIX/lib/pkgconfig"
FFMPEG_LINK_FLAGS="$(
  export PKG_CONFIG_PATH="$HOST_PREFIX/lib/pkgconfig"
  unset PKG_CONFIG_PATH PKG_CONFIG_SYSROOT_DIR
  export PKG_CONFIG_LIBDIR="$FFMPEG_PKG_CONFIG_LIBDIR"
  "$PKG_CONFIG_HOST" --libs --static libavcodec
)"
if [[ "$FFMPEG_LINK_FLAGS" != *"-lavcodec"* || "$FFMPEG_LINK_FLAGS" != *"-ltarget-only"* ]]; then
  printf 'Erreur : la recherche pkg-config FFmpeg combinée n’a pas résolu le module interne et sa dépendance Orbis : %s\n' "$FFMPEG_LINK_FLAGS" >&2
  exit 1
fi
if (
  export PKG_CONFIG_PATH="$HOST_PREFIX/lib/pkgconfig"
  unset PKG_CONFIG_PATH PKG_CONFIG_SYSROOT_DIR
  export PKG_CONFIG_LIBDIR="$FFMPEG_PKG_CONFIG_LIBDIR"
  "$PKG_CONFIG_HOST" --exists host-only
); then
  printf 'Erreur : le pkg-config FFmpeg combiné a exposé un module hôte interdit.\n' >&2
  exit 1
fi

printf 'Validation CMake : headers/bibliothèques cibles uniquement, programmes hôtes conservés.\n'
printf 'Validation pkg-config : wrapper strict et combinaison FFmpeg interne + dépendances Orbis sans fuite hôte.\n'
printf 'Validation Meson : cross-file officiel et wrapper, paquet cible visible, paquet hôte invisible.\n'
