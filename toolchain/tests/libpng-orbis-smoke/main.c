#include <png.h>
#include <zlib.h>
int main(void)
{
  png_structp png = png_create_write_struct(PNG_LIBPNG_VER_STRING, 0, 0, 0);
  if (png == 0) return 1;
  png_destroy_write_struct(&png, 0);
  return zlibVersion() == 0 || png_access_version_number() < 10637;
}