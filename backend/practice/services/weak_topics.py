from django.db.models import Count, Sum

from courses.models import Topic
from practice.models import Attempt

MIN_ANSWERS = 3  # fewer marked answers than this is too little to judge a topic
WEAK_BELOW_PERCENT = 60  # a topic is weak when the student earns less than this


def topic_progress(course):
    """The student's results for every topic of the course, in syllabus order.

    Each item has a status: "weak", "ok", or "not_enough_data".
    """
    rows = (
        Attempt.objects.filter(question__topic__course=course)
        .values("question__topic")
        .annotate(
            answered=Count("id"),
            awarded=Sum("marks_awarded"),
            available=Sum("question__max_marks"),
        )
    )
    totals = {row["question__topic"]: row for row in rows}

    progress = []
    for topic in Topic.objects.filter(course=course).order_by("order"):
        row = totals.get(topic.id)
        answered = row["answered"] if row else 0
        awarded = row["awarded"] if row else 0
        available = row["available"] if row else 0

        if answered < MIN_ANSWERS:
            status = "not_enough_data"
        # Whole numbers, so exactly 60% is never pushed under by rounding.
        elif awarded * 100 < available * WEAK_BELOW_PERCENT:
            status = "weak"
        else:
            status = "ok"

        progress.append(
            {
                "topic": topic.id,
                "title": topic.title,
                "answered": answered,
                "marks_awarded": awarded,
                "marks_available": available,
                "percent": round(100 * awarded / available) if available else None,
                "status": status,
            }
        )
    return progress


def weak_topic_ids(course):
    """Ids of the weak topics, weakest first. Ties keep the syllabus order."""
    weak = [item for item in topic_progress(course) if item["status"] == "weak"]
    weak.sort(key=lambda item: item["percent"])
    return [item["topic"] for item in weak]