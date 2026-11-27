"""Turns text into vectors with Gemini's embedding model, so the tutor can find the notes
closest in meaning to a question.

This runs on Google's servers. A local model (sentence-transformers with PyTorch) needed
more memory than a small server has, and crashed it during uploads and questions.
"""
import math

from django.conf import settings
from google.genai import types

from .gemini_client import BUSY_MESSAGE, AIUnavailableError, _get_client, _log_failure

# Gemini embeds at most 100 texts per request.
BATCH_SIZE = 100


def embed_texts(texts, task_type="RETRIEVAL_DOCUMENT"):
    """Turn a list of texts (note chunks, by default) into a list of 384-number vectors."""
    if not texts:
        return []
    config = types.EmbedContentConfig(
        task_type=task_type,
        output_dimensionality=settings.EMBEDDING_DIMENSIONS,
    )
    vectors = []
    for start in range(0, len(texts), BATCH_SIZE):
        try:
            response = _get_client().models.embed_content(
                model=settings.GEMINI_EMBEDDING_MODEL,
                contents=texts[start:start + BATCH_SIZE],
                config=config,
            )
        except Exception as exc:  # API errors and timeouts alike: the student can try again
            _log_failure(settings.GEMINI_EMBEDDING_MODEL, exc)
            raise AIUnavailableError(BUSY_MESSAGE) from exc
        vectors.extend(_unit_length(embedding.values) for embedding in response.embeddings)

    if len(vectors) != len(texts) or len(vectors[0]) != settings.EMBEDDING_DIMENSIONS:
        raise ValueError(
            f"Gemini returned {len(vectors)} vectors of {len(vectors[0]) if vectors else 0} "
            f"numbers, but the database expects {len(texts)} of {settings.EMBEDDING_DIMENSIONS}."
        )
    return vectors


def embed_text(text):
    """Turn one question into one 384-number vector, to compare with the note chunks."""
    return embed_texts([text], task_type="RETRIEVAL_QUERY")[0]


def _unit_length(values):
    """Scale a vector to length 1. Gemini only does this itself at full size (3072 numbers)."""
    length = math.sqrt(sum(x * x for x in values))
    return [x / length for x in values] if length else list(values)
