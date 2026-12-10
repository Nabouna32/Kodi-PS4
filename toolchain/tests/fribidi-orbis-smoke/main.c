#include <fribidi.h>
static FriBidiLevel (*volatile log_to_visual)(
    const FriBidiChar *, FriBidiStrIndex, FriBidiParType *,
    FriBidiChar *, FriBidiStrIndex *, FriBidiStrIndex *, FriBidiLevel *) = fribidi_log2vis;
int main(void)
{
  FriBidiChar logical[] = {0x0041, 0};
  FriBidiChar visual[] = {0, 0};
  FriBidiParType base_direction = FRIBIDI_PAR_LTR;
  if (log_to_visual == 0)
    return 2;
  (void)log_to_visual(logical, 1, &base_direction, visual, 0, 0, 0);
  return visual[0] == logical[0] ? 0 : 1;
}
