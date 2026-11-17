from django.shortcuts import get_object_or_404
from django.utils import timezone
from rest_framework.response import Response
from rest_framework.views import APIView

from courses.models import Course
from planner.services.schedule import PlanError, build_plan


class CoursePlanView(APIView):
    """GET /api/courses/<id>/plan/ : week-by-week study plan for one course."""

    def get(self, request, pk):
        course = get_object_or_404(Course, pk=pk, owner=request.user)
        topics = [
            {"id": topic.id, "title": topic.title}
            for topic in course.topics.order_by("order")
        ]
        try:
            plan = build_plan(topics, course.exam_date, timezone.localdate())
        except PlanError as error:
            return Response({"detail": str(error)}, status=400)
        return Response(plan)