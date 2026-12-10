cmake_minimum_required(VERSION 3.24)
project(orbis_openssl_smoke LANGUAGES C)

if(NOT ORBIS_DEPS_PREFIX)
  message(FATAL_ERROR "ORBIS_DEPS_PREFIX is required.")
endif()

find_package(PkgConfig REQUIRED)
pkg_check_modules(PC_SSL REQUIRED libssl=3.5.10)
pkg_check_modules(PC_CRYPTO REQUIRED libcrypto=3.5.10)

find_path(OPENSSL_INCLUDE_DIR NAMES openssl/ssl.h
  HINTS "${ORBIS_DEPS_PREFIX}/include" NO_DEFAULT_PATH REQUIRED)
find_library(SSL_LIBRARY NAMES ssl
  HINTS "${ORBIS_DEPS_PREFIX}/lib" NO_DEFAULT_PATH REQUIRED)
find_library(CRYPTO_LIBRARY NAMES crypto
  HINTS "${ORBIS_DEPS_PREFIX}/lib" NO_DEFAULT_PATH REQUIRED)
find_library(ZLIB_LIBRARY NAMES z
  HINTS "${ORBIS_DEPS_PREFIX}/lib" NO_DEFAULT_PATH REQUIRED)

file(REAL_PATH "${ORBIS_DEPS_PREFIX}/include" expected_include)
file(REAL_PATH "${ORBIS_DEPS_PREFIX}/lib" expected_libdir)
file(REAL_PATH "${OPENSSL_INCLUDE_DIR}" actual_include)
file(REAL_PATH "${SSL_LIBRARY}" actual_ssl)
file(REAL_PATH "${CRYPTO_LIBRARY}" actual_crypto)
file(REAL_PATH "${ZLIB_LIBRARY}" actual_zlib)

if(NOT actual_include STREQUAL expected_include)
  message(FATAL_ERROR "OpenSSL headers are outside the Orbis prefix: ${actual_include}")
endif()
cmake_path(IS_PREFIX expected_libdir "${actual_ssl}" NORMALIZE ssl_under_prefix)
cmake_path(IS_PREFIX expected_libdir "${actual_crypto}" NORMALIZE crypto_under_prefix)
cmake_path(IS_PREFIX expected_libdir "${actual_zlib}" NORMALIZE zlib_under_prefix)
if(NOT ssl_under_prefix OR NOT crypto_under_prefix OR NOT zlib_under_prefix)
  message(FATAL_ERROR "OpenSSL or zlib library was selected outside the Orbis prefix.")
endif()

add_executable(openssl-orbis-smoke main.c)
target_include_directories(openssl-orbis-smoke PRIVATE "${OPENSSL_INCLUDE_DIR}")
target_compile_options(openssl-orbis-smoke PRIVATE -pthread)
target_link_options(openssl-orbis-smoke PRIVATE -pthread)
target_link_libraries(openssl-orbis-smoke PRIVATE
  "${SSL_LIBRARY}" "${CRYPTO_LIBRARY}" "${ZLIB_LIBRARY}" SceNet)
