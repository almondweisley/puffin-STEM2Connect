import secrets
import time
from pathlib import Path

from django.contrib.auth import get_user_model
from django.core.cache import cache
from django.core.files.uploadedfile import SimpleUploadedFile
from django.core.management.base import BaseCommand, CommandError
from rest_framework.test import APIClient

from courses.models import Course
from tutor.services.retriever import MIN_SIMILARITY, find_relevant_chunks

User = get_user_model()

SMOKE_EMAIL = "smoke-test@example.com"


def response_body(response):
    """The data of an API response, or the start of the raw body for other responses."""
    if hasattr(response, "data"):
        return response.data
    return response.content.decode("utf-8", errors="replace")[:300]


class Command(BaseCommand):
    help = "Upload a notes PDF and ask the tutor questions through the real API."

    def add_arguments(self, parser):
        parser.add_argument("pdf", help="Path to a notes PDF")
        parser.add_argument("questions", help="Text file with one question per line")
        parser.add_argument("--mode", choices=["full", "hint"], default="full")
        parser.add_argument(
            "--pause", type=float, default=5.0, help="Seconds to wait between questions"
        )
        parser.add_argument(
            "--cleanup", action="store_true", help="Delete the test data at the end"
        )

    def handle(self, *args, **options):
        pdf_path = Path(options["pdf"])
        questions_path = Path(options["questions"])
        for path in (pdf_path, questions_path):
            if not path.is_file():
                raise CommandError(f"File not found: {path}")
        questions = [
            line.strip()
            for line in questions_path.read_text(encoding="utf-8").splitlines()
            if line.strip()
        ]
        if not questions:
            raise CommandError("The questions file is empty.")

        # Start clean: deleting the old test user also deletes its courses,
        # documents and files.
        User.objects.filter(email=SMOKE_EMAIL).delete()
        user = User.objects.create_user(
            email=SMOKE_EMAIL,
            password=secrets.token_urlsafe(24),
            university="Smoke test",
            accepted_ai_notice=True,
        )
        course = Course.objects.create(owner=user, name="Smoke test course")
        client = APIClient(HTTP_HOST="localhost")
        client.force_authenticate(user=user)

        self.stdout.write(f"Uploading {pdf_path.name} ...")
        started = time.monotonic()
        upload = SimpleUploadedFile(
            pdf_path.name, pdf_path.read_bytes(), content_type="application/pdf"
        )
        response = client.post(
            "/api/documents/",
            {"course": course.id, "kind": "notes", "file": upload},
            format="multipart",
        )
        if response.status_code != 201 or response.data.get("status") != "ready":
            raise CommandError(
                f"Upload did not finish: HTTP {response.status_code}, {response_body(response)}"
            )
        self.stdout.write(
            f"Ready in {time.monotonic() - started:.1f}s: "
            f"{response.data['page_count']} pages, {course.chunks.count()} chunks, "
            f"OCR used: {response.data['ocr_used']}"
        )

        for number, question in enumerate(questions, start=1):
            if number > 1:
                time.sleep(options["pause"])  # stay under the free-tier rate limit
            cache.clear()  # keep our own per-minute throttle out of the way
            best = find_relevant_chunks(course, question)[0]
            started = time.monotonic()
            response = client.post(
                f"/api/courses/{course.id}/ask/",
                {"question": question, "mode": options["mode"]},
                format="json",
            )
            seconds = time.monotonic() - started

            verdict = "above" if best.similarity >= MIN_SIMILARITY else "BELOW"
            self.stdout.write("")
            self.stdout.write(f"Q{number}: {question}")
            self.stdout.write(
                f"  best match: {best.similarity:.2f} on page {best.page_number} "
                f"({verdict} the {MIN_SIMILARITY} cutoff)"
            )
            if response.status_code != 200:
                self.stdout.write(f"  HTTP {response.status_code}: {response_body(response)}")
                continue
            result = response.data
            self.stdout.write(f"  source: {result['source']}   time: {seconds:.1f}s")
            self.stdout.write(f"  answer: {result['answer']}")
            for source in result["sources"]:
                ocr = " (OCR)" if source["from_ocr"] else ""
                self.stdout.write(f"  from: {source['document']} p.{source['page']}{ocr}")

        if options["cleanup"]:
            user.delete()
            self.stdout.write("\nTest data deleted.")