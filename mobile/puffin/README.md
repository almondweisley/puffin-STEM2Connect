# Puffin

Puffin is the Flutter app for our STEM2Connect Education track entry. A student uploads a unit's course outline, lecture notes and past papers. Puffin turns them into a study plan, a tutor that answers from their notes, and practice quizzes.

## What's in the app

The app has four tabs:

- **Courses**: add a unit and upload its course pack (PDFs or photos). Each unit shows the topics found in its outline (the syllabus map) and its files.
- **Plan**: pick the exam or CAT date and get a week-by-week plan. Students tick off tasks. When practice shows a weak topic, the app offers to rebuild the plan so that topic moves up.
- **Tutor**: ask questions about the notes. Each answer links to the page it came from. Answers from general knowledge are marked "Not in your notes". Hint-first mode is on by default: the tutor gives hints and guiding questions first, and the full answer only when the student asks.
- **Practice**: quizzes in the style of past papers, feedback on each answer, flashcards, and a weak-topics view.

## Running it

You need Flutter 3.44 or newer.

```sh
flutter pub get
flutter run -d chrome        # or an Android phone or emulator
```

The app talks to the Puffin backend. Set the server address with `--dart-define`:

```sh
flutter run -d chrome --dart-define=API_URL=https://your-server.example.com/api
```

Without `API_URL`, the app expects a local Django dev server: `http://10.0.2.2:8000/api` on the Android emulator, and `http://localhost:8000/api` everywhere else. Debug Android builds can use plain `http`; release builds need `https`. Running in Chrome needs CORS enabled on the backend.

The paths the app calls are listed in `lib/core/api/endpoints.dart`. Each model's `fromJson` shows the JSON it expects.

## Offline mode

Courses, study plans, tutor chats, quiz questions and flashcards are saved on the phone with Hive, so revision still works without data bundles.

- Multiple-choice questions are marked on the phone.
- Short answers are marked by the server. When offline, the student compares their answer with the model answer and marks it themselves.
- Answers are saved straight away and queued. The queue is sent when the phone is back online: once a minute, or when the cloud button on My Courses is tapped.

## Project layout

```
lib/
  core/        API client, offline storage and sync, router, theme, shared widgets
  features/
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
