#include <expat.h>
#include <stddef.h>
int main(void)
{
  static const char document[] = "<root><item>orbis</item></root>";
  XML_Parser parser = XML_ParserCreate(NULL);
  if (parser == NULL) return 1;
  enum XML_Status status = XML_Parse(parser, document, (int)(sizeof(document) - 1), XML_TRUE);
  XML_ParserFree(parser);
  return status == XML_STATUS_OK ? 0 : 2;
}
