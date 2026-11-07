import logging

from django.db import transaction

from ai.embeddings import embed_texts
from ai.gemini_client import AIUnavailableError, ocr_image

from ..models import Chunk, Document
from .chunker import split_into_chunks
from .file_types import detect_file_type
from .pdf_reader import PdfReadError, read_pdf, render_page_as_png

logger = logging.getLogger(__name__)

MAX_PDF_PAGES = 300
MAX_OCR_PAGES = 15


class ProcessingError(Exception):
    """A problem with the file itself. The message is safe to show to the student."""


def process_document(document, data):
    """Read, chunk and embed a document's bytes. Always ends as ready or failed."""
    try:
        pages = _extract_pages(document, data)
        chunks = split_into_chunks(pages)
        if not chunks:
            raise ProcessingError("We couldn't find any readable text in this file.")
        vectors = embed_texts([chunk.text for chunk in chunks])

        with transaction.atomic():
            document.chunks.all().delete()
            Chunk.objects.bulk_create(
                Chunk(
                    document=document,
                    course=document.course,
                    page_number=chunk.page_number,
                    chunk_index=chunk.chunk_index,
                    text=chunk.text,
                    embedding=vector,
                    from_ocr=chunk.from_ocr,
                )
                for chunk, vector in zip(chunks, vectors)
            )
            document.status = Document.Status.READY
            document.error_message = ""
            document.save(update_fields=["status", "error_message", "page_count", "ocr_used"])

    except (ProcessingError, PdfReadError, AIUnavailableError) as exc:
        _mark_failed(document, str(exc))
    except Exception:
        logger.exception("Unexpected error while processing document %s", document.pk)
        _mark_failed(document, "Something went wrong while reading this file. Please try again.")

    return document


def _extract_pages(document, data):
    """Return a list of (page_number, text, from_ocr) and set page_count / ocr_used."""
    if document.file_type == Document.FileType.IMAGE:
        _, mime_type = detect_file_type(data)
        document.page_count = 1
        document.ocr_used = True
        return [(1, ocr_image(data, mime_type), True)]

    pdf_pages = read_pdf(data)
    document.page_count = len(pdf_pages)
    if len(pdf_pages) > MAX_PDF_PAGES:
        raise ProcessingError(
            f"This PDF has {len(pdf_pages)} pages. The limit is {MAX_PDF_PAGES}; "
            "try splitting it into smaller files."
        )

    scanned = [page for page in pdf_pages if page.needs_ocr]
    if len(scanned) > MAX_OCR_PAGES:
        raise ProcessingError(
            f"This PDF has {len(scanned)} scanned pages. UnitPrep can read up to "
            f"{MAX_OCR_PAGES} scanned pages per file; try splitting it into smaller files."
        )
    document.ocr_used = bool(scanned)

    pages = []
    for page in pdf_pages:
        if page.needs_ocr:
            image = render_page_as_png(data, page.number)
            pages.append((page.number, ocr_image(image, "image/png"), True))
        else:
            pages.append((page.number, page.text, False))
    return pages


def _mark_failed(document, message):
    document.status = Document.Status.FAILED
    document.error_message = message
    document.save(update_fields=["status", "error_message", "page_count", "ocr_used"])