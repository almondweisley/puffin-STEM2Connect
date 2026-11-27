from unittest import mock

from django.conf import settings
from django.test import SimpleTestCase
from google.genai import errors

from ai import embeddings
from ai.gemini_client import BUSY_MESSAGE, AIUnavailableError

DIMENSIONS = settings.EMBEDDING_DIMENSIONS


def vector(*start):
    """A full-size vector that begins with these numbers and is zero after them."""
    return list(start) + [0.0] * (DIMENSIONS - len(start))


class EmbedTests(SimpleTestCase):
    """embed_texts() and embed_text() with a fake Gemini client: no network."""

    def run_embed(self, call, *args, values=None, side_effect=None):
        """Call `call(*args)` where Gemini answers each text with `values`, or `side_effect`."""
        client = mock.Mock()

        def answer(model, contents, config):
            return mock.Mock(embeddings=[mock.Mock(values=values or vector(3.0, 4.0)) for _ in contents])

        client.models.embed_content.side_effect = side_effect or answer
        with mock.patch.object(embeddings, "_get_client", return_value=client):
            try:
                return call(*args)
            finally:
                self.calls = client.models.embed_content.call_args_list

    def test_vectors_are_scaled_to_length_one(self):
        result = self.run_embed(embeddings.embed_texts, ["a chunk"])
        self.assertEqual(len(result), 1)
        self.assertEqual(len(result[0]), DIMENSIONS)
        self.assertAlmostEqual(result[0][0], 0.6)
        self.assertAlmostEqual(result[0][1], 0.8)

    def test_note_chunks_are_embedded_as_documents(self):
        self.run_embed(embeddings.embed_texts, ["chunk one", "chunk two"])
        (call,) = self.calls
        self.assertEqual(call.kwargs["model"], settings.GEMINI_EMBEDDING_MODEL)
        self.assertEqual(call.kwargs["contents"], ["chunk one", "chunk two"])
        self.assertEqual(call.kwargs["config"].task_type, "RETRIEVAL_DOCUMENT")
        self.assertEqual(call.kwargs["config"].output_dimensionality, DIMENSIONS)

    def test_a_question_is_embedded_as_a_query(self):
        result = self.run_embed(embeddings.embed_text, "What is a function?")
        self.assertEqual(len(result), DIMENSIONS)
        (call,) = self.calls
        self.assertEqual(call.kwargs["contents"], ["What is a function?"])
        self.assertEqual(call.kwargs["config"].task_type, "RETRIEVAL_QUERY")

    def test_many_chunks_are_sent_100_at_a_time(self):
        texts = [f"chunk {i}" for i in range(250)]
        result = self.run_embed(embeddings.embed_texts, texts)
        self.assertEqual(len(result), 250)
        self.assertEqual([len(call.kwargs["contents"]) for call in self.calls], [100, 100, 50])
        self.assertEqual(self.calls[2].kwargs["contents"][-1], "chunk 249")

    def test_no_texts_means_no_request(self):
        self.assertEqual(self.run_embed(embeddings.embed_texts, []), [])
        self.assertEqual(self.calls, [])

    def test_a_gemini_error_becomes_the_busy_message(self):
        busy = errors.ServerError(503, {"error": {"message": "busy", "status": "UNAVAILABLE"}})
        with self.assertRaises(AIUnavailableError) as raised:
            self.run_embed(embeddings.embed_texts, ["a chunk"], side_effect=busy)
        self.assertEqual(str(raised.exception), BUSY_MESSAGE)

    def test_vectors_of_the_wrong_size_are_refused(self):
        with self.assertRaises(ValueError):
            self.run_embed(embeddings.embed_texts, ["a chunk"], values=[1.0] * 768)
