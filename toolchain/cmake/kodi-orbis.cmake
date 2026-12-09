# Kodi-specific wrapper around the pinned OrbisSDK toolchain.
# The SDK deliberately declares CMAKE_SYSTEM_NAME=Generic; Kodi gets its own
# platform identity through CORE_SYSTEM_NAME without changing the vendor ABI setup.

include("${CMAKE_CURRENT_LIST_DIR}/orbis-sdk-base.cmake")

set(CORE_SYSTEM_NAME orbis CACHE STRING "Kodi target system" FORCE)
set(CORE_PLATFORM_NAME orbis CACHE STRING "Kodi target platform" FORCE)
