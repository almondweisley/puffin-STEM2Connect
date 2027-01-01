//The signed-in student's details, and signing out
import { useEffect, useState } from 'react'
import { Link, useNavigate } from 'react-router'
import { endpoints } from '../../core/api/endpoints.js'
import { authorizedRequest, readTokens, signOut } from './authSession.js'
import './auth.css'

function AccountPage() {
    const [account, setAccount] = useState(null)
    const [error, setError] = useState('')
    const navigate = useNavigate()

    //Loads the account when the page opens. Without a working login, goes to the sign-in page
    useEffect(() => {
        async function load() {
            try {
                if (readTokens()) return setAccount(await authorizedRequest(endpoints.me))
            } catch (problem) {
                if (problem.status !== 401) {
                    return setError("Can't load your account. Check your data or Wi-Fi, then refresh the page.")
                }
                signOut()
            }
            navigate('/sign-in', { replace: true })
        }
        load()
    }, [navigate])

    function handleSignOut() {
        signOut()
        navigate('/')
    }

    return (
        <main className="auth-page">
            <h1>Your account</h1>
            {error && <p role="alert">{error}</p>}
            {!account && !error && <p>Loading…</p>}
            {account && (
                <>
                    <dl>
                        <dt>Email</dt>
                        <dd>{account.email}</dd>
                        <dt>University</dt>
                        <dd>{account.university}</dd>
                        <dt>Joined</dt>
                        <dd>{new Date(account.date_joined).toLocaleDateString()}</dd>
                    </dl>
                    <p>Your units, plans and practice are in the Puffin app.</p>
                    <button type="button" className="button primary" onClick={handleSignOut}>Sign out</button>
                </>
            )}
            <p><Link to="/">Back to the home page</Link></p>
        </main>
    )
}

export default AccountPage
