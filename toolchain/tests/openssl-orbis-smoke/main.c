#include <openssl/ssl.h>
#include <openssl/opensslv.h>
#include <openssl/provider.h>
#include <openssl/evp.h>

#if OPENSSL_VERSION_MAJOR != 3 || OPENSSL_VERSION_MINOR != 5 || OPENSSL_VERSION_PATCH != 10
#error "The Orbis smoke test must use OpenSSL 3.5.10."
#endif

static int (*volatile ssl_connect_fn)(SSL *) = SSL_connect;
static int (*volatile ssl_read_fn)(SSL *, void *, int) = SSL_read;
static int (*volatile ssl_write_fn)(SSL *, const void *, int) = SSL_write;
static int (*volatile ssl_shutdown_fn)(SSL *) = SSL_shutdown;
static int (*volatile ssl_error_fn)(const SSL *, int) = SSL_get_error;
static int (*volatile default_verify_paths_fn)(SSL_CTX *) = SSL_CTX_set_default_verify_paths;
static int (*volatile load_verify_locations_fn)(SSL_CTX *, const char *, const char *) =
    SSL_CTX_load_verify_locations;

int main(void)
{
  if (OPENSSL_init_ssl(0, NULL) != 1)
    return 1;

  OSSL_PROVIDER *provider = OSSL_PROVIDER_load(NULL, "default");
  if (provider == NULL)
    return 2;

  EVP_MD *digest = EVP_MD_fetch(NULL, "SHA256", NULL);
  if (digest == NULL)
  {
    OSSL_PROVIDER_unload(provider);
    return 3;
  }
  EVP_MD_free(digest);

  SSL_CTX *context = SSL_CTX_new(TLS_client_method());
  if (context == NULL)
  {
    OSSL_PROVIDER_unload(provider);
    return 4;
  }

  SSL_CTX_set_min_proto_version(context, TLS1_2_VERSION);
  SSL_CTX_set_verify(context, SSL_VERIFY_PEER, NULL);
  SSL *session = SSL_new(context);
  if (session == NULL)
  {
    SSL_CTX_free(context);
    OSSL_PROVIDER_unload(provider);
    return 5;
  }

  SSL_set_tlsext_host_name(session, "example.invalid");
  SSL_set_connect_state(session);

  /* Keep the Curl-facing TLS and certificate-verification APIs in the ELF. */
  int linked = ssl_connect_fn != NULL && ssl_read_fn != NULL &&
               ssl_write_fn != NULL && ssl_shutdown_fn != NULL &&
               ssl_error_fn != NULL && default_verify_paths_fn != NULL &&
               load_verify_locations_fn != NULL;

  SSL_free(session);
  SSL_CTX_free(context);
  OSSL_PROVIDER_unload(provider);
  return linked ? 0 : 6;
}
