# Kodi's platform layer needs the FreeBSD ABI classification used by Orbis.
# The vendor toolchain itself remains Generic; only Kodi's platform selection
# is mapped to FreeBSD 12 so it can load Kodi's FreeBSD ArchSetup.cmake.

include("${CMAKE_CURRENT_LIST_DIR}/orbis-sdk-base.cmake")

if(NOT DEFINED DEPENDS_PATH OR NOT IS_DIRECTORY "${DEPENDS_PATH}")
  message(FATAL_ERROR "Set DEPENDS_PATH to the Kodi PS4 target dependency prefix from tools/depends")
endif()
if(NOT DEFINED NATIVEPREFIX OR NOT IS_DIRECTORY "${NATIVEPREFIX}")
  message(FATAL_ERROR "Set NATIVEPREFIX to the Kodi host-native tools prefix from tools/depends")
endif()

set(CMAKE_SYSTEM_NAME FreeBSD)
set(CMAKE_SYSTEM_VERSION 12)
set(CMAKE_SYSTEM_PROCESSOR amd64)
set(CORE_SYSTEM_NAME freebsd CACHE STRING "Kodi system family" FORCE)
set(CORE_PLATFORM_NAME ps4 CACHE STRING "Kodi PS4 platform" FORCE)
if(NOT DEFINED APP_RENDER_SYSTEM OR NOT APP_RENDER_SYSTEM STREQUAL "gles")
  message(FATAL_ERROR "The pinned orbis-sdk-v1 bundle currently exposes the GLES2 frontend only; configure Kodi explicitly with APP_RENDER_SYSTEM=gles")
endif()
set(KODI_DEPENDSBUILD 1 CACHE BOOL "Use Kodi native and target dependency prefixes" FORCE)

set(CMAKE_FIND_ROOT_PATH
  "${DEPENDS_PATH}"
  "${OO_PS4_TOOLCHAIN}"
  "${ORBIS_COMPAT_DIR}"
  "${ORBIS_MESA_SRC}"
  "${ORBIS_MESA_BUILD}")
set(CMAKE_PREFIX_PATH
  "${DEPENDS_PATH}"
  "${OO_PS4_TOOLCHAIN}"
  "${ORBIS_COMPAT_DIR}"
  "${ORBIS_MESA_SRC}"
  "${ORBIS_MESA_BUILD}")
set(CMAKE_LIBRARY_PATH
  "${DEPENDS_PATH}/lib"
  "${OO_PS4_TOOLCHAIN}/lib"
  "${ORBIS_COMPAT_DIR}/lib")
set(CMAKE_INCLUDE_PATH
  "${DEPENDS_PATH}/include"
  "${OO_PS4_TOOLCHAIN}/include"
  "${ORBIS_COMPAT_DIR}/include"
  "${ORBIS_MESA_SRC}/include")

set(CMAKE_FIND_ROOT_PATH_MODE_PROGRAM NEVER)
set(CMAKE_FIND_ROOT_PATH_MODE_LIBRARY ONLY)
set(CMAKE_FIND_ROOT_PATH_MODE_INCLUDE ONLY)
set(CMAKE_FIND_ROOT_PATH_MODE_PACKAGE ONLY)
set(ENV{PKG_CONFIG_LIBDIR} "${DEPENDS_PATH}/lib/pkgconfig:${DEPENDS_PATH}/share/pkgconfig")
# Preserve the Kodi dependency roots and explicit renderer in CMake try_compile projects.
list(APPEND CMAKE_TRY_COMPILE_PLATFORM_VARIABLES DEPENDS_PATH NATIVEPREFIX APP_RENDER_SYSTEM)
list(REMOVE_DUPLICATES CMAKE_TRY_COMPILE_PLATFORM_VARIABLES)

message(STATUS "Kodi platform mapping: FreeBSD ABI 12 / CORE_PLATFORM_NAME=ps4")
message(STATUS "Kodi renderer: GLES2 via Mesa Zink/RADV")
message(STATUS "Kodi dependency prefixes: target=${DEPENDS_PATH}; native=${NATIVEPREFIX}")
