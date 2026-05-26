import { handle_request, handle_email } from "./fuc.js"

export default {
    async fetch(request, env, ctx) {
        return handle_request(request, env, ctx)
    },

    async email(message, env, ctx) {
        return handle_email(message, env, ctx)
    },
}