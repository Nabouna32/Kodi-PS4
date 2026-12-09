#include <EGL/egl.h>
#include <EGL/eglext.h>
#include <GLES2/gl2.h>
#include <orbis/libkernel.h>
#include <stdint.h>
#include <stdio.h>

static int fail(const char *step)
{
  fprintf(stderr, "FAIL: %s (EGL error 0x%04x)\n", step, (unsigned)eglGetError());
  return 1;
}

int main(void)
{
  EGLDisplay display = eglGetDisplay(EGL_DEFAULT_DISPLAY);
  if (display == EGL_NO_DISPLAY)
    return fail("eglGetDisplay");

  EGLint major = 0;
  EGLint minor = 0;
  if (!eglInitialize(display, &major, &minor))
    return fail("eglInitialize");

  if (!eglBindAPI(EGL_OPENGL_ES_API))
    return fail("eglBindAPI(EGL_OPENGL_ES_API)");

  const EGLint config_attributes[] = {
    EGL_SURFACE_TYPE, EGL_WINDOW_BIT,
    EGL_RENDERABLE_TYPE, EGL_OPENGL_ES2_BIT,
    EGL_RED_SIZE, 8,
    EGL_GREEN_SIZE, 8,
    EGL_BLUE_SIZE, 8,
    EGL_ALPHA_SIZE, 8,
    EGL_NONE
  };
  EGLConfig config = 0;
  EGLint config_count = 0;
  if (!eglChooseConfig(display, config_attributes, &config, 1, &config_count) || config_count != 1)
    return fail("eglChooseConfig");

  const EGLint context_attributes[] = {
    EGL_CONTEXT_CLIENT_VERSION, 2,
    EGL_NONE
  };
  EGLContext context = eglCreateContext(display, config, EGL_NO_CONTEXT, context_attributes);
  if (context == EGL_NO_CONTEXT)
    return fail("eglCreateContext");

  const EGLint surface_attributes[] = { EGL_NONE };
  EGLNativeWindowType native_window = (EGLNativeWindowType)(uintptr_t)1;
  EGLSurface surface = eglCreateWindowSurface(display, config, native_window, surface_attributes);
  if (surface == EGL_NO_SURFACE)
    return fail("eglCreateWindowSurface");

  if (!eglMakeCurrent(display, surface, surface, context))
    return fail("eglMakeCurrent");

  const GLubyte *version = glGetString(GL_VERSION);
  const GLubyte *renderer = glGetString(GL_RENDERER);
  if (!version || !renderer) {
    fprintf(stderr, "FAIL: glGetString returned NULL\n");
    return 1;
  }

  printf("EGL %d.%d\n", major, minor);
  printf("GL_VERSION=%s\n", version);
  printf("GL_RENDERER=%s\n", renderer);
  glViewport(0, 0, 1920, 1080);
  glClearColor(0.08f, 0.18f, 0.32f, 1.0f);
  for (unsigned frame = 0; frame < 3; ++frame) {
    glClear(GL_COLOR_BUFFER_BIT);
    if (!eglSwapBuffers(display, surface))
      return fail("eglSwapBuffers");
    printf("FRAME: submitted %u/3\n", frame + 1);
    fflush(stdout);
  }
  glFinish();
  puts("PASS: EGL + GLES2 context + Zink/RADV; three frames submitted and GPU finished");
  fflush(stdout);

  // Retail PS4 reports returning from main() as SIGSYS inside _exit. Keep the
  // EGL surface and context alive after the deferred-present queue has advanced.
  for (;;) {
    const int32_t sleep_result = sceKernelUsleep(5U * 1000U * 1000U);
    if (sleep_result != 0) {
      fprintf(stderr, "FAIL: sceKernelUsleep returned %d\n", sleep_result);
      fflush(stderr);
      for (;;)
        __asm__ volatile("pause");
    }
    puts("IDLE: frame retained; close the title with the PS button");
    fflush(stdout);
  }
}
