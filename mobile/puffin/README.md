# Puffin

Puffin is the Flutter app for our STEM2Connect Education track entry. A student uploads a unit's course outline, lecture notes and past papers. Puffin turns them into a study plan, a tutor that answers from their notes, and practice quizzes.

## What's in the app

Students sign in first. Creating an account needs an email, a password and their university. They must also accept a notice that their uploaded files and questions are sent to an AI provider (Google Gemini).

After that, the app has four tabs:

- **Courses**: add a unit and upload its course pack (PDFs or photos). Each unit shows the topics found in its outline (the syllabus map) and its files. A file the server couldn't read shows the reason, and can be removed and uploaded again.
- **Plan**: pick the exam or CAT date and the server builds a week-by-week plan, ending with a revision week. Students tick off tasks. When practice shows a weak topic, the app offers to rebuild the plan so that topic moves up.
- **Tutor**: ask questions about the notes. Each answer links to the page it came from. Answers from general knowledge are marked "Not in your notes". Hint-first mode is on by default: the tutor gives hints and guiding questions first, and the full answer only when the student asks.
- **Practice**: quizzes in the style of past papers, feedback on each answer, flashcards, and a weak-topics view.

## Running it

You need Flutter 3.44 or newer.

```sh
flutter pub get
flutter run -d chrome        # or an Android phone or emulator
```

The app talks to the Puffin Django backend in `backend/`. Set the server address with `--dart-define`. The address must end in `/api`:

```sh
flutter run -d chrome --dart-define=API_URL=https://your-server.example.com/api
```

Without `API_URL`, the app expects a local Django dev server:

- `http://10.0.2.2:8000/api` on the Android emulator
- `http://localhost:8000/api` everywhere else

Debug Android builds can use plain `http`; release builds need `https`. Running in Chrome needs CORS enabled on the backend.

The paths the app calls are listed in `lib/core/api/endpoints.dart`. Each model's `fromJson` shows the JSON it expects.

### On a real phone

On a phone, `localhost` is the phone itself, and `10.0.2.2` only works in the emulator. To use a backend running on your computer:

1. Start Django so other devices can reach it: `python manage.py runserver 0.0.0.0:8000`.
2. Add your computer's Wi-Fi address (for example `192.168.1.20`) to `ALLOWED_HOSTS` in `backend/.env`. Otherwise Django answers every request with "400 Bad Request".
3. Put the phone on the same Wi-Fi, and allow port 8000 through the computer's firewall.
4. Build a debug APK with that address:

   ```sh
   flutter build apk --debug --dart-define=API_URL=http://192.168.1.20:8000/api
   ```

The address is fixed when the APK is built, so rebuild if your computer's address changes. Two other options:

- **USB cable**: run `adb reverse tcp:8000 tcp:8000`, and a debug build can use `API_URL=http://localhost:8000/api`.
- **Release builds**: these need an `https` address, for example from a tunnel such as ngrok or cloudflared.

## What the backend supports so far

| Feature | Endpoints | Status |
|---|---|---|
| Accounts | `/api/auth/register/`, `login/`, `refresh/`, `me/` | On `master` |
| Units, files and topics | `/api/courses/`, `/api/documents/`, `/api/courses/{id}/topics/`, `/api/courses/{id}/extract-topics/` | On `master` |
| Study plan | `GET /api/courses/{id}/plan/` | On `dev` only |
| Tutor | `POST /api/courses/{id}/tutor/` | Not built yet |
| Practice | `/api/courses/{id}/quiz/`, `flashcards/`, `answers/`, `/api/questions/{id}/mark/` | Not built yet |

Until an endpoint exists, the app says "Puffin's server can't do this yet". Saved questions and flashcards still work offline.

Uploads and topic finding can take minutes, because the server reads each file before it replies. The app waits up to 10 minutes for them.

## Signing in

- The backend's login token lasts an hour. The app renews it in the background with the refresh token, which lasts 7 days. After that, the student signs in again.
- Signing out removes everything saved on the phone.
- When a login just runs out, signing back in as the same student keeps what was saved.
- Signing in as a different student clears the previous student's data first.

## Offline mode

Courses, study plans, tutor chats, quiz questions and flashcards are saved on the phone with Hive, so revision still works without data bundles.

- Multiple-choice questions are marked on the phone.
- Short answers are marked by the server. When offline, the student compares their answer with the model answer and marks it themselves.
- Answers are saved straight away and queued. The queue is sent when the phone is back online: once a minute, or when the cloud button on My Courses is tapped.
- Weak topics are worked out on the phone from recent answers, and the plan moves them up on the phone too.

## Project layout

```
lib/
  core/        API client and login tokens, offline storage and sync, router, theme, shared widgets
  features/
    auth/      sign up, sign in, account menu
    courses/   upload, syllabus map, unit switcher
    planner/   study plan
    tutor/     notes-grounded chat
    practice/  quizzes, flashcards, weak topics
```

Each feature has `models/`, `data/` (talks to the API and the phone's storage), `providers/` (Riverpod state) and `screens/`.

## Tests

```sh
flutter test
flutter analyze
```
