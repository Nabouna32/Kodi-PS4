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
set(MESA_RADV_ARCHIVE "${ORBIS_MESA_BUILD}/src/amd/vulkan/libvulkan_radeon.a")
set(MESA_ZLIB_ARCHIVE "${ORBIS_MESA_BUILD}/subprojects/zlib-1.3.1/libz.a")
foreach(required_file IN ITEMS
    "${MESA_EGL_ARCHIVE}"
    "${MESA_GLES_ARCHIVE}"
    "${MESA_GALLIUM_ARCHIVE}"
    "${MESA_RADV_ARCHIVE}"
    "${MESA_ZLIB_ARCHIVE}")
  if(NOT EXISTS "${required_file}")
    message(FATAL_ERROR "Required Mesa archive not found: ${required_file}")
  endif()
endforeach()

orbis_compat_verify()

add_executable(orbis-egl-zink-smoke main.c)
target_include_directories(orbis-egl-zink-smoke PRIVATE "${ORBIS_MESA_SRC}/include")

# RADV's generated dispatch tables contain weak references. A normal static link (even
# inside --start-group) does not extract the members defining those symbols, leaving
# NULL dispatch entries that crash in vk_tramp_GetPhysicalDeviceProperties2 during
# eglInitialize. Match Mesa's glrun.sh: include the entire ICD and permit duplicate
# generated Vulkan runtime helpers also present in libgallium.
target_link_options(orbis-egl-zink-smoke PRIVATE "-Wl,--allow-multiple-definition")
target_link_libraries(orbis-egl-zink-smoke PRIVATE
  -Wl,--start-group
  "${MESA_EGL_ARCHIVE}"
  "${MESA_GLES_ARCHIVE}"
  "${MESA_GALLIUM_ARCHIVE}"
  -Wl,--whole-archive
  "${MESA_RADV_ARCHIVE}"
  -Wl,--no-whole-archive
  "${MESA_ZLIB_ARCHIVE}"
  -Wl,--end-group
  -lSceGnmDriver
  -lSceVideoOut)

if(COMMAND ps4_create_eboot)
  ps4_create_eboot(orbis-egl-zink-smoke)
endif()
