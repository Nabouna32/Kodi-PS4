cmake_minimum_required(VERSION 3.20)
project(sqlite3_orbis_smoke C)

find_package(PkgConfig REQUIRED)
pkg_check_modules(PC_SQLITE3 REQUIRED IMPORTED_TARGET sqlite3)

if(NOT PC_SQLITE3_VERSION VERSION_EQUAL "3.39.4")
  message(FATAL_ERROR "SQLite3 version mismatch: ${PC_SQLITE3_VERSION}")
endif()

add_executable(sqlite3-orbis-smoke main.c)
target_compile_definitions(sqlite3-orbis-smoke PRIVATE SQLITE_ENABLE_COLUMN_METADATA=1)
target_link_libraries(sqlite3-orbis-smoke PRIVATE PkgConfig::PC_SQLITE3)