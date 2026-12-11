#include <sqlite3.h>
#include <string.h>

#if SQLITE_VERSION_NUMBER != 3039004
#error "Unexpected SQLite3 headers"
#endif

int main(void)
{
  sqlite3* database = NULL;
  sqlite3_stmt* statement = NULL;
  const char* database_name = NULL;

  if (sqlite3_open(":memory:", &database) != SQLITE_OK)
    return 1;

  if (sqlite3_exec(database,
                   "CREATE TABLE sample(value INTEGER);"
                   "INSERT INTO sample(value) VALUES(42);",
                   NULL, NULL, NULL) != SQLITE_OK)
    return 2;

  if (sqlite3_prepare_v2(database, "SELECT value FROM sample", -1,
                         &statement, NULL) != SQLITE_OK)
    return 3;

  if (sqlite3_step(statement) != SQLITE_ROW)
    return 4;

  if (sqlite3_column_int(statement, 0) != 42)
    return 5;

  database_name = sqlite3_column_database_name(statement, 0);
  if (database_name == NULL || strcmp(database_name, "main") != 0)
    return 6;

  if (sqlite3_finalize(statement) != SQLITE_OK)
    return 7;

  if (sqlite3_close(database) != SQLITE_OK)
    return 8;

  return 0;
}