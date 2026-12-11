#include <rapidjson/reader.h>
#include <rapidjson/stringbuffer.h>
#include <rapidjson/writer.h>

#include <string>

int main()
{
  const std::string input = R"({"project":"Kodi PS4","target":"Orbis"})";
  rapidjson::StringStream stream(input.c_str());
  rapidjson::Reader reader;
  rapidjson::BaseReaderHandler<> handler;
  if (!reader.Parse(stream, handler))
    return 1;

  rapidjson::StringBuffer buffer;
  rapidjson::Writer<rapidjson::StringBuffer> writer(buffer);
  writer.StartObject();
  writer.Key("project");
  writer.String("Kodi PS4");
  writer.Key("target");
  writer.String("Orbis");
  writer.EndObject();

  return std::string(buffer.GetString()) == input ? 0 : 2;
}
