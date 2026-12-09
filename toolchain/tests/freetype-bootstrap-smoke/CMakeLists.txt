cmake_minimum_required(VERSION 3.24)
project(orbis_freetype_bootstrap_smoke LANGUAGES C)

find_package(PkgConfig REQUIRED)
pkg_check_modules(FREETYPE REQUIRED IMPORTED_TARGET freetype2)

add_executable(freetype-bootstrap-smoke main.c)
target_link_libraries(freetype-bootstrap-smoke PRIVATE PkgConfig::FREETYPE)
