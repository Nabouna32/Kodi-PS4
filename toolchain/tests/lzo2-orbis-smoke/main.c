#include <lzo1x.h>

int main(void)
{
  lzo_align_t workmem[LZO1X_1_MEM_COMPRESS / sizeof(lzo_align_t)];
  lzo_uint compressed_length = 0;
  lzo_uint decompressed_length = 0;
  const unsigned char input[] = "Kodi Orbis LZO2 smoke";
  unsigned char compressed[128];
  unsigned char decompressed[sizeof(input)];

  if (lzo_init() != LZO_E_OK)
    return 1;
  if (lzo1x_1_compress(input, sizeof(input), compressed, &compressed_length, workmem) != LZO_E_OK)
    return 2;
  if (lzo1x_decompress_safe(compressed, compressed_length, decompressed, &decompressed_length, NULL) != LZO_E_OK)
    return 3;
  return decompressed_length == sizeof(input) ? 0 : 4;
}
