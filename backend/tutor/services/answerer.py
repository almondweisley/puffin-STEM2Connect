import json
import logging
import re

from ai.gemini_client import generate, load_prompt

from .retriever import find_relevant_chunks, notes_are_relevant

logger = logging.getLogger(__name__)

MODES = ("full", "hint")
TEMPERATURE = 0.2
GENERAL_NOTICE = "This answer comes from general knowledge, not from your notes."
BAD_REPLY_MESSAGE = "The tutor couldn't put together a reliable answer. Please try again."

# Matches <notes> and </notes> in any capitalisation, so note text can't fake the tag.
_NOTES_TAG = re.compile(r"</?\s*notes\s*>", re.IGNORECASE)


class TutorError(Exception):
    """A problem the student should hear about. The message is safe to show."""


class NoNotesError(TutorError):
    """The course has no readable notes to search."""


class AnswerError(TutorError):
    """Gemini's reply could not be used."""


def answer_question(course, question, mode="full"):
    """Answer a question from the course's notes. Returns a dict for the API."""
    if mode not in MODES:
        raise ValueError(f"mode must be one of {MODES}")

    chunks = find_relevant_chunks(course, question)
    if not chunks:
        raise NoNotesError("This course has no notes yet. Upload your notes first.")

    # A weak match is not shown to the model at all.
    notes_shown = chunks if notes_are_relevant(chunks) else []

    reply = generate(
        _build_contents(question, notes_shown),
        system_instruction=load_prompt(f"tutor_{mode}"),
        json_output=True,
        temperature=TEMPERATURE,
    )
    data = _parse_reply(reply)

    used = _valid_numbers(data.get("used"), len(notes_shown))
    # We only call an answer "from your notes" if we can point to a real page.
    source = "notes" if data.get("source") == "notes" and used else "general"
    sources = _build_sources(notes_shown, used) if source == "notes" else []

    return {
        "mode": mode,
        "source": source,
        "notice": None if source == "notes" else GENERAL_NOTICE,
        "answer": data["answer"].strip(),
        "sources": sources,
    }


def _build_contents(question, chunks):
    if not chunks:
        return f"No relevant notes were found for this question.\n\nQuestion: {question}"
    numbered = "\n\n".join(
        f"[{number}] {_NOTES_TAG.sub('', chunk.text)}"
        for number, chunk in enumerate(chunks, start=1)
    )
    return f"<notes>\n{numbered}\n</notes>\n\nQuestion: {question}"


def _parse_reply(reply):
    try:
        data = json.loads(reply)
    except ValueError as exc:
        logger.warning("Tutor reply was not valid JSON")
        raise AnswerError(BAD_REPLY_MESSAGE) from exc
    if not isinstance(data, dict):
        raise AnswerError(BAD_REPLY_MESSAGE)
    answer = data.get("answer")
    if not isinstance(answer, str) or not answer.strip():
        raise AnswerError(BAD_REPLY_MESSAGE)
    return data


def _valid_numbers(raw, count):
    """Keep only real excerpt numbers (1..count), once each, in order."""
    if not isinstance(raw, list):
        return []
    numbers = []
    for item in raw:
        is_number = isinstance(item, int) and not isinstance(item, bool)
        if is_number and 1 <= item <= count and item not in numbers:
            numbers.append(item)
    return numbers


def _build_sources(chunks, numbers):
    sources = []
    seen = set()
    for number in numbers:
        chunk = chunks[number - 1]
        key = (chunk.document.id, chunk.page_number)
        if key in seen:
            continue
        seen.add(key)
        sources.append({
            "document_id": chunk.document.id,
            "document": chunk.document.original_name,
            "page": chunk.page_number,
            "from_ocr": chunk.from_ocr,
        })
    return sources