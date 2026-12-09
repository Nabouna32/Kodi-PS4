#include <ft2build.h>
#include FT_FREETYPE_H

int main(void)
{
  FT_Library library = NULL;
  const FT_Error error = FT_Init_FreeType(&library);
  if (error != 0)
    return 1;

  return FT_Done_FreeType(library);
}
