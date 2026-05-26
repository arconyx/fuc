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
