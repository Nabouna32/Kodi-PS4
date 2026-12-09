cmake_minimum_required(VERSION 3.20)
project(bzip2_orbis_smoke C)

find_package(BZip2 REQUIRED)

add_executable(bzip2-orbis-smoke main.c)
target_link_libraries(bzip2-orbis-smoke PRIVATE BZip2::BZip2)
