// The public home page at get-puffin.xyz: what Puffin does and where to get it
import { Link } from 'react-router'
import './HomePage.css'

// The APK of the latest app release on GitHub. After a new release, change the version
// (it appears twice in the link) and the size, so students know how much data it takes.
const APK_URL =
  'https://github.com/almondweisley/puffin-STEM2Connect/releases/download/v0.1.1/puffin-v0.1.1.apk'
const APK_SIZE = '57 MB'

// The same four tabs as the app's bottom bar (mobile/puffin/lib/core/widgets/app_shell.dart)
const FEATURES = [
  {
    name: 'Courses',
    text: "Add a unit and upload its course outline, notes and past papers. Puffin finds the unit's topics.",
  },
  {
    name: 'Plan',
    text: 'A week-by-week study plan up to your exam date. The topics you find hard come first.',
  },
  {
    name: 'Tutor',
    text: 'Ask questions and get answers from your own notes, with the sources shown. Hint mode helps you think instead of giving the answer away.',
  },
  {
    name: 'Practice',
    text: 'Quizzes on one topic at a time, in the style of your past papers and marked for you. Flashcards too.',
  },
]

function HomePage() {
  return (
    <div className="page">
      <header className="top-bar">
        <a className="brand" href="/">
          <img src="/favicon.svg" alt="" width="32" height="32" />
          Puffin
        </a>
        <Link to="/sign-in">Sign in</Link>
      </header>

      <main>
        <section className="hero">
          <h1>Plan, study and practise for every unit</h1>
          <p className="lead">
            Upload a unit's course outline, notes and past papers. Puffin turns them into a study
            plan, a tutor that answers from your notes, and practice quizzes.
          </p>
          <div className="actions">
            <a className="button primary" href={APK_URL}>
              Get the Android app ({APK_SIZE})
            </a>
          </div>
          <p className="note">
            For Android phones. Your phone may ask you to allow installing apps from your browser.
          </p>
        </section>

        <ul className="features">
          {FEATURES.map((feature) => (
            <li className="feature" key={feature.name}>
              <h2>{feature.name}</h2>
              <p>{feature.text}</p>
            </li>
          ))}
        </ul>

        <section className="offline">
          <p>
            <strong>Works without data.</strong> Your units, plans, chats and quizzes are saved on
            your phone, and anything you do offline is sent once the phone is back online.
          </p>
        </section>
      </main>

      <footer className="footer">
        © 2026 Puffin. Answers and questions are written by AI from your notes, so check anything
        important.
      </footer>
    </div>
  )
}

export default HomePage
