cmake_minimum_required(VERSION 3.24)
project(fstrcmp_orbis_smoke LANGUAGES C)
find_path(FSTRCMP_INCLUDE_DIR NAMES fstrcmp.h
  PATHS "$ENV{ORBIS_DEPS_PREFIX}/include" NO_DEFAULT_PATH REQUIRED)
find_library(FSTRCMP_LIBRARY NAMES fstrcmp
  PATHS "$ENV{ORBIS_DEPS_PREFIX}/lib" NO_DEFAULT_PATH REQUIRED)
if(NOT FSTRCMP_LIBRARY STREQUAL "$ENV{ORBIS_DEPS_PREFIX}/lib/libfstrcmp.a")
  message(FATAL_ERROR "Fstrcmp resolved outside the expected static target archive.")
endif()
add_executable(fstrcmp-orbis-smoke main.c)
target_include_directories(fstrcmp-orbis-smoke PRIVATE "$ENV{ORBIS_DEPS_PREFIX}/include")
target_link_libraries(fstrcmp-orbis-smoke PRIVATE "$ENV{ORBIS_DEPS_PREFIX}/lib/libfstrcmp.a")
