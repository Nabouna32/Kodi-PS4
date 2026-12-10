#include <ass/ass.h>

int main(void)
{
  ASS_Library *library = ass_library_init();
  if (library == 0)
    return 1;
  ass_library_done(library);
  return 0;
}
