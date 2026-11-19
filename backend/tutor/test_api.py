from unittest import mock

from django.conf import settings
from django.contrib.auth import get_user_model
from django.core.cache import cache
from django.urls import reverse
from rest_framework.test import APITestCase

from ai.gemini_client import AIBlockedError, AIUnavailableError
from courses.models import Course
from tutor.services.answerer import AnswerError, NoNotesError

User = get_user_model()

ANSWER = {
    "mode": "full",
    "source": "notes",
    "notice": None,
    "answer": "Alkenes contain a C=C double bond.",
    "sources": [{"document_id": 1, "document": "notes.pdf", "page": 3, "from_ocr": False}],
}


def make_user(email):
    return User.objects.create_user(
        email=email,
        password="Kenya-Study-2026!",
        university="UoN",
        accepted_ai_notice=True,
    )


class AskApiTests(APITestCase):
    def setUp(self):
        # Throttle counters live in the cache; start every test with them empty.
        cache.clear()
        self.addCleanup(cache.clear)
        self.alice = make_user("alice@example.com")
        self.bob = make_user("bob@example.com")
        self.client.force_authenticate(user=self.alice)
        self.course = Course.objects.create(owner=self.alice, name="Organic Chemistry")
        self.url = reverse("course-ask", args=[self.course.id])

    def post(self, payload, url=None, **patch_options):
        # The tutor itself is replaced, so no database search or Gemini call happens.
        with mock.patch("tutor.views.answer_question", **patch_options) as fake_tutor:
            response = self.client.post(url or self.url, payload, format="json")
        return response, fake_tutor

    def burst_limit(self):
        rate = settings.REST_FRAMEWORK["DEFAULT_THROTTLE_RATES"]["ask_burst"]
        return int(rate.split("/")[0])

    def test_returns_the_tutors_answer(self):
        response, fake_tutor = self.post(
            {"question": "  What is an alkene?  ", "mode": "hint"}, return_value=ANSWER
        )
        self.assertEqual(response.status_code, 200)
        self.assertEqual(response.data, ANSWER)
        # The question is trimmed, and the course is the student's own.
        fake_tutor.assert_called_once_with(self.course, "What is an alkene?", "hint")

    def test_mode_defaults_to_full(self):
        _, fake_tutor = self.post({"question": "What is an alkene?"}, return_value=ANSWER)
        fake_tutor.assert_called_once_with(self.course, "What is an alkene?", "full")

    def test_invalid_input_gives_400_and_never_calls_the_tutor(self):
        bad_payloads = [
            {},
            {"question": ""},
            {"question": "   "},
            {"question": "x" * 1001},
            {"question": "What is an alkene?", "mode": "shout"},
        ]
        for payload in bad_payloads:
            with self.subTest(payload=payload):
                response, fake_tutor = self.post(payload, return_value=ANSWER)
                self.assertEqual(response.status_code, 400)
                fake_tutor.assert_not_called()

    def test_course_without_notes_gives_400(self):
        response, _ = self.post(
            {"question": "What is an alkene?"},
            side_effect=NoNotesError("Upload your notes first."),
        )
        self.assertEqual(response.status_code, 400)
        self.assertEqual(response.data["detail"], "Upload your notes first.")

    def test_unusable_or_unavailable_ai_gives_503(self):
        for error in (AnswerError("Bad reply."), AIUnavailableError("The AI is busy.")):
            with self.subTest(error=error):
                response, _ = self.post({"question": "What is an alkene?"}, side_effect=error)
                self.assertEqual(response.status_code, 503)
                self.assertEqual(response.data["detail"], str(error))

    def test_blocked_question_gives_422_not_503(self):
        # AIBlockedError is a kind of AIUnavailableError, but it must not become a 503:
        # retrying a refused question never helps, and the app shows a different message.
        response, _ = self.post(
            {"question": "What is an alkene?"},
            side_effect=AIBlockedError("The AI can't answer this question."),
        )
        self.assertEqual(response.status_code, 422)
        self.assertEqual(response.data["detail"], "The AI can't answer this question.")

    def test_other_users_course_gives_404_and_never_calls_the_tutor(self):
        bobs_course = Course.objects.create(owner=self.bob, name="Bob's course")
        response, fake_tutor = self.post(
            {"question": "What is an alkene?"},
            url=reverse("course-ask", args=[bobs_course.id]),
            return_value=ANSWER,
        )
        self.assertEqual(response.status_code, 404)
        fake_tutor.assert_not_called()

    def test_requires_login(self):
        self.client.force_authenticate(user=None)
        response, fake_tutor = self.post({"question": "What is an alkene?"}, return_value=ANSWER)
        self.assertEqual(response.status_code, 401)
        fake_tutor.assert_not_called()

    def test_get_is_not_allowed(self):
        response = self.client.get(self.url)
        self.assertEqual(response.status_code, 405)

    def test_too_many_questions_in_a_minute_gives_429(self):
        for _ in range(self.burst_limit()):
            response, _ = self.post({"question": "What is an alkene?"}, return_value=ANSWER)
            self.assertEqual(response.status_code, 200)
        response, fake_tutor = self.post({"question": "What is an alkene?"}, return_value=ANSWER)
        self.assertEqual(response.status_code, 429)
        fake_tutor.assert_not_called()

    def test_one_students_limit_does_not_affect_another_student(self):
        for _ in range(self.burst_limit() + 1):
            self.post({"question": "What is an alkene?"}, return_value=ANSWER)
        # Alice is now throttled. Bob is a different student with his own count.
        self.client.force_authenticate(user=self.bob)
        bobs_course = Course.objects.create(owner=self.bob, name="Bob's course")
        response, _ = self.post(
            {"question": "What is an alkene?"},
            url=reverse("course-ask", args=[bobs_course.id]),
            return_value=ANSWER,
        )
        self.assertEqual(response.status_code, 200)