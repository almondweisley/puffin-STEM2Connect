//Keeps the login tokens in the browser, and uses them for requests that need a login
import { apiRequest } from '../../core/api/apiClient.js'
import { endpoints } from '../../core/api/endpoints.js'

const KEY = 'puffin.tokens'

//The saved { access, refresh } tokens, or null when nobody is signed in
export function readTokens() {
    return JSON.parse(localStorage.getItem(KEY))
}

function saveTokens(tokens) {
    localStorage.setItem(KEY, JSON.stringify(tokens))
}

export async function signIn(email, password) {
    saveTokens(await apiRequest(endpoints.login, { method: 'POST', body: { email, password } }))
}

export function signOut() {
    localStorage.removeItem(KEY)
}

//Sends a request with the access token. If it has expired, renews it once and tries again
export async function authorizedRequest(path, options) {
    const { access, refresh } = readTokens()
    try {
        return await apiRequest(path, { ...options, token: access })
    } catch (problem) {
        if (problem.status !== 401) throw problem
    }
    const renewed = await apiRequest(endpoints.refreshToken, { method: 'POST', body: { refresh } })
    saveTokens({ access: renewed.access, refresh })
    return apiRequest(path, { ...options, token: renewed.access })
}
