import gleam/result
import gleam/string
import sqlight.{type Connection}
import wisp

/// Wrapper for creating a table from a list of columns
/// Favour `without_rowid: False`
/// https://www.sqlite.org/withoutrowid.html
pub fn create_table(
  conn: Connection,
  name: String,
  cols: List(String),
  without_rowid: Bool,
  // prefer false
) -> Result(Connection, Nil) {
  let query =
    "CREATE TABLE IF NOT EXISTS "
    <> name
    <> "("
    <> string.join(cols, ", ")
    <> ")"
  let query = case without_rowid {
    True -> query <> " WITHOUT ROWID"
    False -> query
  }
  sqlight.exec(query, conn)
  |> result.map(fn(_) { conn })
  |> result.map_error(fn(e) {
    wisp.log_error(
      "Unable to create table '"
      <> name
      <> "' with query\n"
      <> query
      <> "\ndue to error\n"
      <> string.inspect(e),
    )
    Nil
  })
}
