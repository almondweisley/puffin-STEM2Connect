// The root of the website, like lib/app.dart in the Flutter app. Each address and its page

import { Routes, Route } from 'react-router'
import HomePage from './features/home/HomePage.jsx'
import SignInPage from './features/auth/SignInPage.jsx'
import AccountPage from './features/auth/AccountPage.jsx'
import NotFoundPage from './core/NotFoundPage.jsx'

function App() {
  return (
    <Routes>
      <Route path="/" element={<HomePage />} />
      <Route path="/sign-in" element={<SignInPage />} />
      <Route path="/account" element={<AccountPage />} />
      <Route path="*" element={<NotFoundPage />} />
    </Routes>
  )
}

export default App
