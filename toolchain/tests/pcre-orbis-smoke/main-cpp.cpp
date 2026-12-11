#include <pcrecpp.h>

int main()
{
  return pcrecpp::RE("^Kodi[[:space:]]+Orbis$").FullMatch("Kodi Orbis") ? 0 : 1;
}
