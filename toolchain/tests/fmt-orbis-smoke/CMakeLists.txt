cmake_minimum_required(VERSION 3.24)
project(fmt_orbis_smoke LANGUAGES CXX)
find_package(fmt 9.1.0 EXACT CONFIG REQUIRED
  PATHS "$ENV{ORBIS_DEPS_PREFIX}/lib/cmake/fmt" NO_DEFAULT_PATH)
add_executable(fmt-orbis-smoke main.cpp)
target_link_libraries(fmt-orbis-smoke PRIVATE fmt::fmt)
