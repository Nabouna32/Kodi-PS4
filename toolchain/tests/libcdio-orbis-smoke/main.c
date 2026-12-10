#include <cdio/cdio.h>
#include <cdio/device.h>

static CdIo_t *(*volatile cdio_open_reference)(const char *, driver_id_t) = cdio_open;

int main(void)
{
  return cdio_open_reference == 0;
}
