from django.shortcuts import get_object_or_404
from django.utils import timezone
from rest_framework.response import Response
from rest_framework.views import APIView

from courses.models import Course
from planner.services.schedule import PlanError, build_plan
from practice.services.weak_topics import weak_topic_ids


class CoursePlanView(APIView):
    """GET /api/courses/<id>/plan/ : week-by-week study plan for one course.

    Topics the student is weak at (from the practice quizzes) are moved to the
    earliest weeks and flagged with "weak": true.
    """

    def get(self, request, pk):
        course = get_object_or_404(Course, pk=pk, owner=request.user)
        weak_ids = weak_topic_ids(course)  # weakest first
        weak_set = set(weak_ids)
        topics = [
            {"id": topic.id, "title": topic.title, "weak": topic.id in weak_set}
            for topic in course.topics.order_by("order")
        ]
        try:
            plan = build_plan(topics, course.exam_date, timezone.localdate(), weak_ids)
        except PlanError as error:
            return Response({"detail": str(error)}, status=400)
        return Response(plan)