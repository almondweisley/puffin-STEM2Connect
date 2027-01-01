//Signing in with the email and password the student registered with in the app
import { useState } from 'react'
import { Link, Navigate, useNavigate } from 'react-router'
import { readTokens, signIn } from './authSession.js'
import './auth.css'

//Turns a failed sign-in into a sentence a student can act on
function describeSignInError(problem) {
    if (problem.status === 401) return "That email and password don't match an account."
    if (problem.status) return `The server had a problem (${problem.status}). Please try again.`
    return "Can't reach Puffin. Check your data or Wi-Fi and try again."
}

function SignInPage() {
    const [email, setEmail] = useState('')
    const [password, setPassword] = useState('')
    const [error, setError] = useState('')
    const [busy, setBusy] = useState(false)
    const navigate = useNavigate()

    //Sends the details to the API ourselves, so the page doesn't reload
    async function handleSubmit(event) {
        event.preventDefault()
        setError('')
        setBusy(true)
        try {
            await signIn(email, password)
            navigate('/account')
        } catch (problem) {
            setError(describeSignInError(problem))
            setBusy(false)
        }
    }

    if (readTokens()) return <Navigate to="/account" replace />

    return (
        <main className="auth-page">
            <h1>Sign in</h1>
            <p>Use the email and password from your Puffin app.</p>
            <form onSubmit={handleSubmit}>
                <label htmlFor="email">Email</label>
                <input id="email" type="email" autoComplete="email" required
                value={email} onChange={(event) => setEmail(event.target.value)}/>
                <label htmlFor="password">Password</label>
                <input id="password" type="password" autoComplete="current-password" required
                value={password} onChange={(event) => setPassword(event.target.value)}/>
                {error && <p role="alert">{error}</p>}
                <button type="submit" className="button primary" disabled={busy}>
                    {busy ? 'Signing in…' : 'Sign in'}
                </button>
                {busy && <p>This can take up to a minute while the server wakes up.</p>}
            </form>
            <p><Link to="/">Back to the home page</Link></p>
        </main>
    )
}

export default SignInPage
