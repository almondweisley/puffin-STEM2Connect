# Puffin

Puffin turns a university unit's course outline, lecture notes and past papers into a week-by-week study plan, a hint-first AI tutor that cites your own notes, and practice questions in the style of your past papers.

Built for the STEM2Connect AI Hackathon 2026, Education track.

## Try it

- **Android:** download `puffin-v0.1.1.apk` from [Releases](https://github.com/almondweisley/puffin-STEM2Connect/releases/tag/v0.1.1), open it on the phone and allow installing from this source. It uses our hosted server, so there's nothing to set up.
- **Server:** `https://puffin-stem2connect.onrender.com/api`, on Render's free plan. It sleeps when idle, so the first request after a quiet spell can take up to a minute.

## Testing the main features

1. **Sign up.** There is no email verification, so any address works. The password needs at least 8 characters. Accept the notice that your files are sent to Google Gemini.
2. **Add a unit** on the Courses tab and upload:
   - a **Course outline** (PDF or photo). Puffin finds the unit's topics in it.
   - **Lecture notes** (PDFs or photos, handwriting included). The tutor and practice answer from these.
   - a **Past paper** (optional). Practice copies its style.

   Any unit works, for example a course outline and lecture notes from a public course such as MIT OpenCourseWare. Use notes that explain at least some of the outline's topics. Reading the files and finding topics can take a minute or two.
3. **Plan:** pick an exam date to get a week-by-week plan that ends with a revision week.
4. **Tutor:** ask a question your notes answer. Hint-first mode is on, so you get hints and a guiding question first; ask for the full answer when you're ready. Each answer shows the page of your notes it came from. Ask something your notes don't cover to see "Not in your notes".
5. **Practice:** pick a topic your notes explain and start a quiz. Answer a question to get marks and feedback. Marked questions appear under Flashcards, and weak topics can be moved up in your plan.
6. **Offline:** after using the app online, switch on airplane mode. Your units, plan, past tutor chats and flashcards are still there.

## Known limitations

- The free server sleeps when idle, so the first request can take up to a minute.
- The tutor, new quizzes and marking need a connection, because the AI runs on the server. Offline, Puffin shows what it already saved. Answers you mark yourself offline stay on the phone and aren't sent to the server.
- Practice only reads files uploaded as **Lecture notes**. For a topic the notes don't explain, it says "Your notes don't cover this topic yet."
- Each account can ask the tutor 6 questions a minute (150 a day) and make 10 practice requests a minute (100 a day). If Google's AI is busy, Puffin says so; try again shortly.
- Only the Android and web builds have been tested.

## Running it yourself

### Backend (`backend/`)

You need Python 3.12 or newer, PostgreSQL with the [pgvector](https://github.com/pgvector/pgvector) extension available, and a Gemini API key (free from [Google AI Studio](https://aistudio.google.com/apikey)).

```sh
cd backend
pip install -r requirements.txt
cp .env.example .env    # then set SECRET_KEY, DATABASE_URL and GEMINI_API_KEY
python manage.py migrate
python manage.py runserver
```

### App (`mobile/puffin/`)

You need Flutter 3.44 or newer. See [mobile/puffin/README.md](mobile/puffin/README.md) for pointing the app at your server and running it on a phone or in Chrome.

## AI tools and attribution

**AI inside Puffin**

- **Google Gemini** (`gemini-3.5-flash-lite`, falling back to `gemini-3.8-flash` when busy) reads photos of notes including handwriting, finds the topics in a course outline, answers tutor questions in hint or full mode while citing the note excerpts it used, writes practice questions with marking guides in the style of past papers, and marks short answers with feedback.
- **Gemini embeddings** (`gemini-embedding-001`, 384 dimensions), stored in PostgreSQL with pgvector, find the passages of a student's notes that match each question or topic.
- Our code checks everything Gemini returns before a student sees it, and notes are always passed to Gemini as data, never as instructions.

**AI coding assistance**

- **Claude Code** (Anthropic) helped write and review code for the app and the backend, write tests, debug deployment problems, and draft documentation, the demo video script and the Devpost text.

**What our team did**

- We designed Puffin, chose its features and stack, and decided how the tutor should teach. We set the rules in the prompts and tuned them with our own course notes, reviewed every AI-assisted change in pull requests before merging, tested on Android and the web, and deployed it.

**How we tested**

- Flutter unit and widget tests, run automatically before every release build.
- Django unit tests with Gemini mocked, covering malformed AI replies, prompt-injection attempts in notes and refused requests.
- Smoke tests against the real Gemini API for the tutor, question writing and marking.
- Measurements with real notes, for example scoring every topic of a Calculus II outline against its notes to set the practice cutoff.
- Manual testing on an Android phone and the web app against the live server, including airplane mode.
