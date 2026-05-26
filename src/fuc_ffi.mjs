import { Ok, Error } from "./gleam.mjs";

export function email_raw_stream(email) {
    try {
        return Ok(email.raw.getReader())
    } catch (error) {
        Error(error.message)
    }
}

export function email_raw_size(email) {
    return email.rawSize
}

export function error(data) {
    console.error(data)
}