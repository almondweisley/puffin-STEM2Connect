PDF_MARKER = b"%PDF-"
JPEG_SIGNATURE = b"\xff\xd8\xff"
PNG_SIGNATURE = b"\x89PNG\r\n\x1a\n"


def detect_file_type(data):
    """Return (file_type, mime_type) from the file's first bytes, or (None, None)."""
    if PDF_MARKER in data[:1024]:
        return "pdf", "application/pdf"
    if data.startswith(JPEG_SIGNATURE):
        return "image", "image/jpeg"
    if data.startswith(PNG_SIGNATURE):
        return "image", "image/png"
    return None, None