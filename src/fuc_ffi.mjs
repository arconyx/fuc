import { Ok, Error } from "./gleam.mjs";

export function email_text_stream(email) {
    try {
        return Ok(
            email.raw
                .pipeThrough(new TextDecoderStream())
                .getReader()
        )
    } catch (error) {
        Error(error.message)
    }
}

export function read_from_stream(stream, callback) {
    stream.read().then(({ done, value }) => {
        if (done) {
            callback(Error(undefined))
        } else {
            callback(Ok(value))
        }
    })
}

export function error(data) {
    console.error(data)
}