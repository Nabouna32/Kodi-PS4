#include <pcre.h>
int main(void)
{
  const char *error = NULL;
  int error_offset = 0;
  int offsets[30];
  pcre *expression = pcre_compile("^Kodi[[:space:]]+Orbis$", 0, &error, &error_offset, NULL);
  if (expression == NULL)
    return 1;
  int result = pcre_exec(expression, NULL, "Kodi Orbis", 10, 0, 0, offsets, 30);
  pcre_free(expression);
  return result >= 0 ? 0 : 2;
}
