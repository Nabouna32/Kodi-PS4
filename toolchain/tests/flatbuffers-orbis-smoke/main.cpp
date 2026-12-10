#include <flatbuffers/flatbuffers.h>

int main()
{
  flatbuffers::FlatBufferBuilder builder;
  const auto value = builder.CreateString("Orbis FlatBuffers");
  return value.IsNull() || builder.GetSize() == 0;
}
