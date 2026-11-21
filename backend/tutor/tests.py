from types import SimpleNamespace
from unittest import mock

from django.contrib.auth import get_user_model
from django.test import SimpleTestCase, TestCase

from courses.models import Chunk, Course, Document
from tutor.services.retriever import (
    MIN_SIMILARITY,
    find_relevant_chunks,
    notes_are_relevant,
)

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


def make_document(course):
    return Document.objects.create(
        course=course,
        original_name="notes.pdf",
        kind=Document.Kind.NOTES,
        file_type=Document.FileType.PDF,
        status=Document.Status.READY,
    )


def add_chunk(course, document, index, embedding, text):
    return Chunk.objects.create(
        document=document,
        course=course,
        page_number=index + 1,
        chunk_index=index,
        text=text,
        embedding=embedding,
    )


class RetrieverTests(TestCase):
    def setUp(self):
        self.alice = make_user("alice@example.com")
        self.course = Course.objects.create(owner=self.alice, name="Organic Chemistry")
        self.document = make_document(self.course)

    def search(self, question_vector, question="What is an alkene?", **kwargs):
        # Patch the name where it is looked up (in the retriever module), so the
        # real embedding model is never loaded.
        with mock.patch(
            "tutor.services.retriever.embed_text", return_value=question_vector
        ) as fake_embed:
            chunks = find_relevant_chunks(self.course, question, **kwargs)
        return chunks, fake_embed

    def test_nearest_chunks_come_first_with_similarity(self):
        add_chunk(self.course, self.document, 0, vector(0.0, 1.0), "far")
        add_chunk(self.course, self.document, 1, vector(1.0, 0.0), "exact")
        add_chunk(self.course, self.document, 2, vector(0.6, 0.8), "near")
        chunks, _ = self.search(vector(1.0, 0.0))
        self.assertEqual([c.text for c in chunks], ["exact", "near", "far"])
        self.assertAlmostEqual(chunks[0].similarity, 1.0, places=4)
        self.assertAlmostEqual(chunks[1].similarity, 0.6, places=4)
        self.assertAlmostEqual(chunks[2].similarity, 0.0, places=4)

    def test_returns_at_most_k_chunks(self):
        add_chunk(self.course, self.document, 0, vector(1.0, 0.0), "best")
        add_chunk(self.course, self.document, 1, vector(0.6, 0.8), "second")
        add_chunk(self.course, self.document, 2, vector(0.0, 1.0), "third")
        chunks, _ = self.search(vector(1.0, 0.0), k=2)
        self.assertEqual([c.text for c in chunks], ["best", "second"])

    def test_only_searches_the_given_course(self):
        add_chunk(self.course, self.document, 0, vector(0.0, 1.0), "alice's weak match")
        bob = make_user("bob@example.com")
        bobs_course = Course.objects.create(owner=bob, name="Bob's course")
        add_chunk(bobs_course, make_document(bobs_course), 0, vector(1.0, 0.0), "bob's perfect match")
        chunks, _ = self.search(vector(1.0, 0.0))
        self.assertEqual([c.text for c in chunks], ["alice's weak match"])

    def test_course_without_notes_returns_empty_list(self):
        chunks, _ = self.search(vector(1.0, 0.0))
        self.assertEqual(chunks, [])

    def test_question_is_embedded_once(self):
        _, fake_embed = self.search(vector(1.0, 0.0), question="What is an alkene?")
        fake_embed.assert_called_once_with("What is an alkene?")

    def test_kinds_limits_the_search_to_those_document_kinds(self):
        past_paper = Document.objects.create(
            course=self.course,
            original_name="paper.pdf",
            kind="past_paper",
            file_type=Document.FileType.PDF,
            status=Document.Status.READY,
        )
        add_chunk(self.course, self.document, 0, vector(0.0, 1.0), "from notes")
        add_chunk(self.course, past_paper, 1, vector(1.0, 0.0), "from past paper")

        chunks, _ = self.search(vector(1.0, 0.0), kinds=("notes",))
        self.assertEqual([c.text for c in chunks], ["from notes"])
        chunks, _ = self.search(vector(1.0, 0.0), kinds=("past_paper",))
        self.assertEqual([c.text for c in chunks], ["from past paper"])
        chunks, _ = self.search(vector(1.0, 0.0))
        self.assertEqual(len(chunks), 2)


class NotesAreRelevantTests(SimpleTestCase):
    def test_no_chunks_is_not_relevant(self):
        self.assertFalse(notes_are_relevant([]))

    def test_weak_best_match_is_not_relevant(self):
        chunks = [SimpleNamespace(similarity=MIN_SIMILARITY - 0.01)]
        self.assertFalse(notes_are_relevant(chunks))

    def test_match_at_the_cutoff_is_relevant(self):
        chunks = [SimpleNamespace(similarity=MIN_SIMILARITY)]
        self.assertTrue(notes_are_relevant(chunks))