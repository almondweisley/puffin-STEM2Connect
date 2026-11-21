from datetime import date, timedelta

from django.contrib.auth import get_user_model
from django.test import SimpleTestCase
from django.urls import reverse
from django.utils import timezone
from rest_framework.test import APITestCase

from courses.models import Course, Topic
from planner.services.schedule import build_plan
from practice.models import Attempt, Question

User = get_user_model()

TODAY = date(2026, 1, 5)
EXAM = TODAY + timedelta(days=28)  # 4 weeks: 3 study weeks + 1 revision week


def make_topics(count):
    return [{"id": n, "title": f"T{n}"} for n in range(1, count + 1)]


def week_ids(plan):
    return [[topic["id"] for topic in week["topics"]] for week in plan["weeks"]]


class WeakTopicsInThePlanTests(SimpleTestCase):
    def test_a_weak_topic_moves_to_the_first_week(self):
        # Six topics over three study weeks: two per week.
        plan = build_plan(make_topics(6), EXAM, TODAY, [5])
        self.assertEqual(week_ids(plan), [[5, 1], [2, 3], [4, 6], []])

    def test_several_weak_topics_keep_the_order_given_weakest_first(self):
        plan = build_plan(make_topics(6), EXAM, TODAY, [6, 3])
        self.assertEqual(week_ids(plan), [[6, 3], [1, 2], [4, 5], []])

    def test_weak_topics_fill_the_earliest_weeks(self):
        plan = build_plan(make_topics(6), EXAM, TODAY, [4, 5, 6])
        self.assertEqual(week_ids(plan), [[4, 5], [6, 1], [2, 3], []])

    def test_unknown_and_repeated_ids_are_ignored(self):
        plan = build_plan(make_topics(6), EXAM, TODAY, [99, 5, 5, 0])
        self.assertEqual(week_ids(plan), [[5, 1], [2, 3], [4, 6], []])

    def test_without_weak_topics_the_syllabus_order_is_kept(self):
        plain = build_plan(make_topics(6), EXAM, TODAY)
        self.assertEqual(week_ids(plain), [[1, 2], [3, 4], [5, 6], []])
        self.assertEqual(plain, build_plan(make_topics(6), EXAM, TODAY, []))

    def test_the_shape_of_the_plan_does_not_change(self):
        def shape(plan):
            return [
                (w["week"], w["start_date"], w["end_date"], w["kind"], len(w["topics"]))
                for w in plan["weeks"]
            ]

        plain = build_plan(make_topics(6), EXAM, TODAY)
        moved = build_plan(make_topics(6), EXAM, TODAY, [5, 6])
        self.assertEqual(shape(plain), shape(moved))
        self.assertEqual(plain["warning"], moved["warning"])

    def test_the_topics_list_given_is_not_modified(self):
        topics = make_topics(6)
        copy = list(topics)
        build_plan(topics, EXAM, TODAY, [5])
        self.assertEqual(topics, copy)


def make_user(email):
    return User.objects.create_user(
        email=email,
        password="Kenya-Study-2026!",
        university="UoN",
        accepted_ai_notice=True,
    )


def answered(topic, awarded, available):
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


class PlanApiWeakTopicsTests(APITestCase):
    @classmethod
    def setUpTestData(cls):
        cls.alice = make_user("alice@example.com")
        cls.course = Course.objects.create(
            owner=cls.alice,
            name="C++",
            exam_date=timezone.localdate() + timedelta(days=28),
        )
        cls.topics = [
            Topic.objects.create(course=cls.course, title=f"Topic {n}", order=n)
            for n in range(1, 7)
        ]

    def setUp(self):
        self.client.force_authenticate(user=self.alice)
        self.url = reverse("course-plan", args=[self.course.id])

    def first_week_topics(self):
        response = self.client.get(self.url)
        self.assertEqual(response.status_code, 200)
        return response.data["weeks"][0]["topics"]

    def test_a_weak_topic_is_flagged_and_planned_first(self):
        topic_5 = self.topics[4]
        for _ in range(3):
            answered(topic_5, 0, 2)
        first_week = self.first_week_topics()
        self.assertEqual(
            [(t["id"], t["weak"]) for t in first_week],
            [(topic_5.id, True), (self.topics[0].id, False)],
        )

    def test_without_practice_results_nothing_is_weak_and_the_order_is_unchanged(self):
        first_week = self.first_week_topics()
        self.assertEqual(
            [(t["id"], t["weak"]) for t in first_week],
            [(self.topics[0].id, False), (self.topics[1].id, False)],
        )