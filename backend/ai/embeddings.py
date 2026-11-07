from functools import lru_cache

from django.conf import settings


@lru_cache(maxsize=1)
def _get_model():
    from sentence_transformers import SentenceTransformer

    return SentenceTransformer(settings.EMBEDDING_MODEL)


def embed_texts(texts):
    """Turn a list of texts into a list of 384-number vectors."""
    if not texts:
        return []
    vectors = _get_model().encode(
        texts,
        batch_size=32,
        normalize_embeddings=True,
        show_progress_bar=False,
    )
    result = [vector.tolist() for vector in vectors]
    if len(result[0]) != settings.EMBEDDING_DIMENSIONS:
        raise ValueError(
            f"Embedding model returned {len(result[0])} numbers, "
            f"but the database expects {settings.EMBEDDING_DIMENSIONS}."
        )
    return result


def embed_text(text):
    """Turn one text into one 384-number vector."""
    return embed_texts([text])[0]