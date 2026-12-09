#include <hb-ft.h>
#include <ft2build.h>
#include FT_FREETYPE_H

static hb_font_t *(*volatile create_harfbuzz_font)(FT_Face) = hb_ft_font_create_referenced;

int main(void)
{
  FT_Library library = NULL;

  if (create_harfbuzz_font == NULL)
    return 2;

  const FT_Error error = FT_Init_FreeType(&library);
  if (error != 0)
    return 1;

  return FT_Done_FreeType(library);
}
