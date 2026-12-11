#include <chrono>
#include <fmt/chrono.h>
#include <fmt/format.h>

int main()
{
  const auto message = fmt::format("Kodi Orbis Fmt {}", 9.1);
  const auto seconds = fmt::format("{}", std::chrono::seconds(42));
  const auto milliseconds = fmt::format("{}", std::chrono::milliseconds(42));
  return message == "Kodi Orbis Fmt 9.1" && seconds == "42s" &&
                 milliseconds == "42ms"
             ? 0
             : 1;
}
