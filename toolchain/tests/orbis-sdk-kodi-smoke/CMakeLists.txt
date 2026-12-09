cmake_minimum_required(VERSION 3.24)
project(orbis_sdk_kodi_abi_smoke LANGUAGES C CXX)

if(NOT DEFINED ORBIS_COMPAT_DIR OR NOT COMMAND orbis_compat_verify)
  message(FATAL_ERROR "The orbis-sdk toolchain and orbis-compat checks are required")
endif()

orbis_compat_verify()
add_executable(orbis-sdk-kodi-abi-smoke main.cpp)
target_compile_features(orbis-sdk-kodi-abi-smoke PRIVATE cxx_std_17)
