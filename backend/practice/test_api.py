from unittest import mock

from django.conf import settings
from django.contrib.auth import get_user_model
from django.core.cache import cache
from django.urls import reverse
from rest_framework.test import APITestCase

from ai.gemini_client import AIBlockedError, AIUnavailableError
from courses.models import Course, Topic
from practice.models import Question
from practice.services.question_generator import (
    NoNotesForTopicError,
    QuestionReplyError,
)

User = get_user_model()

SECRET_GUIDE = "SECRET: 1 mark for the C=C double bond."
GENERATE = "practice.views.generate_questions"


def make_user(email):
    return User.objects.create_user(
        email=email,
        password="Kenya-Study-2026!",
        university="UoN",
        accepted_ai_notice=True,
    )


def make_question(topic, text="What is an alkene?", marks=1):
    return Question.objects.create(
        topic=topic, text=text, marking_guide=SECRET_GUIDE, max_marks=marks
    )


class GenerateApiTests(APITestCase):
    @classmethod
    def setUpTestData(cls):
        cls.alice = make_user("alice@example.com")
        cls.bob = make_user("bob@example.com")
        cls.course = Course.objects.create(owner=cls.alice, name="Organic Chemistry")
        cls.topic = Topic.objects.create(course=cls.course, title="Alkenes", order=1)

    def setUp(self):
        # Throttle counters live in the cache; start every test with them empty.
        cache.clear()
        self.addCleanup(cache.clear)
        self.client.force_authenticate(user=self.alice)
        self.url = reverse("practice-generate", args=[self.course.id])

    def post(self, payload, url=None, **patch_options):
        # The generator itself is replaced, so no search or Gemini call happens.
        with mock.patch(GENERATE, **patch_options) as fake_generate:
            response = self.client.post(url or self.url, payload, format="json")
        return response, fake_generate

    def burst_limit(self):
        rate = settings.REST_FRAMEWORK["DEFAULT_THROTTLE_RATES"]["practice_burst"]
        return int(rate.split("/")[0])

    def test_returns_the_new_questions_without_the_marking_guide(self):
        question = make_question(self.topic, marks=2)
        response, _ = self.post({"topic": self.topic.id}, return_value=[question])
        self.assertEqual(response.status_code, 201)
        items = response.data["questions"]
        self.assertEqual(len(items), 1)
        self.assertEqual(
            set(items[0]), {"id", "topic", "text", "max_marks", "created_at"}
        )
        self.assertEqual(items[0]["text"], "What is an alkene?")
        self.assertEqual(items[0]["max_marks"], 2)
        self.assertNotIn("SECRET", response.content.decode())

    def test_count_is_passed_on_and_defaults_to_five(self):
        _, fake_generate = self.post(
            {"topic": self.topic.id, "count": 3}, return_value=[]
        )
        fake_generate.assert_called_once_with(self.topic, 3)
        _, fake_generate = self.post({"topic": self.topic.id}, return_value=[])
        fake_generate.assert_called_once_with(self.topic, 5)

    def test_invalid_input_gives_400_and_never_calls_the_generator(self):
        bobs_course = Course.objects.create(owner=self.bob, name="Bob's course")
        bobs_topic = Topic.objects.create(course=bobs_course, title="Bob", order=1)
        other_topic = Topic.objects.create(
            course=Course.objects.create(owner=self.alice, name="Physics"),
            title="Waves",
            order=1,
        )
        bad_payloads = [
            {},
            {"topic": "abc"},
            {"topic": 999999},
            {"topic": bobs_topic.id},  # another student's topic
            {"topic": other_topic.id},  # my own topic, but of a different course
            {"topic": self.topic.id, "count": 0},
            {"topic": self.topic.id, "count": 11},
            {"topic": self.topic.id, "count": "many"},
        ]
        for payload in bad_payloads:
            with self.subTest(payload=payload):
                response, fake_generate = self.post(payload, return_value=[])
                self.assertEqual(response.status_code, 400)
                fake_generate.assert_not_called()

    def test_notes_that_do_not_cover_the_topic_give_400(self):
        response, _ = self.post(
            {"topic": self.topic.id},
            side_effect=NoNotesForTopicError("Upload notes about it first."),
        )
        self.assertEqual(response.status_code, 400)
        self.assertEqual(response.data["detail"], "Upload notes about it first.")

    def test_unusable_or_unavailable_ai_gives_503(self):
        for error in (QuestionReplyError("Bad reply."), AIUnavailableError("The AI is busy.")):
            with self.subTest(error=error):
                response, _ = self.post({"topic": self.topic.id}, side_effect=error)
                self.assertEqual(response.status_code, 503)
                self.assertEqual(response.data["detail"], str(error))

    def test_blocked_request_gives_422_not_503(self):
        response, _ = self.post(
            {"topic": self.topic.id},
            side_effect=AIBlockedError("The AI can't answer this question."),
        )
        self.assertEqual(response.status_code, 422)
        self.assertEqual(response.data["detail"], "The AI can't answer this question.")

    def test_other_users_course_gives_404_and_never_calls_the_generator(self):
        bobs_course = Course.objects.create(owner=self.bob, name="Bob's course")
        bobs_topic = Topic.objects.create(course=bobs_course, title="Bob", order=1)
        response, fake_generate = self.post(
            {"topic": bobs_topic.id},
            url=reverse("practice-generate", args=[bobs_course.id]),
            return_value=[],
        )
        self.assertEqual(response.status_code, 404)
        fake_generate.assert_not_called()

    def test_requires_login(self):
        self.client.force_authenticate(user=None)
        response, fake_generate = self.post({"topic": self.topic.id}, return_value=[])
        self.assertEqual(response.status_code, 401)
        fake_generate.assert_not_called()

    def test_get_is_not_allowed(self):
        response = self.client.get(self.url)
        self.assertEqual(response.status_code, 405)

    def test_too_many_requests_in_a_minute_gives_429(self):
        for _ in range(self.burst_limit()):
            response, _ = self.post({"topic": self.topic.id}, return_value=[])
            self.assertEqual(response.status_code, 201)
        response, fake_generate = self.post({"topic": self.topic.id}, return_value=[])
        self.assertEqual(response.status_code, 429)
        fake_generate.assert_not_called()

    def test_one_students_limit_does_not_affect_another_student(self):
        for _ in range(self.burst_limit() + 1):
            self.post({"topic": self.topic.id}, return_value=[])
        # Alice is now throttled. Bob is a different student with his own count.
        self.client.force_authenticate(user=self.bob)
        bobs_course = Course.objects.create(owner=self.bob, name="Bob's course")
        bobs_topic = Topic.objects.create(course=bobs_course, title="Bob", order=1)
        response, _ = self.post(
            {"topic": bobs_topic.id},
            url=reverse("practice-generate", args=[bobs_course.id]),
            return_value=[],
        )
        self.assertEqual(response.status_code, 201)