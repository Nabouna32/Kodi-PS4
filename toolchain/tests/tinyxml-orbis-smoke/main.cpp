#include <tinyxml.h>

#include <cstring>

int main()
{
  TiXmlDocument document;
  document.Parse("<root><item id='7'>orbis</item></root>");
  if (document.Error())
    return 1;

  const TiXmlElement* root = document.RootElement();
  if (root == nullptr)
    return 2;

  const TiXmlElement* item = root->FirstChildElement("item");
  if (item == nullptr)
    return 3;

  int identifier = 0;
  if (item->QueryIntAttribute("id", &identifier) != TIXML_SUCCESS || identifier != 7)
    return 4;

  const char* text = item->GetText();
  if (text == nullptr || std::strcmp(text, "orbis") != 0)
    return 5;

  return 0;
}
