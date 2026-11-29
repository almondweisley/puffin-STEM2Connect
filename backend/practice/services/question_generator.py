import json
import logging
import re

from ai.gemini_client import generate, load_prompt
from practice.models import Question
from tutor.services.retriever import find_relevant_chunks

logger = logging.getLogger(__name__)

# Notes scoring below this against the topic don't count as covering it. It is lower than
# the tutor's cutoff (0.70) because the search text here is only a topic's title and
# description, which scores lower than a full question: every topic of a Calculus II
# outline scored 0.60-0.67 against its notes, so 0.70 turned all of them away, even the
# topic the notes were about. The prompt still forbids questions the notes don't support.
MIN_NOTES_SIMILARITY = 0.55

DEFAULT_COUNT = 5
MAX_COUNT = 10
NOTES_K = 6  # note excerpts shown to the model as the only source of facts
STYLE_K = 3  # past-paper excerpts shown only so the model can copy the exam style
TEMPERATURE = 0.6  # a little variety, so asking again does not give the same questions
MIN_MARKS, MAX_MARKS = 1, 3
MIN_QUESTION_CHARS = 10
MAX_QUESTION_CHARS = 600
MAX_GUIDE_CHARS = 1500
NO_NOTES_MESSAGE = "Your notes don't cover this topic yet. Upload notes about it first."
BAD_REPLY_MESSAGE = "The AI couldn't write reliable questions. Please try again."

# Matches our own prompt tags in any capitalisation, so student text can't fake them.
_TAGS = re.compile(r"</?\s*(notes|past_papers|topic)\s*>", re.IGNORECASE)

# A question must stand alone, so it must not point at "the notes" or an excerpt
# number. The pattern is narrow on purpose: a plain "the notes" would wrongly drop
# a music question such as "Name the notes in a C major chord".
_SOURCE_REFERENCE = re.compile(
    r"according to (the|these|your|my) (notes|excerpts?|text|passage|material|lecture)\b"
    r"|\b(the|these) excerpts?\b"
    r"|\bexcerpt\s*\[?\d",
    re.IGNORECASE,
)


class PracticeError(Exception):
    """A problem the student should hear about. The message is safe to show."""


class NoNotesForTopicError(PracticeError):
    """The student's notes don't cover this topic."""


class QuestionReplyError(PracticeError):
    """Gemini's reply had no usable questions."""


def generate_questions(topic, count=DEFAULT_COUNT):
    """Write practice questions for a topic from the student's notes and save them.

    Returns the saved Question objects (possibly fewer than `count`).
    """
    if not 1 <= count <= MAX_COUNT:
        raise ValueError(f"count must be between 1 and {MAX_COUNT}")

    course = topic.course
    query = f"{topic.title}. {topic.description or ''}".strip()
    notes = [
        chunk
        for chunk in find_relevant_chunks(course, query, k=NOTES_K, kinds=("notes",))
        if chunk.similarity >= MIN_NOTES_SIMILARITY
    ]
    if not notes:
        raise NoNotesForTopicError(NO_NOTES_MESSAGE)
    papers = find_relevant_chunks(course, query, k=STYLE_K, kinds=("past_paper",))

    reply = generate(
        _build_contents(topic, notes, papers, count),
        system_instruction=load_prompt("practice_generate"),
        json_output=True,
        temperature=TEMPERATURE,
    )
    items = _parse_questions(reply)[:count]
    # One INSERT statement, so either every question is saved or none is.
    return Question.objects.bulk_create(
        [Question(topic=topic, **item) for item in items]
    )


def _build_contents(topic, notes, papers, count):
    heading = _clean(f"{topic.title}\n{topic.description or ''}".strip())
    if papers:
        papers_text = _numbered(papers)
    else:
        papers_text = "None provided. Use a general university exam style."
    return (
        f"<topic>\n{heading}\n</topic>\n\n"
        f"<notes>\n{_numbered(notes)}\n</notes>\n\n"
        f"<past_papers>\n{papers_text}\n</past_papers>\n\n"
        f"Write {count} questions."
    )


def _numbered(chunks):
    return "\n\n".join(
        f"[{number}] {_clean(chunk.text)}"
        for number, chunk in enumerate(chunks, start=1)
    )


def _clean(text):
    return _TAGS.sub("", text)


def _parse_questions(reply):
    try:
        data = json.loads(reply)
    except ValueError as exc:
        logger.warning("Question reply was not valid JSON")
        raise QuestionReplyError(BAD_REPLY_MESSAGE) from exc

    # The prompt asks for "covered": false and no questions when no excerpt explains the topic.
    if isinstance(data, dict) and data.get("covered") is False:
        raise NoNotesForTopicError(NO_NOTES_MESSAGE)
    raw_items = data.get("questions") if isinstance(data, dict) else data
    if not isinstance(raw_items, list):
        raise QuestionReplyError(BAD_REPLY_MESSAGE)
    if not raw_items:
        raise NoNotesForTopicError(NO_NOTES_MESSAGE)

    items = []
    seen = set()
    for raw in raw_items:
        item = _valid_item(raw)
        if item is None or item["text"].lower() in seen:
            continue
        seen.add(item["text"].lower())
        items.append(item)

    if not items:
        logger.warning("Question reply had no usable questions")
        raise QuestionReplyError(BAD_REPLY_MESSAGE)
    return items


def _valid_item(raw):
    """Return {text, marking_guide, max_marks} if the item is usable, else None."""
    if not isinstance(raw, dict):
        return None
    text = raw.get("question")
    guide = raw.get("marking_guide")
    marks = raw.get("max_marks")
    if not isinstance(text, str) or not isinstance(guide, str):
        return None
    text, guide = text.strip(), guide.strip()
    if not MIN_QUESTION_CHARS <= len(text) <= MAX_QUESTION_CHARS:
        return None
    if _SOURCE_REFERENCE.search(text):
        return None
    if not 1 <= len(guide) <= MAX_GUIDE_CHARS:
        return None
    if not isinstance(marks, int) or isinstance(marks, bool):
        return None
    if not MIN_MARKS <= marks <= MAX_MARKS:
        return None
    return {"text": text, "marking_guide": guide, "max_marks": marks}