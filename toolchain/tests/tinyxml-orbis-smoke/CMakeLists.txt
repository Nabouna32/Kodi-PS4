cmake_minimum_required(VERSION 3.20)
project(tinyxml_orbis_smoke LANGUAGES CXX)

find_package(PkgConfig REQUIRED)
pkg_check_modules(PC_TINYXML REQUIRED IMPORTED_TARGET tinyxml=2.6.2)

if(NOT PC_TINYXML_VERSION STREQUAL "2.6.2")
  message(FATAL_ERROR "Unexpected TinyXML pkg-config version: ${PC_TINYXML_VERSION}")
endif()

get_filename_component(_expected_prefix "${ORBIS_DEPS_PREFIX}" REALPATH)
get_filename_component(_actual_prefix "${PC_TINYXML_PREFIX}" REALPATH)
if(NOT _actual_prefix STREQUAL _expected_prefix)
  message(FATAL_ERROR "TinyXML pkg-config prefix mismatch: ${_actual_prefix}")
endif()

add_executable(tinyxml-orbis-smoke main.cpp)
target_link_libraries(tinyxml-orbis-smoke PRIVATE PkgConfig::PC_TINYXML)
