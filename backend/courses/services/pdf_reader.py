from dataclasses import dataclass

import pymupdf

MIN_TEXT_CHARS = 50


class PdfReadError(Exception):
    """The file can't be read as a PDF. The message is safe to show to the student."""


@dataclass
class PdfPage:
    number: int
    text: str
    needs_ocr: bool


def read_pdf(data):
    """Return one PdfPage per page of the PDF in `data` (bytes)."""
    try:
        document = pymupdf.open(stream=data, filetype="pdf")
    except Exception as exc:
        raise PdfReadError("This file isn't a readable PDF.") from exc

    with document:
        if document.needs_pass:
            raise PdfReadError("This PDF is password-protected. Remove the password and upload it again.")
        pages = []
        for index, page in enumerate(document):
            text = page.get_text().strip()
            pages.append(
                PdfPage(
                    number=index + 1,
                    text=text,
                    needs_ocr=len(text) < MIN_TEXT_CHARS,
                )
            )
    return pages


def render_page_as_png(data, page_number, dpi=150):
    """Return one PDF page as PNG image bytes, for OCR."""
    with pymupdf.open(stream=data, filetype="pdf") as document:
        page = document[page_number - 1]
        return page.get_pixmap(dpi=dpi).tobytes("png")