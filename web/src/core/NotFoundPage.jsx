//Shown for any address the site does not have

import { Link } from 'react-router'

function NotFoundPage() {
    return (
        <main>
            <h1>Page not found</h1>
            <p>
                There's nothing at this address. <Link to="/">Go to the home page</Link>
            </p>
        </main>
    )
}

export default NotFoundPage