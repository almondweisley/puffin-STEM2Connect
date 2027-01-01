//Signing in with the email and password the student registered with in the app
import { useState } from 'react'
function SignInPage() {
    const [email, setEmail] = useState('')
    const [password, setPassword] = useState('')
    
    //Stops the browser's own form sending, which would reload the page
    function handleSubmit(event) {
        event.preventDefault()
        console.log('Signing in as', email)
    }
    return (
        <main className="auth-page">
            <h1>Sign in</h1>
            <p>Sign in to see your courses, plans and practice.</p>
            <form onSubmit={handleSubmit}>
                <label htmlFor="email">Email</label>
                <input id="email" type="email" autoComplete="email" required 
                value={email} onChange={(event) => setEmail(event.target.value)}/>
                <label htmlFor="password">Password</label>
                <input id="password" type="password" autoComplete="current-password" required 
                value={password} onChange={(event) => setPassword(event.target.value)}/>
                <button type="submit" className="button primary">Sign in</button>
            </form>
        </main>
    )
}



export default SignInPage