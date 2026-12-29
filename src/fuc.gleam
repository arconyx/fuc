import daemonic
import envoy
import fuc/context.{type Context}
import fuc/database/unified.{type WorkWithUpdateCount}
import fuc/database/update.{type UpdateRow}
import fuc/database/works.{type Work}
import gleam/erlang/process
import gleam/http
import gleam/int
import gleam/list
import gleam/option.{None, Some}
import gleam/otp/static_supervisor
import gleam/string
import gleam/string_tree.{type StringTree}
import logging
import mist
import sqlight
import wisp.{type Request, type Response}
import wisp/wisp_mist

// ////////////// ENTRY POINT ///////////////

/// Entry point
/// Starts server
pub fn main() {
  logging.configure()
  get_log_level()
  |> logging.set_level()

  let daemon = daemonic.configure()

  let config = context.load_context()

  // We don't use any cookies or anything else signed
  // so this changing on restart is fine
  let secret_key_base = wisp.random_string(64)

  case config {
    Ok(ctx) -> {
      let server =
        route_request(_, ctx)
        |> wisp_mist.handler(secret_key_base)
        |> mist.new()
        |> mist.bind("localhost")
        |> mist.port(ctx.port)
        |> mist.supervised()

      let sup =
        static_supervisor.new(static_supervisor.OneForOne)
        |> daemonic.add_watchdog(daemon)
        |> static_supervisor.add(server)
        |> static_supervisor.start()

      case sup {
        Ok(_) -> {
          daemonic.ready_daemon(daemon)
          process.sleep_forever()
        }
        Error(e) -> {
          wisp.log_critical("Unable to start server: " <> string.inspect(e))
        }
      }
    }
    Error(e) -> {
      wisp.log_critical("Unable to load configuration: " <> string.inspect(e))
    }
  }

  wisp.log_info("Stopping...")
  process.sleep(500)
  // give logging a chance to finish
}

fn get_log_level() -> logging.LogLevel {
  case envoy.get("FUC_LOG_LEVEL") {
    Ok(level) ->
      case string.lowercase(level) {
        "debug" -> logging.Debug
        "info" -> logging.Info
        "notice" -> logging.Notice
        "warning" | "warn" -> logging.Warning
        "error" -> logging.Error
        "critical" -> logging.Critical
        // If the variable is set but we can't pass it fall
        // back to logging everything. This means things like
        // FUC_LOG_LEVEL=1 or =all work.
        _ -> logging.Debug
      }
    // If the variable is unset then just go for the info logging
    Error(_) -> logging.Info
  }
}

// /////////// REQUEST HANDLING ///////////////

/// Middleware to wrap requests and implement some generic handling for them
/// - Method types are overriden if requested by caller
/// - Requests are logged
///  - Crashes return 500
///  - HEAD requests are redirected to GET
fn gracefully_wrap_requests(
  req: wisp.Request,
  handle_request: fn(wisp.Request) -> wisp.Response,
) -> wisp.Response {
  let req = wisp.method_override(req)
  use req <- wisp.csrf_known_header_protection(req)
  use <- wisp.log_request(req)
  use <- wisp.rescue_crashes
  use req <- wisp.handle_head(req)

  handle_request(req)
}

/// Method override allows changing message types when calling from the browser
/// (we shouldn't need this - I think it only matters for JS?)
/// Route requests to a handler
fn route_request(req: Request, ctx: Context) -> Response {
  use req <- gracefully_wrap_requests(req)

  case wisp.path_segments(req) {
    // matches `/`
    [] -> home_page(req, ctx)
    ["work", id] -> work_page(req, ctx, id)
    ["work", id, "read"] -> delete_all_updates_for_work(req, ctx, id)
    ["work", work_id, "update", update_id, "read"] ->
      delete_update(req, ctx, work_id:, update_id:)
    _ -> wisp.not_found()
  }
}

// ////////// ENDPOINTS ////////////////////////

fn page(body: StringTree) -> StringTree {
  string_tree.from_string(
    "<!DOCTYPE html><html><head><meta name=\"viewport\" content=\"width=device-width\"/></head><body>",
  )
  |> string_tree.append_tree(body)
  |> string_tree.append("</body></html>")
}

fn work_to_list_item(work: WorkWithUpdateCount) -> String {
  "<p><a href='/work/"
  <> int.to_string(work.id)
  <> "'>"
  <> work.title
  <> "</a> by "
  <> work.authors
  <> " ("
  <> int.to_string(work.count)
  <> " updates)</p>"
}

// TODO: Consider sorting by time instead of update count
// Or just handle it on the frontend
fn generate_work_list(ctx: Context) -> StringTree {
  case unified.select_works_with_updates(ctx.database_connection) {
    Ok([]) -> "<p>No works found</p>" |> string_tree.from_string
    Ok(works) -> list.map(works, work_to_list_item) |> string_tree.from_strings
    Error(e) -> {
      wisp.log_error("Error generating work list: " <> string.inspect(e))
      string_tree.from_string("<p>Error generating work list<p>")
    }
  }
}

// Handle GET requests to the site root
fn home_page(req: Request, ctx: Context) -> Response {
  use <- wisp.require_method(req, http.Get)

  let body =
    generate_work_list(ctx)
    |> page
    |> string_tree.to_string()

  wisp.ok()
  |> wisp.html_body(body)
}

fn handle_sql_error(e: sqlight.Error, msg: String) -> Response {
  wisp.log_error(msg <> "\n" <> string.inspect(e))
  wisp.internal_server_error()
}

fn work_to_html(work: Work) -> StringTree {
  let html =
    string_tree.from_strings([
      "<h1>",
      work.title,
      "</h1>",
      "<p> by ",
      work.authors,
      "</p>",
      "<p> Chapters: ",
      work.chapters,
      "</p>",
      "<p> Fandom: ",
      work.fandom,
      "</p>",
      "<p> Rating: ",
      work.rating,
      "</p>",
      "<p> Warnings: ",
      work.warnings,
      "</p>",
      "<form action='/work/",
      int.to_string(work.id),
      "/read?_method=DELETE' method='POST'><button type='submit'>Mark all read</button></form>",
    ])

  let series = case work.series {
    Some(series) if series != "" ->
      string_tree.from_strings(["<p> Series: ", series, "</p>"])
    _ -> string_tree.new()
  }

  let summary = case work.summary {
    Some(summary) if summary != "" ->
      string_tree.from_strings(["<p> Summary: ", summary, "</p>"])
    _ -> string_tree.new()
  }

  html |> string_tree.append_tree(series) |> string_tree.append_tree(summary)
}

fn construct_update_url(up: UpdateRow) -> String {
  let base = "https://archiveofourown.org/works/" <> int.to_string(up.work_id)

  case up.chapter_id {
    Some(id) -> base <> "/chapters/" <> int.to_string(id)
    None -> base
  }
}

// I recognise I'm being very inconsistent with ways of constructing html in this file
// I'm just experimenting to see what I like best
// There's a note in the string_tree docs that regular string concat may be faster
// on erlang than string trees
fn update_to_html(up: UpdateRow) -> String {
  let html =
    "<h3><a href='"
    <> construct_update_url(up)
    <> "' target='_blank'>"
    <> up.title
    <> "</a></h3>"

  let html = case up.summary {
    Some(summary) -> html <> "<p>" <> summary
    None -> html
  }

  html
  <> "</p>"
  <> "<form action='/work/"
  <> int.to_string(up.work_id)
  <> "/update/"
  <> int.to_string(up.id)
  <> "/read?_method=DELETE' method='POST'><button type='submit'>Mark read</button></form>"
}

fn work_page(req: Request, ctx: Context, id: String) -> Response {
  use <- wisp.require_method(req, http.Get)

  case int.parse(id) {
    Ok(id) ->
      case works.select_works([id], ctx.database_connection) {
        Ok([work]) ->
          case update.select_updates_for_work(id, ctx.database_connection) {
            Ok(updates) -> {
              let html =
                work_to_html(work)
                |> string_tree.append_tree(
                  string_tree.from_strings([
                    "<h2>Updates</h2>",
                    ..list.map(updates, update_to_html)
                  ]),
                )
                |> page
                |> string_tree.to_string()

              wisp.ok()
              |> wisp.html_body(html)
            }
            Error(e) ->
              handle_sql_error(
                e,
                "Error fetching updates for work " <> int.to_string(id) <> ":",
              )
          }
        Ok([]) -> wisp.not_found()
        Ok([_, ..]) -> {
          wisp.log_error(
            "Somehow got multiple works with the same id ("
            <> int.to_string(id)
            <> "), wtf.",
          )
          wisp.internal_server_error()
        }
        Error(e) ->
          handle_sql_error(
            e,
            "Error fetching work " <> int.to_string(id) <> ":",
          )
      }

    Error(_) -> wisp.not_found()
  }
}

fn delete_update(
  req: Request,
  ctx: Context,
  work_id work_id_str: String,
  update_id update_id_str: String,
) {
  use <- wisp.require_method(req, http.Delete)
  // DON'T MIX UP THE IDS

  case int.parse(work_id_str), int.parse(update_id_str) {
    Ok(work_id), Ok(update_id) ->
      case update.delete_update(ctx.database_connection, work_id:, update_id:) {
        Error(_) -> wisp.internal_server_error()
        Ok(_) -> wisp.redirect("/work/" <> work_id_str)
      }
    _, _ -> wisp.not_found()
  }
}

fn delete_all_updates_for_work(req: Request, ctx: Context, work_id: String) {
  use <- wisp.require_method(req, http.Delete)

  case int.parse(work_id) {
    Ok(work_id) ->
      case update.delete_updates_for_work(work_id, ctx.database_connection) {
        Error(_) -> wisp.internal_server_error()
        Ok(_) -> wisp.redirect("/")
      }
    __ -> wisp.not_found()
  }
}
