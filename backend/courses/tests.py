import shutil
import tempfile
from datetime import timedelta
from pathlib import Path
from unittest import mock

import pymupdf
from django.contrib.auth import get_user_model
from django.core.files.uploadedfile import SimpleUploadedFile
from django.db import DataError, transaction
from django.test import TestCase, override_settings
from django.urls import reverse
from django.utils import timezone
from pgvector.django import CosineDistance
from rest_framework import status
from rest_framework.test import APITestCase

from ai.gemini_client import AIUnavailableError

from .models import Chunk, Course, Document, Topic

User = get_user_model()


def vector(*values):
    """A 384-number vector: the given values first, then zeros."""
    return list(values) + [0.0] * (384 - len(values))


def make_user(email):
    return User.objects.create_user(
        email=email,
        password="Kenya-Study-2026!",
        university="UoN",
        accepted_ai_notice=True,
    )


class ChunkVectorSearchTests(TestCase):
    def setUp(self):
        user = make_user("tester@example.com")
        self.course = Course.objects.create(owner=user, name="Organic Chemistry", code="SCH 201")
        self.document = Document.objects.create(
            course=self.course,
            file="documents/test/notes.pdf",
            original_name="notes.pdf",
            kind=Document.Kind.NOTES,
            file_type=Document.FileType.PDF,
        )

    def make_chunk(self, index, text, embedding):
        return Chunk.objects.create(
            document=self.document,
            course=self.course,
            page_number=index + 1,
            chunk_index=index,
            text=text,
            embedding=embedding,
        )

    def test_closest_chunk_comes_first(self):
        self.make_chunk(0, "Alkenes undergo addition reactions.", vector(1.0, 0.0))
        self.make_chunk(1, "Photosynthesis happens in chloroplasts.", vector(0.0, 1.0))

        question = vector(0.9, 0.1)
        results = Chunk.objects.filter(course=self.course).order_by(
            CosineDistance("embedding", question)
        )

        self.assertEqual(results[0].text, "Alkenes undergo addition reactions.")

    def test_embedding_must_have_384_numbers(self):
        with self.assertRaises(DataError):
            with transaction.atomic():
                self.make_chunk(0, "Too short", [1.0, 2.0])


class CourseApiTests(APITestCase):
    def setUp(self):
        self.alice = make_user("alice@example.com")
        self.bob = make_user("bob@example.com")
        self.client.force_authenticate(user=self.alice)
        self.list_url = reverse("course-list")

    def detail_url(self, course):
        return reverse("course-detail", args=[course.id])

    def test_create_sets_owner_and_tidies_code(self):
        response = self.client.post(
            self.list_url, {"name": "Organic Chemistry", "code": " sch 201 "}, format="json"
        )
        self.assertEqual(response.status_code, status.HTTP_201_CREATED)
        self.assertEqual(response.data["code"], "SCH 201")
        self.assertNotIn("owner", response.data)
        course = Course.objects.get(id=response.data["id"])
        self.assertEqual(course.owner, self.alice)

    def test_cannot_create_course_for_someone_else(self):
        response = self.client.post(
            self.list_url, {"name": "Sneaky", "owner": self.bob.id}, format="json"
        )
        self.assertEqual(response.status_code, status.HTTP_201_CREATED)
        course = Course.objects.get(id=response.data["id"])
        self.assertEqual(course.owner, self.alice)

    def test_list_shows_only_my_courses(self):
        Course.objects.create(owner=self.alice, name="Mine")
        Course.objects.create(owner=self.bob, name="Bob's")
        response = self.client.get(self.list_url)
        self.assertEqual(response.status_code, status.HTTP_200_OK)
        names = [course["name"] for course in response.data]
        self.assertEqual(names, ["Mine"])

    def test_other_users_course_is_not_found(self):
        bobs_course = Course.objects.create(owner=self.bob, name="Bob's")
        url = self.detail_url(bobs_course)
        for send in (self.client.get, self.client.patch, self.client.delete):
            response = send(url)
            self.assertEqual(response.status_code, status.HTTP_404_NOT_FOUND)
        self.assertTrue(Course.objects.filter(id=bobs_course.id).exists())

    def test_past_exam_date_is_rejected(self):
        yesterday = timezone.localdate() - timedelta(days=1)
        response = self.client.post(
            self.list_url, {"name": "Late", "exam_date": yesterday.isoformat()}, format="json"
        )
        self.assertEqual(response.status_code, status.HTTP_400_BAD_REQUEST)
        self.assertIn("exam_date", response.data)

    def test_login_required(self):
        self.client.force_authenticate(user=None)
        response = self.client.get(self.list_url)
        self.assertEqual(response.status_code, status.HTTP_401_UNAUTHORIZED)


TEST_MEDIA_ROOT = tempfile.mkdtemp()
PNG_BYTES = b"\x89PNG\r\n\x1a\n" + b"\x00" * 100


def make_pdf_bytes(text):
    pdf = pymupdf.open()
    pdf.new_page().insert_text((72, 72), text)
    return pdf.tobytes()


@override_settings(MEDIA_ROOT=TEST_MEDIA_ROOT)
class DocumentApiTests(APITestCase):
    @classmethod
    def tearDownClass(cls):
        shutil.rmtree(TEST_MEDIA_ROOT, ignore_errors=True)
        super().tearDownClass()

    def setUp(self):
        self.alice = make_user("alice@example.com")
        self.bob = make_user("bob@example.com")
        self.course = Course.objects.create(owner=self.alice, name="Organic Chemistry")
        self.client.force_authenticate(user=self.alice)
        self.list_url = reverse("document-list")

    def upload(self, data, name, course=None):
        return self.client.post(
            self.list_url,
            {
                "course": (course or self.course).id,
                "kind": "notes",
                "file": SimpleUploadedFile(name, data),
            },
            format="multipart",
        )

    def test_upload_typed_pdf_is_processed(self):
        response = self.upload(
            make_pdf_bytes("Markovnikov's rule: hydrogen adds to the carbon with more hydrogens."),
            "notes.pdf",
        )
        self.assertEqual(response.status_code, status.HTTP_201_CREATED)
        self.assertEqual(response.data["status"], "ready")
        self.assertEqual(response.data["file_type"], "pdf")
        self.assertNotIn("file", response.data)
        document = Document.objects.get(id=response.data["id"])
        self.assertEqual(document.chunks.count(), 1)
        self.assertTrue(Path(document.file.path).exists())

    @mock.patch(
        "courses.services.document_processor.ocr_image",
        return_value="Handwritten notes: alkenes decolourise bromine water.",
    )
    def test_upload_photo_uses_ocr(self, fake_ocr):
        response = self.upload(PNG_BYTES, "photo.png")
        self.assertEqual(response.status_code, status.HTTP_201_CREATED)
        self.assertEqual(response.data["status"], "ready")
        self.assertTrue(response.data["ocr_used"])
        fake_ocr.assert_called_once()
        chunk = Document.objects.get(id=response.data["id"]).chunks.get()
        self.assertTrue(chunk.from_ocr)

    def test_rejects_unsupported_file(self):
        response = self.upload(b"MZ this is really a program", "notes.pdf")
        self.assertEqual(response.status_code, status.HTTP_400_BAD_REQUEST)
        self.assertIn("file", response.data)
        self.assertEqual(Document.objects.count(), 0)

    def test_cannot_upload_to_someone_elses_course(self):
        bobs_course = Course.objects.create(owner=self.bob, name="Bob's")
        response = self.upload(make_pdf_bytes("Some notes."), "notes.pdf", course=bobs_course)
        self.assertEqual(response.status_code, status.HTTP_400_BAD_REQUEST)
        self.assertIn("course", response.data)
        self.assertEqual(Document.objects.count(), 0)

    def test_cannot_see_someone_elses_document(self):
        bobs_course = Course.objects.create(owner=self.bob, name="Bob's")
        bobs_document = Document.objects.create(
            course=bobs_course,
            file="documents/x.pdf",
            original_name="x.pdf",
            kind="notes",
            file_type="pdf",
        )
        response = self.client.get(reverse("document-detail", args=[bobs_document.id]))
        self.assertEqual(response.status_code, status.HTTP_404_NOT_FOUND)

    def test_deleting_document_removes_file(self):
        response = self.upload(make_pdf_bytes("Notes about alkenes and alkynes."), "notes.pdf")
        path = Path(Document.objects.get(id=response.data["id"]).file.path)
        with self.captureOnCommitCallbacks(execute=True):
            response = self.client.delete(reverse("document-detail", args=[response.data["id"]]))
        self.assertEqual(response.status_code, status.HTTP_204_NO_CONTENT)
        self.assertFalse(path.exists())

    def test_deleting_course_removes_its_files(self):
        response = self.upload(make_pdf_bytes("Notes about alkenes and alkynes."), "notes.pdf")
        path = Path(Document.objects.get(id=response.data["id"]).file.path)
        with self.captureOnCommitCallbacks(execute=True):
            self.client.delete(reverse("course-detail", args=[self.course.id]))
        self.assertFalse(path.exists())


class TopicApiTests(APITestCase):
    def setUp(self):
        self.alice = make_user("alice@example.com")
        self.course = Course.objects.create(owner=self.alice, name="Organic Chemistry")
        self.client.force_authenticate(user=self.alice)
        self.extract_url = reverse("course-extract-topics", args=[self.course.id])
        self.topics_url = reverse("course-topics", args=[self.course.id])

    def add_outline(self, text):
        outline = Document.objects.create(
            course=self.course,
            file="documents/test/outline.pdf",
            original_name="outline.pdf",
            kind=Document.Kind.OUTLINE,
            file_type=Document.FileType.PDF,
            status=Document.Status.READY,
        )
        Chunk.objects.create(
            document=outline,
            course=self.course,
            page_number=1,
            chunk_index=0,
            text=text,
            embedding=vector(1.0),
        )

    @mock.patch("courses.services.topic_extractor.generate")
    def test_extract_saves_topics_in_order(self, fake_generate):
        self.add_outline("Week 1: Alkanes. Week 2: Alkenes.")
        fake_generate.return_value = (
            '{"topics": [{"title": "Alkanes", "description": ""},'
            ' {"title": "", "description": "no title, should be skipped"},'
            ' {"title": "Alkenes", "description": "Addition reactions"}]}'
        )
        response = self.client.post(self.extract_url)
        self.assertEqual(response.status_code, status.HTTP_200_OK)
        self.assertEqual([t["title"] for t in response.data], ["Alkanes", "Alkenes"])
        self.assertEqual([t["order"] for t in response.data], [1, 2])

        response = self.client.get(self.topics_url)
        self.assertEqual(response.status_code, status.HTTP_200_OK)
        self.assertEqual([t["title"] for t in response.data], ["Alkanes", "Alkenes"])

    def test_extract_without_outline_gives_clear_error(self):
        response = self.client.post(self.extract_url)
        self.assertEqual(response.status_code, status.HTTP_400_BAD_REQUEST)
        self.assertIn("outline", response.data["detail"])

    @mock.patch(
        "courses.services.topic_extractor.generate",
        side_effect=AIUnavailableError("The AI is busy right now. Please try again in a minute."),
    )
    def test_ai_busy_gives_503_and_keeps_old_topics(self, fake_generate):
        self.add_outline("Week 1: Alkanes.")
        Topic.objects.create(course=self.course, title="Old topic", order=1)
        response = self.client.post(self.extract_url)
        self.assertEqual(response.status_code, status.HTTP_503_SERVICE_UNAVAILABLE)
        titles = list(self.course.topics.values_list("title", flat=True))
        self.assertEqual(titles, ["Old topic"])

    def test_cannot_touch_someone_elses_topics(self):
        bob = make_user("bob@example.com")
        bobs_course = Course.objects.create(owner=bob, name="Bob's")

        response = self.client.get(reverse("course-topics", args=[bobs_course.id]))
        self.assertEqual(response.status_code, status.HTTP_404_NOT_FOUND)

        response = self.client.post(reverse("course-extract-topics", args=[bobs_course.id]))
        self.assertEqual(response.status_code, status.HTTP_404_NOT_FOUND)