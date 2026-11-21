PDF_MARKER = b"%PDF-"
JPEG_SIGNATURE = b"\xff\xd8\xff"
PNG_SIGNATURE = b"\x89PNG\r\n\x1a\n"


def detect_file_type(data):
    """Return (file_type, mime_type) from the file's first bytes, or (None, None).

    Strict checks (the file must START with the signature) come first.
    The loose PDF check comes last, so a JPEG or PNG that merely contains
    the text "%PDF-" near its start is not mistaken for a PDF.
    """
    if data.startswith(JPEG_SIGNATURE):
        return "image", "image/jpeg"
    if data.startswith(PNG_SIGNATURE):
        return "image", "image/png"
    if PDF_MARKER in data[:1024]:
        return "pdf", "application/pdf"
    return None, None