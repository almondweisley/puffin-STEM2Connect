from django.contrib.auth import get_user_model
from django.test import TestCase
from django.urls import reverse
from rest_framework.test import APITestCase

from courses.models import Course, Topic
from practice.models import Attempt, Question
from practice.services.weak_topics import (
    MIN_ANSWERS,
    WEAK_BELOW_PERCENT,
    topic_progress,
    weak_topic_ids,
)

User = get_user_model()


def make_user(email):
    return User.objects.create_user(
        email=email,
        password="Kenya-Study-2026!",
        university="UoN",
        accepted_ai_notice=True,
    )


def answered(topic, awarded, available):
    """A question worth `available` marks, answered with `awarded` marks."""
    question = Question.objects.create(
        topic=topic,
        text="A question about the topic.",
        marking_guide="1 mark for the right idea.",
        max_marks=available,
    )
    Attempt.objects.create(
        question=question,
        answer_text="An answer.",
        marks_awarded=awarded,
        feedback="Some feedback.",
    )


class TopicProgressTests(TestCase):
    @classmethod
    def setUpTestData(cls):
        cls.alice = make_user("alice@example.com")
        cls.course = Course.objects.create(owner=cls.alice, name="C++")
        cls.functions = Topic.objects.create(course=cls.course, title="Functions", order=1)
        cls.pointers = Topic.objects.create(course=cls.course, title="Pointers", order=2)

    def status_of(self, topic):
        by_id = {item["topic"]: item for item in topic_progress(self.course)}
        return by_id[topic.id]

    def test_topics_without_answers_have_no_data_and_keep_syllabus_order(self):
        progress = topic_progress(self.course)
        self.assertEqual([item["title"] for item in progress], ["Functions", "Pointers"])
        for item in progress:
            self.assertEqual(item["status"], "not_enough_data")
            self.assertEqual(item["answered"], 0)
            self.assertIsNone(item["percent"])

    def test_too_few_answers_is_not_enough_data_even_if_all_wrong(self):
        for _ in range(MIN_ANSWERS - 1):
            answered(self.functions, 0, 2)
        item = self.status_of(self.functions)
        self.assertEqual(item["status"], "not_enough_data")
        self.assertEqual(item["answered"], MIN_ANSWERS - 1)
        self.assertEqual(item["percent"], 0)

    def test_enough_answers_below_the_threshold_is_weak(self):
        answered(self.functions, 1, 2)
        answered(self.functions, 0, 2)
        answered(self.functions, 1, 2)
        item = self.status_of(self.functions)
        self.assertEqual(item["status"], "weak")
        self.assertEqual(
            (item["marks_awarded"], item["marks_available"], item["percent"]), (2, 6, 33)
        )

    def test_exactly_at_the_threshold_is_ok(self):
        self.assertEqual(WEAK_BELOW_PERCENT, 60)  # this test assumes 3 of 5 marks = 60%
        answered(self.functions, 1, 1)
        answered(self.functions, 1, 2)
        answered(self.functions, 1, 2)
        item = self.status_of(self.functions)
        self.assertEqual(item["percent"], 60)
        self.assertEqual(item["status"], "ok")

    def test_marks_count_more_than_the_number_of_questions(self):
        # Per question the student gets 100%, 100% and 0% (an average of 67%, "ok").
        # But in marks it is 2 of 5 (40%), because the question missed was worth most.
        answered(self.functions, 1, 1)
        answered(self.functions, 1, 1)
        answered(self.functions, 0, 3)
        self.assertEqual(self.status_of(self.functions)["status"], "weak")

    def test_each_topic_counts_only_its_own_answers(self):
        for _ in range(MIN_ANSWERS):
            answered(self.functions, 0, 2)
            answered(self.pointers, 2, 2)
        self.assertEqual(self.status_of(self.functions)["status"], "weak")
        self.assertEqual(self.status_of(self.pointers)["status"], "ok")

    def test_weak_topic_ids_lists_only_weak_topics_weakest_first(self):
        loops = Topic.objects.create(course=self.course, title="Loops", order=3)
        for _ in range(MIN_ANSWERS):
            answered(self.functions, 1, 2)  # 50%: weak
            answered(self.pointers, 2, 2)  # 100%: ok
            answered(loops, 0, 2)  # 0%: weak, and weaker
        self.assertEqual(weak_topic_ids(self.course), [loops.id, self.functions.id])


class WeakTopicsApiTests(APITestCase):
    @classmethod
    def setUpTestData(cls):
        cls.alice = make_user("alice@example.com")
        cls.bob = make_user("bob@example.com")
        cls.course = Course.objects.create(owner=cls.alice, name="C++")
        cls.functions = Topic.objects.create(course=cls.course, title="Functions", order=1)
        cls.pointers = Topic.objects.create(course=cls.course, title="Pointers", order=2)

    def setUp(self):
        self.client.force_authenticate(user=self.alice)
        self.url = reverse("practice-weak-topics", args=[self.course.id])

    def test_returns_the_thresholds_and_every_topic_in_syllabus_order(self):
        for _ in range(MIN_ANSWERS):
            answered(self.functions, 0, 2)
        response = self.client.get(self.url)
        self.assertEqual(response.status_code, 200)
        self.assertEqual(response.data["min_answers"], MIN_ANSWERS)
        self.assertEqual(response.data["weak_below_percent"], WEAK_BELOW_PERCENT)
        topics = response.data["topics"]
        self.assertEqual([t["title"] for t in topics], ["Functions", "Pointers"])
        self.assertEqual(topics[0]["status"], "weak")
        self.assertEqual(topics[0]["percent"], 0)
        self.assertEqual(topics[1]["status"], "not_enough_data")
        self.assertEqual(
            set(topics[0]),
            {"topic", "title", "answered", "marks_awarded", "marks_available",
             "percent", "status"},
        )

    def test_course_without_topics_gives_an_empty_list(self):
        empty = Course.objects.create(owner=self.alice, name="Empty")
        response = self.client.get(reverse("practice-weak-topics", args=[empty.id]))
        self.assertEqual(response.status_code, 200)
        self.assertEqual(response.data["topics"], [])

    def test_other_students_course_gives_404(self):
        bobs_course = Course.objects.create(owner=self.bob, name="Bob's course")
        response = self.client.get(reverse("practice-weak-topics", args=[bobs_course.id]))
        self.assertEqual(response.status_code, 404)

    def test_requires_login(self):
        self.client.force_authenticate(user=None)
        self.assertEqual(self.client.get(self.url).status_code, 401)

    def test_post_is_not_allowed(self):
        self.assertEqual(self.client.post(self.url, {}, format="json").status_code, 405)