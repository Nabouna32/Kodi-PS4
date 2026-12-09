#include <bzlib.h>
#include <stddef.h>
#include <string.h>

int main(void)
{
  static const char input[] = "Kodi Orbis BZip2 static-link smoke test";
  char compressed[sizeof(input) * 2];
  char decompressed[sizeof(input)];
  unsigned int compressed_size = sizeof(compressed);
  unsigned int decompressed_size = sizeof(decompressed);

  if (BZ2_bzBuffToBuffCompress(compressed, &compressed_size, (char*)input,
                               (unsigned int)sizeof(input), 9, 0, 30) != BZ_OK)
    return 1;

  if (BZ2_bzBuffToBuffDecompress(decompressed, &decompressed_size, compressed,
                                 compressed_size, 0, 0) != BZ_OK)
    return 2;

  if (decompressed_size != sizeof(input) ||
      memcmp(decompressed, input, sizeof(input)) != 0)
    return 3;

  return 0;
}
