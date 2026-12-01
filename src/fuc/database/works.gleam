import cake/adapter/sqlite
import cake/select
import cake/where
import fuc/database/internal
import gleam/dynamic/decode
import gleam/list
import gleam/option.{type Option}
import sqlight.{type Connection, type Error}

pub const table_work = "works"

// TODO: Consider setting WAL on database

/// AO3 emails only include full details for a work once per email
/// We only allow inserting these detailed emails into the database
/// This should be fine so long as we do all work insertions for an update
/// before any update insertions (as every email includes detailed information
/// for all its works)
/// We use this type instead of the Work type in parser.gleam to make passing
/// a SparseWork impossible
pub type Work {
  Work(
    id: Int,
    title: String,
    authors: String,
    chapters: String,
    fandom: String,
    rating: String,
    warnings: String,
    series: Option(String),
    summary: Option(String),
  )
}

pub fn create_table(conn: Connection) -> Result(Connection, Nil) {
  internal.create_table(
    conn,
    table_work,
    [
      "id INTEGER PRIMARY KEY", "title TEXT NOT NULL", "authors TEXT NOT NULL",
      "chapters TEXT NOT NULL", "fandom TEXT NOT NULL", "rating TEXT NOT NULL",
      "warnings TEXT NOT NULL", "series TEXT", "summary TEXT",
    ],
    False,
  )
}

// I was going to track update times to ensure that we don't overwrite metadata with
// outdated data from old emails but that's only a concern on initial sync.
// Lets ignore it.

fn work_from_sql() -> decode.Decoder(Work) {
  use id <- decode.field(0, decode.int)
  use title <- decode.field(1, decode.string)
  use authors <- decode.field(2, decode.string)
  use chapters <- decode.field(3, decode.string)
  use fandom <- decode.field(4, decode.string)
  use rating <- decode.field(5, decode.string)
  use warnings <- decode.field(6, decode.string)
  use series <- decode.field(7, decode.optional(decode.string))
  use summary <- decode.field(8, decode.optional(decode.string))
  Work(id, title, authors, chapters, fandom, rating, warnings, series, summary)
  |> decode.success
}

pub fn select_works(
  ids: List(Int),
  conn: Connection,
) -> Result(List(Work), Error) {
  select.new()
  |> select.select_cols([
    "id", "title", "authors", "chapters", "fandom", "rating", "warnings",
    "series", "summary",
  ])
  |> select.from_table(table_work)
  |> select.where(where.col("id") |> where.in(ids |> list.map(where.int)))
  |> select.to_query
  |> sqlite.run_read_query(work_from_sql(), conn)
}
