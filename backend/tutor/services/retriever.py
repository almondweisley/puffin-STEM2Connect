from pgvector.django import CosineDistance

from ai.embeddings import embed_text
from courses.models import Chunk

# How many note chunks the tutor reads for each question.
TOP_K = 5

# Below this similarity (0 to 1) the best chunk is treated as "not about this
# question". It's a starting guess: in our first test, related text scored 0.48
# and unrelated text scored 0.22. We tune it later with real notes.
MIN_SIMILARITY = 0.30


def find_relevant_chunks(course, question, k=TOP_K):
    """Return the `k` chunks of this course's notes closest in meaning to the question.

    Best match first. Each chunk gets a `similarity` between 0 and 1.
    """
    question_vector = embed_text(question)
    chunks = list(
        Chunk.objects.filter(course=course)
        .select_related("document")
        .annotate(distance=CosineDistance("embedding", question_vector))
        .order_by("distance")[:k]
    )
    for chunk in chunks:
        chunk.similarity = 1 - chunk.distance
    return chunks


def notes_are_relevant(chunks):
    """True if the best chunk is close enough to the question to count as a match."""
    return bool(chunks) and chunks[0].similarity >= MIN_SIMILARITY