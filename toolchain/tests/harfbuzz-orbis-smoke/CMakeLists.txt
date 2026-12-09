cmake_minimum_required(VERSION 3.24)
project(orbis_harfbuzz_smoke LANGUAGES C)
find_package(PkgConfig REQUIRED)
pkg_check_modules(HARFBUZZ REQUIRED harfbuzz)
pkg_check_modules(FREETYPE REQUIRED freetype2)
find_package(BZip2 REQUIRED)
if(NOT ORBIS_DEPS_PREFIX)
  message(FATAL_ERROR "ORBIS_DEPS_PREFIX is required.")
endif()
add_executable(harfbuzz-orbis-smoke main.c)
target_include_directories(harfbuzz-orbis-smoke PRIVATE
  ${HARFBUZZ_INCLUDE_DIRS}
  ${FREETYPE_INCLUDE_DIRS}
  ${BZIP2_INCLUDE_DIR}
)
target_compile_options(harfbuzz-orbis-smoke PRIVATE ${HARFBUZZ_CFLAGS_OTHER})
target_link_libraries(harfbuzz-orbis-smoke PRIVATE
  "-Wl,--start-group"
  "${ORBIS_DEPS_PREFIX}/lib/libharfbuzz.a"
  "${ORBIS_DEPS_PREFIX}/lib/libfreetype.a"
  "${ORBIS_DEPS_PREFIX}/lib/libbz2.a"
  "-Wl,--end-group"
)
