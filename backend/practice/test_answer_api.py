from unittest import mock

from django.conf import settings
from django.contrib.auth import get_user_model
from django.core.cache import cache
from django.urls import reverse
from rest_framework.test import APITestCase

from ai.gemini_client import AIBlockedError, AIUnavailableError
from courses.models import Course, Topic
from practice.models import Attempt, Question
from practice.services.answer_marker import (
    MAX_ANSWER_CHARS,
    AlreadyAnsweredError,
    MarkingReplyError,
)

User = get_user_model()

MARK = "practice.views.mark_answer"
GENERATE = "practice.views.generate_questions"
GUIDE = "1 mark each for any 2 of: easier to read; avoids repeated code."


def make_user(email):
    return User.objects.create_user(
        email=email,
        password="Kenya-Study-2026!",
        university="UoN",
        accepted_ai_notice=True,
    )


def make_question(topic):
    return Question.objects.create(
        topic=topic,
        text="State two advantages of functions.",
        marking_guide=GUIDE,
        max_marks=2,
    )


class AnswerApiTests(APITestCase):
    @classmethod
    def setUpTestData(cls):
        cls.alice = make_user("alice@example.com")
        cls.bob = make_user("bob@example.com")
        cls.course = Course.objects.create(owner=cls.alice, name="C++")
        cls.topic = Topic.objects.create(course=cls.course, title="Functions", order=1)
        cls.question = make_question(cls.topic)

    def setUp(self):
        # Throttle counters live in the cache; start every test with them empty.
        cache.clear()
        self.addCleanup(cache.clear)
        self.client.force_authenticate(user=self.alice)
        self.url = reverse("practice-answer", args=[self.question.id])

    def make_attempt(self):
        return Attempt.objects.create(
            question=self.question,
            answer_text="Easier to read.",
            marks_awarded=1,
            feedback="Good start.",
        )

    def post(self, payload, url=None, **patch_options):
        # The marker itself is replaced, so no search or Gemini call happens.
        with mock.patch(MARK, **patch_options) as fake_mark:
            response = self.client.post(url or self.url, payload, format="json")
        return response, fake_mark

    def burst_limit(self):
        rate = settings.REST_FRAMEWORK["DEFAULT_THROTTLE_RATES"]["practice_burst"]
        return int(rate.split("/")[0])

    def test_returns_marks_feedback_and_the_marking_guide(self):
        response, fake_mark = self.post(
            {"answer": "  Easier to read.  "}, return_value=self.make_attempt()
        )
        self.assertEqual(response.status_code, 201)
        self.assertEqual(
            set(response.data),
            {"id", "question", "marks_awarded", "max_marks", "feedback",
             "marking_guide", "created_at"},
        )
        self.assertEqual(response.data["marks_awarded"], 1)
        self.assertEqual(response.data["max_marks"], 2)
        self.assertEqual(response.data["feedback"], "Good start.")
        self.assertEqual(response.data["marking_guide"], GUIDE)
        # The answer is trimmed, and the question is the student's own.
        fake_mark.assert_called_once_with(self.question, "Easier to read.")

    def test_invalid_input_gives_400_and_never_calls_the_marker(self):
        bad_payloads = [
            {},
            {"answer": ""},
            {"answer": "   "},
            {"answer": None},
            {"answer": ["a list"]},
            {"answer": "x" * (MAX_ANSWER_CHARS + 1)},
        ]
        for payload in bad_payloads:
            with self.subTest(payload=payload):
                response, fake_mark = self.post(payload, return_value=None)
                self.assertEqual(response.status_code, 400)
                fake_mark.assert_not_called()

    def test_already_answered_gives_409(self):
        response, _ = self.post(
            {"answer": "Again."},
            side_effect=AlreadyAnsweredError("You have already answered this question."),
        )
        self.assertEqual(response.status_code, 409)
        self.assertEqual(
            response.data["detail"], "You have already answered this question."
        )

    def test_unusable_or_unavailable_ai_gives_503(self):
        for error in (MarkingReplyError("Bad reply."), AIUnavailableError("The AI is busy.")):
            with self.subTest(error=error):
                response, _ = self.post({"answer": "Easier to read."}, side_effect=error)
                self.assertEqual(response.status_code, 503)
                self.assertEqual(response.data["detail"], str(error))

    def test_blocked_answer_gives_422_not_503(self):
        response, _ = self.post(
            {"answer": "Easier to read."},
            side_effect=AIBlockedError("The AI can't answer this question."),
        )
        self.assertEqual(response.status_code, 422)
        self.assertEqual(response.data["detail"], "The AI can't answer this question.")

    def test_other_students_question_gives_404_and_never_calls_the_marker(self):
        bobs_course = Course.objects.create(owner=self.bob, name="Bob's course")
        bobs_topic = Topic.objects.create(course=bobs_course, title="Bob", order=1)
        bobs_question = make_question(bobs_topic)
        response, fake_mark = self.post(
            {"answer": "Easier to read."},
            url=reverse("practice-answer", args=[bobs_question.id]),
            return_value=None,
        )
        self.assertEqual(response.status_code, 404)
        fake_mark.assert_not_called()

    def test_missing_question_gives_404(self):
        response, fake_mark = self.post(
            {"answer": "Easier to read."},
            url=reverse("practice-answer", args=[999999]),
            return_value=None,
        )
        self.assertEqual(response.status_code, 404)
        fake_mark.assert_not_called()

    def test_requires_login(self):
        self.client.force_authenticate(user=None)
        response, fake_mark = self.post({"answer": "Easier to read."}, return_value=None)
        self.assertEqual(response.status_code, 401)
        fake_mark.assert_not_called()

    def test_get_is_not_allowed(self):
        response = self.client.get(self.url)
        self.assertEqual(response.status_code, 405)

    def test_too_many_answers_in_a_minute_gives_429(self):
        attempt = self.make_attempt()
        for _ in range(self.burst_limit()):
            response, _ = self.post({"answer": "Easier to read."}, return_value=attempt)
            self.assertEqual(response.status_code, 201)
        response, fake_mark = self.post({"answer": "Easier to read."}, return_value=attempt)
        self.assertEqual(response.status_code, 429)
        fake_mark.assert_not_called()

    def test_generating_and_answering_share_one_throttle_budget(self):
        attempt = self.make_attempt()
        generate_url = reverse("practice-generate", args=[self.course.id])
        for _ in range(self.burst_limit()):
            with mock.patch(GENERATE, return_value=[]):
                self.client.post(generate_url, {"topic": self.topic.id}, format="json")
        response, fake_mark = self.post({"answer": "Easier to read."}, return_value=attempt)
        self.assertEqual(response.status_code, 429)
        fake_mark.assert_not_called()