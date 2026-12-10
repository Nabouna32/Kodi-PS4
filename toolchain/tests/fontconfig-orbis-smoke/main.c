#include <fontconfig/fontconfig.h>

static FcConfig *(*volatile load_config)(void) = FcInitLoadConfigAndFonts;
static FcPattern *(*volatile create_pattern)(void) = FcPatternCreate;
static void (*volatile destroy_pattern)(FcPattern *) = FcPatternDestroy;

int main(void)
{
  FcPattern *pattern;
  if (load_config == 0 || create_pattern == 0 || destroy_pattern == 0)
    return 2;
  pattern = create_pattern();
  if (pattern == 0)
    return 1;
  destroy_pattern(pattern);
  return 0;
}
