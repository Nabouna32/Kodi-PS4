#include <fstrcmp.h>
int main(void)
{
  const double identical = fstrcmp("Kodi Orbis", "Kodi Orbis");
  const double different = fstrcmp("Kodi Orbis", "FreeBSD host");
  return identical == FSTRCMP_IDENTICAL && different < identical ? 0 : 1;
}
