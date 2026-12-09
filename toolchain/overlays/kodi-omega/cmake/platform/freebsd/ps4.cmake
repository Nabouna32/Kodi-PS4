# Kodi PS4 graphics integration for the pinned orbis-sdk-v1 Mesa build.
# This bundle currently ships EGL + GLES2 frontends, Zink/Gallium and RADV;
# it does not ship a desktop libGL frontend.

if(NOT PS4)
  message(FATAL_ERROR "The Kodi PS4 platform overlay requires the OpenOrbis target")
endif()
if(NOT APP_RENDER_SYSTEM STREQUAL "gles")
  message(FATAL_ERROR "The pinned orbis-sdk-v1 bundle currently provides GLES2 only; desktop GL requires a separate Mesa frontend build")
endif()

set(GL_INTERFACES_LIST egl egl-pb CACHE STRING "Kodi PS4 EGL interfaces" FORCE)

set(PS4_EGL_ARCHIVE "${ORBIS_MESA_BUILD}/src/egl/libEGL.a")
set(PS4_GLES_ARCHIVE "${ORBIS_MESA_BUILD}/src/mesa/glapi/es2api/libGLESv2.a")
set(PS4_GALLIUM_ARCHIVE "${ORBIS_MESA_BUILD}/src/gallium/targets/dri/libgallium-26.3.0-devel.a")
set(PS4_RADV_ARCHIVE "${ORBIS_MESA_BUILD}/src/amd/vulkan/libvulkan_radeon.a")
set(PS4_ZLIB_ARCHIVE "${ORBIS_MESA_BUILD}/subprojects/zlib-1.3.1/libz.a")

foreach(required_file IN ITEMS
    "${OO_PS4_TOOLCHAIN}/include/EGL/egl.h"
    "${OO_PS4_TOOLCHAIN}/include/GLES2/gl2.h"
    "${ORBIS_MESA_SRC}/include/EGL/eglmesaext.h"
    "${PS4_EGL_ARCHIVE}"
    "${PS4_GLES_ARCHIVE}"
    "${PS4_GALLIUM_ARCHIVE}"
    "${PS4_RADV_ARCHIVE}"
    "${PS4_ZLIB_ARCHIVE}")
  if(NOT EXISTS "${required_file}")
    message(FATAL_ERROR "Required orbis-sdk Mesa component not found: ${required_file}")
  endif()
endforeach()

if(NOT TARGET EGL::EGL)
  add_library(EGL::EGL INTERFACE IMPORTED GLOBAL)
  set_target_properties(EGL::EGL PROPERTIES
    INTERFACE_INCLUDE_DIRECTORIES "${OO_PS4_TOOLCHAIN}/include;${ORBIS_MESA_SRC}/include"
    INTERFACE_COMPILE_DEFINITIONS HAS_EGL=1)
endif()

if(NOT TARGET OpenGL::GLES)
  add_library(OpenGL::GLES INTERFACE IMPORTED GLOBAL)
  set_target_properties(OpenGL::GLES PROPERTIES
    INTERFACE_INCLUDE_DIRECTORIES "${OO_PS4_TOOLCHAIN}/include;${ORBIS_MESA_SRC}/include"
    INTERFACE_COMPILE_DEFINITIONS HAS_GLES=2)
endif()

# Zink resolves the RADV ICD itself. Do not link orbis-compat's vkloader thunk
# library into a GL/GLES title. RADV's generated dispatch tables use weak
# references, so the complete ICD must be extracted from its static archive.
if(NOT TARGET orbis-mesa-graphics)
  add_library(orbis-mesa-graphics INTERFACE)
  target_link_options(orbis-mesa-graphics INTERFACE "-Wl,--allow-multiple-definition")
  target_link_libraries(orbis-mesa-graphics INTERFACE
    -Wl,--start-group
    "${PS4_EGL_ARCHIVE}"
    "${PS4_GLES_ARCHIVE}"
    "${PS4_GALLIUM_ARCHIVE}"
    -Wl,--whole-archive
    "${PS4_RADV_ARCHIVE}"
    -Wl,--no-whole-archive
    "${PS4_ZLIB_ARCHIVE}"
    -Wl,--end-group
    -lSceGnmDriver
    -lSceVideoOut)
endif()

set(EGL_FOUND TRUE)
set(OpenGLES_FOUND TRUE)
set(OPENGLES_FOUND TRUE)
set(EGL_LIBRARIES EGL::EGL)
set(OPENGLES_LIBRARIES OpenGL::GLES)
set(PLATFORM_REQUIRED_DEPS OpenGLES EGL)
set_property(GLOBAL APPEND PROPERTY INTERNAL_DEPS_PROP
  EGL::EGL OpenGL::GLES orbis-mesa-graphics)

message(STATUS "Kodi PS4 renderer: GLES2 via Mesa EGL/Zink/RADV; RADV ICD linked whole-archive")
