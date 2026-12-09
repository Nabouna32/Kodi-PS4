# Kodi-specific wrapper around the pinned orbis-sdk bundle toolchain.
# The bundle's C++ flags currently omit -fshort-wchar although its target ABI
# defines wchar_t as 16 bits. Keep the vendor bundle immutable and correct the
# project integration here.

if(NOT DEFINED ORBIS_SDK_BUNDLE_ROOT)
  if(DEFINED ENV{ORBIS_SDK_BUNDLE})
    set(ORBIS_SDK_BUNDLE_ROOT "$ENV{ORBIS_SDK_BUNDLE}")
  else()
    message(FATAL_ERROR "Set ORBIS_SDK_BUNDLE_ROOT or ORBIS_SDK_BUNDLE to the orbis-sdk-v1 root")
  endif()
endif()

get_filename_component(ORBIS_SDK_BUNDLE_ROOT "${ORBIS_SDK_BUNDLE_ROOT}" REALPATH)
if(NOT EXISTS "${ORBIS_SDK_BUNDLE_ROOT}/toolchain/orbis-sdk.cmake")
  message(FATAL_ERROR "Invalid orbis-sdk bundle: ${ORBIS_SDK_BUNDLE_ROOT}/toolchain/orbis-sdk.cmake not found")
endif()

# Pin every component to the same verified bundle. Do not let inherited shell
# variables silently mix this bundle with another OpenOrbis/Mesa installation.
set(OO_PS4_TOOLCHAIN "${ORBIS_SDK_BUNDLE_ROOT}/sdk" CACHE PATH "Pinned OpenOrbis SDK" FORCE)
set(ORBIS_COMPAT_DIR "${ORBIS_SDK_BUNDLE_ROOT}/orbis-compat" CACHE PATH "Pinned orbis-compat" FORCE)
set(ORBIS_MESA_SRC "${ORBIS_SDK_BUNDLE_ROOT}/mesa" CACHE PATH "Pinned Mesa sources/headers" FORCE)
set(ORBIS_MESA_BUILD "${ORBIS_SDK_BUNDLE_ROOT}/mesa/build-orbis" CACHE PATH "Pinned Mesa build outputs" FORCE)

include("${ORBIS_SDK_BUNDLE_ROOT}/toolchain/orbis-sdk.cmake")

string(FIND " ${CMAKE_CXX_FLAGS_INIT} " " -fshort-wchar " _short_wchar_index)
if(_short_wchar_index EQUAL -1)
  string(APPEND CMAKE_CXX_FLAGS_INIT " -fshort-wchar")
endif()

message(STATUS "Kodi PS4 ABI: C++ wchar_t forced to 16 bits (-fshort-wchar)")
