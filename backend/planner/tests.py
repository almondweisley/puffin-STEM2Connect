from datetime import date, timedelta

from django.contrib.auth import get_user_model
from django.test import SimpleTestCase
from django.urls import reverse
from django.utils import timezone
from rest_framework.test import APITestCase

from courses.models import Course, Topic
from planner.services.schedule import PlanError, build_plan

User = get_user_model()

TODAY = date(2026, 11, 17)


def make_topics(n):
    return [{"id": i, "title": f"Topic {i}"} for i in range(1, n + 1)]


def make_user(email):
    return User.objects.create_user(
        email=email,
        password="Kenya-Study-2026!",
        university="UoN",
        accepted_ai_notice=True,
    )


class BuildPlanTests(SimpleTestCase):
    def test_four_weeks_left_splits_topics_and_adds_revision(self):
        plan = build_plan(make_topics(12), date(2026, 12, 15), TODAY)
        self.assertEqual(plan["weeks_left"], 4)
        self.assertEqual(
            [w["kind"] for w in plan["weeks"]],
            ["study", "study", "study", "revision"],
        )
        self.assertEqual([len(w["topics"]) for w in plan["weeks"]], [4, 4, 4, 0])
        # Syllabus order is kept.
        self.assertEqual([t["id"] for t in plan["weeks"][0]["topics"]], [1, 2, 3, 4])

    def test_uneven_split_gives_extra_topic_to_earlier_weeks(self):
        plan = build_plan(make_topics(7), date(2026, 12, 15), TODAY)
        self.assertEqual([len(w["topics"]) for w in plan["weeks"]], [3, 2, 2, 0])

    def test_more_weeks_than_topics_adds_review_weeks(self):
        plan = build_plan(make_topics(2), date(2026, 12, 15), TODAY)
        self.assertEqual(
            [w["kind"] for w in plan["weeks"]],
            ["study", "study", "review", "revision"],
        )

    def test_one_week_left_has_no_revision_week(self):
        plan = build_plan(make_topics(3), date(2026, 11, 22), TODAY)
        self.assertEqual(plan["weeks_left"], 1)
        self.assertEqual(len(plan["weeks"]), 1)
        self.assertEqual(len(plan["weeks"][0]["topics"]), 3)
        self.assertEqual(plan["weeks"][0]["end_date"], "2026-11-22")

    def test_errors(self):
        with self.assertRaises(PlanError):
            build_plan([], date(2026, 12, 15), TODAY)
        with self.assertRaises(PlanError):
            build_plan(make_topics(3), None, TODAY)
        with self.assertRaises(PlanError):
            build_plan(make_topics(3), date(2026, 11, 10), TODAY)

    def test_exam_exactly_52_weeks_away_is_allowed(self):
        # 364 days = exactly 52 weeks.
        plan = build_plan(make_topics(3), date(2027, 11, 16), TODAY)
        self.assertEqual(plan["weeks_left"], 52)
        self.assertEqual(len(plan["weeks"]), 52)

    def test_exam_more_than_52_weeks_away_raises(self):
        # 365 days rounds up to 53 weeks.
        with self.assertRaises(PlanError):
            build_plan(make_topics(3), date(2027, 11, 17), TODAY)

    def test_heavy_plan_has_a_warning_but_is_still_built(self):
        # 36 topics over 3 study weeks = 12 topics in each week (limit is 10).
        plan = build_plan(make_topics(36), date(2026, 12, 15), TODAY)
        self.assertIn("12", plan["warning"])
        self.assertEqual([len(w["topics"]) for w in plan["weeks"]], [12, 12, 12, 0])

    def test_light_plan_has_no_warning(self):
        plan = build_plan(make_topics(12), date(2026, 12, 15), TODAY)
        self.assertIsNone(plan["warning"])

    def test_warning_boundary_is_ten_topics_in_a_week(self):
        # 30 topics over 3 study weeks = 10, 10, 10: no warning.
        plan = build_plan(make_topics(30), date(2026, 12, 15), TODAY)
        self.assertIsNone(plan["warning"])
        # 31 topics = 11, 10, 10: the busiest week has 11, so it warns.
        plan = build_plan(make_topics(31), date(2026, 12, 15), TODAY)
        self.assertIn("11", plan["warning"])


class CoursePlanApiTests(APITestCase):
    def setUp(self):
        self.alice = make_user("alice@example.com")
        self.bob = make_user("bob@example.com")
        self.client.force_authenticate(user=self.alice)
        self.course = Course.objects.create(
            owner=self.alice,
            name="Organic Chemistry",
            exam_date=timezone.localdate() + timedelta(days=28),
        )
        # Created in reverse on purpose: the plan must follow `order`, not id.
        for number in (4, 3, 2, 1):
            Topic.objects.create(course=self.course, title=f"Topic {number}", order=number)
        self.url = reverse("course-plan", args=[self.course.id])

    def test_returns_week_by_week_plan_in_syllabus_order(self):
        response = self.client.get(self.url)
        self.assertEqual(response.status_code, 200)
        self.assertEqual(response.data["days_left"], 28)
        self.assertEqual(response.data["weeks_left"], 4)
        self.assertIsNone(response.data["warning"])
        weeks = response.data["weeks"]
        self.assertEqual([len(w["topics"]) for w in weeks], [2, 1, 1, 0])
        self.assertEqual(weeks[-1]["kind"], "revision")
        self.assertEqual([t["title"] for t in weeks[0]["topics"]], ["Topic 1", "Topic 2"])

    def test_no_exam_date_gives_400(self):
        self.course.exam_date = None
        self.course.save()
        response = self.client.get(self.url)
        self.assertEqual(response.status_code, 400)
        self.assertIn("exam date", response.data["detail"])

    def test_past_exam_date_gives_400(self):
        self.course.exam_date = timezone.localdate() - timedelta(days=1)
        self.course.save()
        response = self.client.get(self.url)
        self.assertEqual(response.status_code, 400)

    def test_exam_more_than_a_year_away_gives_400(self):
        self.course.exam_date = timezone.localdate() + timedelta(days=800)
        self.course.save()
        response = self.client.get(self.url)
        self.assertEqual(response.status_code, 400)
        self.assertIn("year", response.data["detail"])

    def test_no_topics_gives_400(self):
        self.course.topics.all().delete()
        response = self.client.get(self.url)
        self.assertEqual(response.status_code, 400)

    def test_other_users_course_gives_404(self):
        bobs_course = Course.objects.create(
            owner=self.bob,
            name="Bob's",
            exam_date=timezone.localdate() + timedelta(days=28),
        )
        response = self.client.get(reverse("course-plan", args=[bobs_course.id]))
        self.assertEqual(response.status_code, 404)

    def test_requires_login(self):
        self.client.force_authenticate(user=None)
        response = self.client.get(self.url)
        self.assertEqual(response.status_code, 401)