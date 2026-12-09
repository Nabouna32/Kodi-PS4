cmake_minimum_required(VERSION 3.24)
project(orbis_freetype_final_smoke LANGUAGES C)
find_package(PkgConfig REQUIRED)
pkg_check_modules(FREETYPE REQUIRED freetype2)
pkg_check_modules(HARFBUZZ REQUIRED harfbuzz)
find_package(BZip2 REQUIRED)
if(NOT ORBIS_DEPS_PREFIX)
  message(FATAL_ERROR "ORBIS_DEPS_PREFIX is required.")
endif()
add_executable(freetype-final-smoke main.c)
target_include_directories(freetype-final-smoke PRIVATE
  ${FREETYPE_INCLUDE_DIRS}
  ${HARFBUZZ_INCLUDE_DIRS}
  ${BZIP2_INCLUDE_DIR}
)
target_link_libraries(freetype-final-smoke PRIVATE
  "-Wl,--start-group"
  "${ORBIS_DEPS_PREFIX}/lib/libfreetype.a"
  "${ORBIS_DEPS_PREFIX}/lib/libharfbuzz.a"
  "${ORBIS_DEPS_PREFIX}/lib/libbz2.a"
  "-Wl,--end-group"
)
