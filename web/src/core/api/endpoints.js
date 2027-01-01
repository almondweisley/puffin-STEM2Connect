//Every backend path the website calls, relative to API_URL

export const API_URL =
  import.meta.env.VITE_API_URL ?? 'https://puffin-stem2connect.onrender.com/api'

export const endpoints = {
    login: '/auth/login/',
    refreshToken: '/auth/refresh/',
    me: '/auth/me/',
  }
  