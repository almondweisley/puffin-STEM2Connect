import math
from datetime import timedelta

# The planner only plans exams up to a year ahead.
MAX_WEEKS = 52

# If any study week has more topics than this, the plan carries a warning.
MAX_TOPICS_PER_WEEK = 10


class PlanError(Exception):
    """Raised when a plan cannot be built (no topics, no date, date passed)."""


def _weak_first(topics, weak_ids):
    """Put the weak topics first, in the order given (weakest first).

    Ids that match no topic are ignored, and repeated ids count once.
    """
    by_id = {topic["id"]: topic for topic in topics}
    weak = [by_id[topic_id] for topic_id in dict.fromkeys(weak_ids) if topic_id in by_id]
    weak_set = {topic["id"] for topic in weak}
    return weak + [topic for topic in topics if topic["id"] not in weak_set]


def build_plan(topics, exam_date, today, weak_ids=()):
    """Build the week-by-week plan.

    `topics` is a list of dicts with an "id", in syllabus order. Topics whose ids
    are in `weak_ids` are moved to the front, so they land in the earliest weeks.
    """
    if not topics:
        raise PlanError("This course has no topics yet. Extract topics from your outline first.")
    if exam_date is None:
        raise PlanError("Set an exam date for this course to get a study plan.")

    days_left = (exam_date - today).days
    if days_left < 1:
        raise PlanError("The exam date is today or has passed. Update the exam date.")

    weeks_left = math.ceil(days_left / 7)
    if weeks_left > MAX_WEEKS:
        raise PlanError(
            "Your exam is more than a year away, so UnitPrep can't plan it yet. "
            "Check the exam date, or come back when it is closer."
        )

    if weak_ids:
        topics = _weak_first(topics, weak_ids)

    # Keep the last week for revision, unless there is only one week left.
    if weeks_left >= 2:
        study_weeks = weeks_left - 1
        has_revision = True
    else:
        study_weeks = 1
        has_revision = False

    # How many topics go in each study week.
    n = len(topics)
    if n <= study_weeks:
        sizes = [1] * n + [0] * (study_weeks - n)
    else:
        base, extra = divmod(n, study_weeks)
        sizes = [base + 1] * extra + [base] * (study_weeks - extra)

    # Advice, not an error: the plan is still built.
    busiest_week = max(sizes)
    warning = None
    if busiest_week > MAX_TOPICS_PER_WEEK:
        warning = (
            f"This plan has up to {busiest_week} topics a week, which is a lot. "
            "Focus on the most important topics first, or start earlier if you can."
        )

    def week_dates(index):
        start = today + timedelta(days=7 * index)
        end = min(start + timedelta(days=6), exam_date)
        return start.isoformat(), end.isoformat()

    weeks = []
    position = 0
    for index, size in enumerate(sizes):
        chunk = topics[position:position + size]
        position += size
        start, end = week_dates(index)
        weeks.append({
            "week": index + 1,
            "start_date": start,
            "end_date": end,
            "kind": "study" if chunk else "review",
            "topics": chunk,
        })

    if has_revision:
        start, end = week_dates(study_weeks)
        weeks.append({
            "week": study_weeks + 1,
            "start_date": start,
            "end_date": end,
            "kind": "revision",
            "topics": [],
        })

    return {
        "exam_date": exam_date.isoformat(),
        "days_left": days_left,
        "weeks_left": weeks_left,
        "warning": warning,
        "weeks": weeks,
    }