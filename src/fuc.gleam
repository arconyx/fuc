/// The Cloudflare execution context provides methods to handle
/// worker lifecycles. It can also pass properties.
/// 
/// ### See also
/// - https://developers.cloudflare.com/workers/runtime-apis/context
pub type Context

/// The Cloudflare representation of an incoming email.
/// 
/// The email contents are only available as a ReadableStream.
/// This is a bit of a pain.
/// 
/// ### See also
/// - https://developers.cloudflare.com/email-routing/email-workers/runtime-api/#forwardableemailmessage-definition
pub type Email

/// The Cloudflare environment provides access to any Cloudflare APIs
/// that have been configured for this worker.
/// 
/// ### See also
/// - https://developers.cloudflare.com/workers/runtime-apis/bindings/
pub type Environment

/// An incoming HTTP request. This is what triggers the fetch handler.
/// 
/// ### See also
/// - https://developers.cloudflare.com/workers/runtime-apis/request/
pub type Request

/// An outgoing HTTP response. This is what the fetch handler constructs
/// to reply to a request.
/// 
/// ### See also
/// - https://developers.cloudflare.com/workers/runtime-apis/response/
pub type Response

/// A ReadableStreamReader streams chunks of bytes to the user.
/// 
/// This is created by calling `getReader()` on the `ReadableStream`
/// of the raw email contents provided in the cloudflare `Email` object.
/// This is technically a `ReadableStreamDefaultReader`.
/// 
/// - https://developers.cloudflare.com/workers/runtime-apis/streams/readablestream/
/// - https://developer.mozilla.org/en-US/docs/Web/API/ReadableStream
/// - https://developer.mozilla.org/en-US/docs/Web/API/ReadableStream/getReader
pub type ReadableStreamReader

/// A SizedSteam is a ReadableStream(Reader) where we know the length
/// of the content that will be streamed. It tracks the amount read.
pub type SizedStream {
  PendingStream(reader: ReadableStreamReader, expected_size: Int)
  ActiveStream(reader: ReadableStreamReader, expected_size: Int, size_read: Int)
  CompletedStream
}

pub fn handle_email(email: Email, env: Environment, ctx: Context) -> Nil {
  todo
}

pub fn handle_request(
  request: Request,
  env: Environment,
  ctx: Context,
) -> Response {
  todo
}

/// Get the raw email contents as a reader over a byte stream.
/// 
/// This locks the stream to the reader and thus at most one reader
/// can exist at a time. Calling this function repeatedly will error
/// until the lock is released.
@external(javascript, "./fuc_ffi.mjs", "email_raw_stream")
fn email_raw_stream(email: Email) -> Result(ReadableStreamReader, String)

/// Return the size of the raw email.
/// 
/// Cloudflare doesn't specify what exactly this is beyond 'number'
/// but I assume it is a non-negative integer number of bytes.
@external(javascript, "./fuc_ffi.mjs", "email_raw_size")
fn email_raw_size(email: Email) -> Int

/// Log errors using JS's `console.error()`
/// 
/// Strictly speaking we can pass any JS value to this function but for
/// Gleam's sake we'll say only strings.
/// 
/// ### See also
/// - https://developer.mozilla.org/en-US/docs/Web/API/console/error_static
@external(javascript, "./fuc_ffi.mjs", "error")
fn log_error(data: String) -> Nil

fn get_email_stream(email: Email) -> Result(SizedStream, Nil) {
  case email_raw_stream(email) {
    Ok(stream) -> email_raw_size(email) |> PendingStream(stream, _) |> Ok
    Error(msg) -> {
      log_error("Unable to create email stream reader: " <> msg)
      Error(Nil)
    }
  }
}
