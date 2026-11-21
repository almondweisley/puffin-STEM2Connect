import json
import logging
import re

from django.db import IntegrityError, transaction

from ai.gemini_client import generate, load_prompt
from practice.models import Attempt
from tutor.services.retriever import MIN_SIMILARITY, find_relevant_chunks

logger = logging.getLogger(__name__)

NOTES_K = 4  # note excerpts the marker may use to check answers the guide misses
TEMPERATURE = 0.2  # marking should be consistent, not creative
MAX_ANSWER_CHARS = 2000
MAX_FEEDBACK_CHARS = 1500
BAD_REPLY_MESSAGE = "The AI couldn't mark this answer reliably. Please try again."
ALREADY_ANSWERED_MESSAGE = "You have already answered this question."

# Matches our own prompt tags in any capitalisation, so the student's answer and the
# notes can't fake the prompt structure.
_TAGS = re.compile(
    r"</?\s*(question|marking_guide|notes|student_answer)\s*>", re.IGNORECASE
)


class MarkingError(Exception):
    """A problem the student should hear about. The message is safe to show."""


class AlreadyAnsweredError(MarkingError):
    """This question already has an attempt."""


class MarkingReplyError(MarkingError):
    """Gemini's reply could not be used."""


def mark_answer(question, answer_text):
    """Mark a student's answer, save it as an Attempt and return the Attempt."""
    answer = answer_text.strip()
    if not 1 <= len(answer) <= MAX_ANSWER_CHARS:
        raise ValueError(f"answer must be 1 to {MAX_ANSWER_CHARS} characters")

    # A quick check so we don't spend a Gemini call. The database's unique rule on
    # Attempt.question is the real guard (see the IntegrityError below).
    if Attempt.objects.filter(question=question).exists():
        raise AlreadyAnsweredError(ALREADY_ANSWERED_MESSAGE)

    notes = [
        chunk
        for chunk in find_relevant_chunks(
            question.topic.course, question.text, k=NOTES_K, kinds=("notes",)
        )
        if chunk.similarity >= MIN_SIMILARITY
    ]
    reply = generate(
        _build_contents(question, notes, answer),
        system_instruction=load_prompt("practice_mark"),
        json_output=True,
        temperature=TEMPERATURE,
    )
    marks, feedback = _parse_reply(reply, question.max_marks)

    try:
        # atomic() makes a savepoint, so a failed insert doesn't break the transaction.
        with transaction.atomic():
            return Attempt.objects.create(
                question=question,
                answer_text=answer,
                marks_awarded=marks,
                feedback=feedback,
            )
    except IntegrityError as exc:  # two requests answered at the same moment
        raise AlreadyAnsweredError(ALREADY_ANSWERED_MESSAGE) from exc


def _build_contents(question, notes, answer):
    if notes:
        notes_text = "\n\n".join(
            f"[{number}] {_clean(chunk.text)}"
            for number, chunk in enumerate(notes, start=1)
        )
    else:
        notes_text = "None found."
    return (
        f"<question>\n{_clean(question.text)}\n</question>\n\n"
        f"<marking_guide>\n{_clean(question.marking_guide)}\n</marking_guide>\n\n"
        f"<notes>\n{notes_text}\n</notes>\n\n"
        f"<student_answer>\n{_clean(answer)}\n</student_answer>\n\n"
        f"Maximum marks: {question.max_marks}"
    )


def _clean(text):
    return _TAGS.sub("", text)


def _parse_reply(reply, max_marks):
    try:
        data = json.loads(reply)
    except ValueError as exc:
        logger.warning("Marking reply was not valid JSON")
        raise MarkingReplyError(BAD_REPLY_MESSAGE) from exc
    if not isinstance(data, dict):
        raise MarkingReplyError(BAD_REPLY_MESSAGE)

    marks = data.get("marks")
    feedback = data.get("feedback")
    if not isinstance(marks, int) or isinstance(marks, bool) or not 0 <= marks <= max_marks:
        logger.warning("Marking reply had invalid marks")
        raise MarkingReplyError(BAD_REPLY_MESSAGE)
    if not isinstance(feedback, str) or not feedback.strip():
        raise MarkingReplyError(BAD_REPLY_MESSAGE)
    return marks, feedback.strip()[:MAX_FEEDBACK_CHARS]