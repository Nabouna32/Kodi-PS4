cmake_minimum_required(VERSION 3.24)
project(orbis_libcdio_smoke LANGUAGES C)

if(NOT ORBIS_DEPS_PREFIX)
  message(FATAL_ERROR "ORBIS_DEPS_PREFIX is required.")
endif()

find_package(PkgConfig REQUIRED)
pkg_check_modules(PC_CDIO REQUIRED libcdio>=0.80)
find_path(CDIO_INCLUDE_DIR NAMES cdio/cdio.h
  HINTS "${PC_CDIO_INCLUDEDIR}" NO_DEFAULT_PATH REQUIRED)
find_library(CDIO_LIBRARY NAMES cdio
  HINTS "${PC_CDIO_LIBDIR}" NO_DEFAULT_PATH REQUIRED)

file(REAL_PATH "${ORBIS_DEPS_PREFIX}/include" expected_include)
file(REAL_PATH "${ORBIS_DEPS_PREFIX}/lib/libcdio.a" expected_library)
file(REAL_PATH "${CDIO_INCLUDE_DIR}" actual_include)
file(REAL_PATH "${CDIO_LIBRARY}" actual_library)
if(NOT actual_include STREQUAL expected_include)
  message(FATAL_ERROR "pkg-config selected headers outside the Orbis prefix: ${actual_include}")
endif()
if(NOT actual_library STREQUAL expected_library)
  message(FATAL_ERROR "pkg-config selected a library outside the Orbis prefix: ${actual_library}")
endif()
if(NOT PC_CDIO_VERSION VERSION_EQUAL "0.80")
  message(FATAL_ERROR "Expected pkg-config libcdio 0.80, found ${PC_CDIO_VERSION}.")
endif()

add_executable(libcdio-orbis-smoke main.c)
target_include_directories(libcdio-orbis-smoke PRIVATE "${CDIO_INCLUDE_DIR}")
target_link_libraries(libcdio-orbis-smoke PRIVATE "${CDIO_LIBRARY}" m)
