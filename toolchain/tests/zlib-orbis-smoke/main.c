#include <stddef.h>
#include <string.h>
#include <zlib.h>

int main(void)
{
  static const Bytef input[] = "Kodi Orbis zlib static-link smoke test";
  Bytef compressed[sizeof(input) * 2];
  Bytef decompressed[sizeof(input)];
  uLongf compressed_size = sizeof(compressed);
  uLongf decompressed_size = sizeof(decompressed);

  if (compress2(compressed, &compressed_size, input, sizeof(input), Z_BEST_COMPRESSION) != Z_OK)
    return 1;

  if (uncompress(decompressed, &decompressed_size, compressed, compressed_size) != Z_OK)
    return 2;

  if (decompressed_size != sizeof(input) ||
      memcmp(decompressed, input, sizeof(input)) != 0)
    return 3;

  return 0;
}
