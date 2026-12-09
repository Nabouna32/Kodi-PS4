cmake_minimum_required(VERSION 3.24)
project(orbis_egl_zink_smoke LANGUAGES C)

if(NOT DEFINED ORBIS_SDK_BUNDLE_ROOT OR NOT DEFINED ORBIS_COMPAT_DIR)
  message(FATAL_ERROR "Configure with the project orbis-sdk-kodi toolchain")
endif()

set(ORBIS_MESA_SRC "${ORBIS_SDK_BUNDLE_ROOT}/mesa" CACHE PATH "Pinned Mesa headers" FORCE)
set(ORBIS_MESA_BUILD "${ORBIS_SDK_BUNDLE_ROOT}/mesa/build-orbis" CACHE PATH "Pinned Mesa archives" FORCE)
set(MESA_EGL_ARCHIVE "${ORBIS_MESA_BUILD}/src/egl/libEGL.a")
set(MESA_GLES_ARCHIVE "${ORBIS_MESA_BUILD}/src/mesa/glapi/es2api/libGLESv2.a")
set(MESA_GALLIUM_ARCHIVE "${ORBIS_MESA_BUILD}/src/gallium/targets/dri/libgallium-26.3.0-devel.a")
foreach(required_file IN ITEMS "${MESA_EGL_ARCHIVE}" "${MESA_GLES_ARCHIVE}" "${MESA_GALLIUM_ARCHIVE}")
  if(NOT EXISTS "${required_file}")
    message(FATAL_ERROR "Required Mesa archive not found: ${required_file}")
  endif()
endforeach()

orbis_compat_verify()
add_library(ps4-vkloader STATIC
  "${ORBIS_COMPAT_DIR}/vkloader/vkloader.c"
  "${ORBIS_COMPAT_DIR}/vkloader/vkthunks.c")
target_include_directories(ps4-vkloader PUBLIC
  "${ORBIS_COMPAT_DIR}/vkloader"
  "${ORBIS_MESA_SRC}/include")

add_executable(orbis-egl-zink-smoke main.c)
target_include_directories(orbis-egl-zink-smoke PRIVATE "${ORBIS_MESA_SRC}/include")
target_link_libraries(orbis-egl-zink-smoke PRIVATE
  -Wl,--start-group
  "${MESA_EGL_ARCHIVE}"
  "${MESA_GLES_ARCHIVE}"
  "${MESA_GALLIUM_ARCHIVE}"
  -Wl,--end-group
  ps4-vkloader
  "${ORBIS_MESA_BUILD}/src/amd/vulkan/libvulkan_radeon.a"
  "${ORBIS_MESA_BUILD}/subprojects/zlib-1.3.1/libz.a"
  -lSceGnmDriver
  -lSceVideoOut)

if(COMMAND ps4_create_eboot)
  ps4_create_eboot(orbis-egl-zink-smoke)
endif()
