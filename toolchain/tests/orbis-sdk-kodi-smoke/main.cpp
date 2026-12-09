#include <cwchar>
#include <string>

static_assert(sizeof(wchar_t) == 2, "Orbis C++ ABI requires 16-bit wchar_t");

int main()
{
  const std::wstring text = L"Kodi PS4";
  return text.size() == 8 && std::wcslen(L"Orbis") == 5 ? 0 : 1;
}
