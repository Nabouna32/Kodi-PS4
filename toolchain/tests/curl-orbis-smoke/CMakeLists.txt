cmake_minimum_required(VERSION 3.24)
project(orbis_curl_smoke LANGUAGES C)

if(NOT ORBIS_DEPS_PREFIX)
  message(FATAL_ERROR "ORBIS_DEPS_PREFIX is required.")
endif()

set(CURL_USE_STATIC_LIBS ON)
set(CMAKE_PREFIX_PATH "${ORBIS_DEPS_PREFIX}")
find_package(CURL 8.10.0 EXACT REQUIRED)
find_package(OpenSSL 3.5.10 EXACT REQUIRED)
find_package(ZLIB 1.3 EXACT REQUIRED)
find_package(PkgConfig REQUIRED)
pkg_check_modules(PC_NGHTTP2 REQUIRED libnghttp2=1.46.0)

find_path(CURL_INCLUDE_DIR curl/curl.h
  HINTS "${ORBIS_DEPS_PREFIX}/include" NO_DEFAULT_PATH REQUIRED)
find_library(CURL_LIBRARY_RELEASE NAMES curl
  HINTS "${ORBIS_DEPS_PREFIX}/lib" NO_DEFAULT_PATH REQUIRED)
find_path(OPENSSL_INCLUDE_DIR openssl/ssl.h
  HINTS "${ORBIS_DEPS_PREFIX}/include" NO_DEFAULT_PATH REQUIRED)
find_library(SSL_LIBRARY NAMES ssl
  HINTS "${ORBIS_DEPS_PREFIX}/lib" NO_DEFAULT_PATH REQUIRED)
find_library(CRYPTO_LIBRARY NAMES crypto
  HINTS "${ORBIS_DEPS_PREFIX}/lib" NO_DEFAULT_PATH REQUIRED)
find_library(ZLIB_LIBRARY NAMES z
  HINTS "${ORBIS_DEPS_PREFIX}/lib" NO_DEFAULT_PATH REQUIRED)
find_library(NGHTTP2_LIBRARY NAMES nghttp2
  HINTS "${ORBIS_DEPS_PREFIX}/lib" NO_DEFAULT_PATH REQUIRED)

file(REAL_PATH "${ORBIS_DEPS_PREFIX}/include" expected_include)
file(REAL_PATH "${ORBIS_DEPS_PREFIX}/lib" expected_libdir)
foreach(path_var CURL_INCLUDE_DIR OPENSSL_INCLUDE_DIR)
  file(REAL_PATH "${${path_var}}" actual_path)
  if(NOT actual_path STREQUAL expected_include)
    message(FATAL_ERROR "${path_var} is outside the Orbis prefix: ${actual_path}")
  endif()
endforeach()
foreach(path_var CURL_LIBRARY_RELEASE SSL_LIBRARY CRYPTO_LIBRARY ZLIB_LIBRARY NGHTTP2_LIBRARY)
  file(REAL_PATH "${${path_var}}" actual_path)
  cmake_path(IS_PREFIX expected_libdir "${actual_path}" NORMALIZE under_prefix)
  if(NOT under_prefix)
    message(FATAL_ERROR "${path_var} is outside the Orbis prefix: ${actual_path}")
  endif()
endforeach()
if(NOT CURL_LIBRARY_RELEASE MATCHES "libcurl\.a$")
  message(FATAL_ERROR "FindCURL did not resolve the static Orbis libcurl.a: ${CURL_LIBRARY_RELEASE}")
endif()

add_executable(curl-orbis-smoke main.c)
target_include_directories(curl-orbis-smoke PRIVATE
  "${CURL_INCLUDE_DIR}" "${OPENSSL_INCLUDE_DIR}" "${PC_NGHTTP2_INCLUDE_DIRS}")
target_compile_options(curl-orbis-smoke PRIVATE -pthread)
target_link_options(curl-orbis-smoke PRIVATE -pthread)
target_link_libraries(curl-orbis-smoke PRIVATE
  "${CURL_LIBRARY_RELEASE}"
  "${SSL_LIBRARY}" "${CRYPTO_LIBRARY}" "${ZLIB_LIBRARY}" "${NGHTTP2_LIBRARY}"
  SceNet orbis-compat c kernel c++)