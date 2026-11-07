import re
from dataclasses import dataclass

MAX_WORDS = 150
MIN_WORDS = 3
SENTENCE_END = re.compile(r"(?<=[.!?])\s+")


@dataclass
class TextChunk:
    page_number: int
    chunk_index: int
    text: str
    from_ocr: bool


def split_into_chunks(pages):
    """Split pages into chunks.

    `pages` is a list of (page_number, text, from_ocr) tuples.
    Chunks are numbered 0, 1, 2... across the whole document.
    """
    chunks = []
    for page_number, text, from_ocr in pages:
        for piece in _split_page(text):
            chunks.append(
                TextChunk(
                    page_number=page_number,
                    chunk_index=len(chunks),
                    text=piece,
                    from_ocr=from_ocr,
                )
            )
    return chunks


def _split_page(text):
    clean = " ".join(text.split())
    if not clean:
        return []

    pieces = []
    current = []
    for sentence in SENTENCE_END.split(clean):
        words = sentence.split()
        while len(words) > MAX_WORDS:
            if current:
                pieces.append(current)
                current = []
            pieces.append(words[:MAX_WORDS])
            words = words[MAX_WORDS:]
        if len(current) + len(words) > MAX_WORDS:
            pieces.append(current)
            current = []
        current.extend(words)
    if current:
        pieces.append(current)

    return [" ".join(piece) for piece in pieces if len(piece) >= MIN_WORDS]