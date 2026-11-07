import json

from django.db import transaction

from ai.gemini_client import generate, load_prompt

from ..models import Chunk, Document, Topic

MAX_OUTLINE_CHARS = 30_000
MAX_TOPICS = 40


class TopicExtractionError(Exception):
    """The message is safe to show to the student."""


def extract_topics(course):
    """Ask Gemini for the course's topics and replace the saved ones. Returns the new topics."""
    outline_text = _outline_text(course)
    if not outline_text:
        raise TopicExtractionError(
            "Upload your course outline first, and wait until it shows as ready."
        )

    reply = generate(outline_text, system_instruction=load_prompt("topics"), json_output=True)
    topics = _parse_topics(reply)
    if not topics:
        raise TopicExtractionError(
            "We couldn't find any topics in your course outline. Check that you uploaded the right file."
        )

    with transaction.atomic():
        course.topics.all().delete()
        Topic.objects.bulk_create(
            Topic(course=course, title=item["title"], description=item["description"], order=number)
            for number, item in enumerate(topics, start=1)
        )
    return list(course.topics.all())


def _outline_text(course):
    chunks = Chunk.objects.filter(
        course=course,
        document__kind=Document.Kind.OUTLINE,
        document__status=Document.Status.READY,
    ).order_by("document__uploaded_at", "chunk_index")
    text = "\n\n".join(chunk.text for chunk in chunks)
    return text[:MAX_OUTLINE_CHARS]


def _parse_topics(reply):
    try:
        data = json.loads(reply)
    except json.JSONDecodeError as exc:
        raise TopicExtractionError("The AI gave an unexpected answer. Please try again.") from exc

    items = data.get("topics", []) if isinstance(data, dict) else []
    topics = []
    for item in items[:MAX_TOPICS]:
        if not isinstance(item, dict):
            continue
        title = str(item.get("title", "")).strip()[:255]
        if not title:
            continue
        topics.append({"title": title, "description": str(item.get("description", "")).strip()})
    return topics