# Shared base toolchain for the pinned orbis-sdk-v1 bundle.
# Keep SDK, compatibility layer and Mesa on one verified release; enforce
# the Orbis 16-bit wchar_t ABI without modifying vendor files.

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

foreach(required_directory IN ITEMS
    "${ORBIS_SDK_BUNDLE_ROOT}/sdk"
    "${ORBIS_SDK_BUNDLE_ROOT}/orbis-compat"
    "${ORBIS_SDK_BUNDLE_ROOT}/mesa"
    "${ORBIS_SDK_BUNDLE_ROOT}/mesa/build-orbis")
  if(NOT IS_DIRECTORY "${required_directory}")
    message(FATAL_ERROR "Required orbis-sdk bundle directory not found: ${required_directory}")
  endif()
endforeach()

# Pin every component to the same verified bundle. Do not let inherited shell
# variables silently mix this bundle with another SDK or Mesa installation.
set(OO_PS4_TOOLCHAIN "${ORBIS_SDK_BUNDLE_ROOT}/sdk" CACHE PATH "OrbisSDK toolchain path (vendor variable)" FORCE)
set(ORBIS_COMPAT_DIR "${ORBIS_SDK_BUNDLE_ROOT}/orbis-compat" CACHE PATH "Pinned orbis-compat" FORCE)
set(ORBIS_MESA_SRC "${ORBIS_SDK_BUNDLE_ROOT}/mesa" CACHE PATH "Pinned Mesa sources/headers" FORCE)
set(ORBIS_MESA_BUILD "${ORBIS_SDK_BUNDLE_ROOT}/mesa/build-orbis" CACHE PATH "Pinned Mesa build outputs" FORCE)

include("${ORBIS_SDK_BUNDLE_ROOT}/toolchain/orbis-sdk.cmake")
include("${CMAKE_CURRENT_LIST_DIR}/orbis-deps.cmake")
# Keep the pinned bundle root available when CMake probes the target compiler.
list(APPEND CMAKE_TRY_COMPILE_PLATFORM_VARIABLES
  ORBIS_SDK_BUNDLE_ROOT
  ORBIS_DEPS_PREFIX
  CMAKE_AR
  CMAKE_RANLIB
  CMAKE_LINKER
  CMAKE_STRIP
)
list(REMOVE_DUPLICATES CMAKE_TRY_COMPILE_PLATFORM_VARIABLES)

string(FIND " ${CMAKE_CXX_FLAGS_INIT} " " -fshort-wchar " _short_wchar_index)
if(_short_wchar_index EQUAL -1)
  string(APPEND CMAKE_CXX_FLAGS_INIT " -fshort-wchar")
endif()

message(STATUS "Kodi PS4 ABI: C++ wchar_t forced to 16 bits (-fshort-wchar)")
