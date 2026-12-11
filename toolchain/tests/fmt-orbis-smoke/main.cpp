#include <fmt/format.h>
int main()
{
  const auto message = fmt::format("Kodi Orbis Fmt {}", 9.1);
  return message == "Kodi Orbis Fmt 9.1" ? 0 : 1;
}
