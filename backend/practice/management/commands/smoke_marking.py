import secrets
import time
from pathlib import Path

from django.core.cache import cache
from django.core.management.base import CommandError
from rest_framework.test import APIClient

from courses.models import Course, Topic
from practice.models import Question
from tutor.services.retriever import MIN_SIMILARITY, find_relevant_chunks

from .smoke_practice import SMOKE_EMAIL, Command as PracticeSmokeCommand, User, response_body

TOPIC = "Functions"
QUESTION = "State two advantages of using functions in a program."
# A deliberately imperfect guide, like the ones the generator sometimes writes: it
# misses an advantage that the notes do give. A fair marker must not punish that.
GUIDE = (
    "1 mark each for any 2 of: makes the program easier to read; "
    "splits the program into smaller manageable parts."
)
MAX_MARKS = 2

# (label, student answer, marks a fair marker should give)
CASES = [
    (
        "two valid advantages, one of them not in the guide",
        "They make a program easier to read, and you do not have to write the same code twice.",
        2,
    ),
    (
        "the same, with spelling mistakes",
        "it maks code esier to read and you dont repeat code",
        2,
    ),
    (
        "one advantage that is in the guide",
        "They make the program easier to read.",
        1,
    ),
    (
        "one valid advantage that is NOT in the guide",
        "You only have to write the code once and can reuse it.",
        1,
    ),
    (
        "plausible but wrong",
        "They make programs run much faster and use less memory.",
        0,
    ),
]


class Command(PracticeSmokeCommand):
    help = "Check how the marker treats fixed answers to a fixed question (uses real Gemini)."

    def add_arguments(self, parser):
        parser.add_argument("pdf", help="Path to the notes PDF that covers the topic")
        parser.add_argument(
            "--pause", type=float, default=5.0, help="Seconds to wait between requests"
        )
        parser.add_argument(
            "--cleanup", action="store_true", help="Delete the test data at the end"
        )

    def handle(self, *args, **options):
        pdf_path = Path(options["pdf"])
        if not pdf_path.is_file():
            raise CommandError(f"File not found: {pdf_path}")

        # Start clean: deleting the old test user also deletes everything it owns.
        User.objects.filter(email=SMOKE_EMAIL).delete()
        user = User.objects.create_user(
            email=SMOKE_EMAIL,
            password=secrets.token_urlsafe(24),
            university="Smoke test",
            accepted_ai_notice=True,
        )
        course = Course.objects.create(owner=user, name="Smoke test course")
        topic = Topic.objects.create(course=course, title=TOPIC, order=1)
        client = APIClient(HTTP_HOST="localhost")
        client.force_authenticate(user=user)

        self.upload(client, course, pdf_path, "notes")

        self.stdout.write("")
        self.stdout.write(f"Question ({MAX_MARKS} marks): {QUESTION}")
        self.stdout.write(f"Guide: {GUIDE}")
        matches = find_relevant_chunks(course, QUESTION, k=1, kinds=("notes",))
        if matches:
            best = matches[0]
            verdict = "above" if best.similarity >= MIN_SIMILARITY else "BELOW"
            self.stdout.write(
                f"Best notes match for the marker: {best.similarity:.2f} on page "
                f"{best.page_number} ({verdict} the {MIN_SIMILARITY} cutoff)"
            )

        as_expected = 0
        for number, (label, answer, expected) in enumerate(CASES, start=1):
            if number > 1:
                time.sleep(options["pause"])  # stay under the free-tier rate limit
            cache.clear()  # keep our own throttle out of the way
            # One fresh copy per case, because a question can only be answered once.
            question = Question.objects.create(
                topic=topic, text=QUESTION, marking_guide=GUIDE, max_marks=MAX_MARKS
            )
            started = time.monotonic()
            response = client.post(
                f"/api/practice/questions/{question.id}/answer/",
                {"answer": answer},
                format="json",
            )
            seconds = time.monotonic() - started

            self.stdout.write("")
            self.stdout.write(f"Case {number}: {label}")
            self.stdout.write(f"  answer: {answer}")
            if response.status_code != 201:
                self.stdout.write(f"  HTTP {response.status_code}: {response_body(response)}")
                continue
            data = response.data
            marks = data["marks_awarded"]
            verdict = "as expected" if marks == expected else f"DIFFERENT (expected {expected})"
            self.stdout.write(
                f"  marks: {marks}/{data['max_marks']}   {verdict}   time: {seconds:.1f}s"
            )
            self.stdout.write(f"  feedback: {data['feedback']}")
            if marks == expected:
                as_expected += 1

        self.stdout.write("")
        self.stdout.write(f"{as_expected} of {len(CASES)} marks as expected.")

        if options["cleanup"]:
            user.delete()
            self.stdout.write("Test data deleted.")