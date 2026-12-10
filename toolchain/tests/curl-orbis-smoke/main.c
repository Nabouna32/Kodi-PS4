#include <curl/curl.h>
#include <openssl/ssl.h>
#include <nghttp2/nghttp2.h>
#include <zlib.h>

#if LIBCURL_VERSION_NUM != 0x080a00
#error "The Orbis smoke test must use Curl 8.10.0."
#endif

static CURLcode (*volatile curl_setopt_fn)(CURL *, CURLoption, ...) = curl_easy_setopt;
static CURLcode (*volatile curl_perform_fn)(CURL *) = curl_easy_perform;
static void (*volatile curl_cleanup_fn)(CURL *) = curl_easy_cleanup;
static SSL_CTX *(*volatile ssl_ctx_new_fn)(const SSL_METHOD *) = SSL_CTX_new;
static int (*volatile nghttp2_new_fn)(nghttp2_hd_deflater **, const nghttp2_hd_deflater_config *) =
    nghttp2_hd_deflate_new;

int main(void)
{
  if (curl_global_init(CURL_GLOBAL_DEFAULT) != CURLE_OK)
    return 1;

  const curl_version_info_data *version = curl_version_info(CURLVERSION_NOW);
  if (version == NULL || version->version_num != LIBCURL_VERSION_NUM ||
      (version->features & CURL_VERSION_SSL) == 0 ||
      (version->features & CURL_VERSION_HTTP2) == 0 ||
      (version->features & CURL_VERSION_LIBZ) == 0)
    return 2;

  CURL *easy = curl_easy_init();
  if (easy == NULL)
    return 3;
  if (curl_easy_setopt(easy, CURLOPT_HTTP_VERSION, CURL_HTTP_VERSION_2TLS) != CURLE_OK)
    return 4;
  curl_easy_cleanup(easy);

  nghttp2_hd_deflater *deflater = NULL;
  if (nghttp2_hd_deflate_new(&deflater, 4096) != 0)
    return 5;
  nghttp2_hd_deflate_del(deflater);

  SSL_CTX *context = SSL_CTX_new(TLS_client_method());
  if (context == NULL)
    return 6;
  SSL_CTX_free(context);

  unsigned char output[64];
  uLongf output_size = sizeof(output);
  if (compress2(output, &output_size, (const Bytef *)"orbis", 5, Z_BEST_SPEED) != Z_OK)
    return 7;

  curl_global_cleanup();
  return curl_setopt_fn != NULL && curl_perform_fn != NULL &&
         curl_cleanup_fn != NULL && ssl_ctx_new_fn != NULL &&
         nghttp2_new_fn != NULL ? 0 : 8;
}
