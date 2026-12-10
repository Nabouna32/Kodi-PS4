cmake_minimum_required(VERSION 3.20)
project(zlib_orbis_smoke C)

find_package(ZLIB REQUIRED)

add_executable(zlib-orbis-smoke main.c)
target_link_libraries(zlib-orbis-smoke PRIVATE ZLIB::ZLIB)
