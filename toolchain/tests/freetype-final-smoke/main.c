#include <bzlib.h>
#include <ft2build.h>
#include FT_FREETYPE_H
#include <hb-ft.h>
int main(void)
{
  FT_Library library = 0;
  char input[] = "orbis-freetype-final";
  char output[128];
  unsigned int output_size = sizeof(output);
  if (FT_Init_FreeType(&library) != 0) return 1;
  hb_font_t* font = hb_ft_font_create_referenced(0);
  BZ2_bzBuffToBuffCompress(output, &output_size, input, sizeof(input), 9, 0, 30);
  if (font) hb_font_destroy(font);
  FT_Done_FreeType(library);
  return 0;
}
