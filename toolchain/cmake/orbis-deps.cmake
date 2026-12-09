# Shared CMake search policy for target libraries installed outside the SDK.
# Include after the vendor OrbisSDK toolchain so its SDK roots remain available.

if(NOT DEFINED ORBIS_DEPS_PREFIX)
  if(DEFINED ENV{ORBIS_DEPS_PREFIX})
    set(ORBIS_DEPS_PREFIX "$ENV{ORBIS_DEPS_PREFIX}")
  else()
    message(FATAL_ERROR "Set ORBIS_DEPS_PREFIX to the generated Orbis dependency prefix")
  endif()
endif()

get_filename_component(ORBIS_DEPS_PREFIX "${ORBIS_DEPS_PREFIX}" REALPATH)
if(NOT IS_DIRECTORY "${ORBIS_DEPS_PREFIX}/lib/pkgconfig")
  message(FATAL_ERROR
    "Orbis dependency prefix is not prepared: ${ORBIS_DEPS_PREFIX}/lib/pkgconfig is missing. "
    "Run toolchain/scripts/prepare-orbis-deps.sh first.")
endif()

set(ORBIS_DEPS_PREFIX "${ORBIS_DEPS_PREFIX}" CACHE PATH "Orbis target dependency prefix" FORCE)
list(PREPEND CMAKE_FIND_ROOT_PATH "${ORBIS_DEPS_PREFIX}")
list(REMOVE_DUPLICATES CMAKE_FIND_ROOT_PATH)
list(PREPEND CMAKE_PREFIX_PATH "${ORBIS_DEPS_PREFIX}")

# Programs execute on the build host; headers, libraries and package configs
# must come from the target roots only.
set(CMAKE_FIND_ROOT_PATH_MODE_PROGRAM NEVER)
set(CMAKE_FIND_ROOT_PATH_MODE_INCLUDE ONLY)
set(CMAKE_FIND_ROOT_PATH_MODE_LIBRARY ONLY)
set(CMAKE_FIND_ROOT_PATH_MODE_PACKAGE ONLY)

# pkg-config must not consult PKG_CONFIG_PATH, the host defaults or an inherited
# sysroot. The generated .pc files use the absolute project prefix.
set(ENV{PKG_CONFIG_LIBDIR} "${ORBIS_DEPS_PREFIX}/lib/pkgconfig")
unset(ENV{PKG_CONFIG_PATH})
unset(ENV{PKG_CONFIG_SYSROOT_DIR})

message(STATUS "Orbis target dependency prefix: ${ORBIS_DEPS_PREFIX}")
message(STATUS "Orbis pkg-config search path: ${ORBIS_DEPS_PREFIX}/lib/pkgconfig")
