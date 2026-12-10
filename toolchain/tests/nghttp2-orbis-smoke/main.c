#include <nghttp2/nghttp2.h>
int main(void)
{
  nghttp2_hd_deflater *deflater = NULL;
  int result = nghttp2_hd_deflate_new(&deflater, 4096);
  if (result != 0)
    return 1;
  nghttp2_hd_deflate_del(deflater);
  return 0;
}
