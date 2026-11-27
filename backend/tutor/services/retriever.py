from pgvector.django import CosineDistance

from ai.embeddings import embed_text
from courses.models import Chunk

# How many note chunks the tutor reads for each question.
TOP_K = 5

# Below this similarity (0 to 1) the best chunk is treated as "not about this
# question". Gemini's embeddings score everything higher than the old local model:
# with 4 note chunks, 4 related questions scored 0.75-0.79 and 5 unrelated ones
# 0.54-0.64. A starting guess between the two; tune it with real notes.
MIN_SIMILARITY = 0.70


def find_relevant_chunks(course, question, k=TOP_K, kinds=None):
    """Return the `k` chunks of this course's notes closest in meaning to the question.

    Best match first. Each chunk gets a `similarity` between 0 and 1.
    `kinds` limits the search to documents of those kinds, for example ("notes",).
    The default, None, searches every document, as the tutor does.
    """
    question_vector = embed_text(question)
    chunks = Chunk.objects.filter(course=course)
    if kinds is not None:
        chunks = chunks.filter(document__kind__in=kinds)
    chunks = list(
        chunks.select_related("document")
        .annotate(distance=CosineDistance("embedding", question_vector))
        .order_by("distance")[:k]
    )
    for chunk in chunks:
        chunk.similarity = 1 - chunk.distance
    return chunks


def notes_are_relevant(chunks):
    """True if the best chunk is close enough to the question to count as a match."""
    return bool(chunks) and chunks[0].similarity >= MIN_SIMILARITY