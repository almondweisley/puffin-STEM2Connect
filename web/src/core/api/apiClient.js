// Sends requests to the Puffin API, like lib/core/api/api_client.dart in the app
import { API_URL } from './endpoints.js'

// An answer the server refused, for example 401 for a wrong password.
// status is the HTTP code, and data is the JSON the server sent back (or null).
export class ApiError extends Error {
  constructor(status, data) {
    super(data?.detail ?? `Request failed with status ${status}`)
    this.name = 'ApiError'
    this.status = status
    this.data = data
  }
}

// Sends one request and returns the server's JSON answer.
// Pass body to send JSON, and token to send the login token.
export async function apiRequest(path, { method = 'GET', body, token } = {}) {
  const headers = {}
  if (body) headers['Content-Type'] = 'application/json'
  if (token) headers.Authorization = `Bearer ${token}`

  const response = await fetch(API_URL + path, {
    method,
    headers,
    body: body ? JSON.stringify(body) : undefined,
  })

  // Some answers have no JSON (an empty body, or an HTML error page), so use null then
  const data = await response.json().catch(() => null)
  if (!response.ok) throw new ApiError(response.status, data)
  return data
}
