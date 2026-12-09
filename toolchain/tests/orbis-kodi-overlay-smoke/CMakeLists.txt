cmake_minimum_required(VERSION 3.24)
project(orbis_kodi_overlay_smoke LANGUAGES C)

include("${CMAKE_CURRENT_LIST_DIR}/../../overlays/kodi-omega/cmake/platform/freebsd/ps4.cmake")

add_executable(orbis-kodi-overlay-smoke main.c)
target_link_libraries(orbis-kodi-overlay-smoke PRIVATE orbis-mesa-graphics)
