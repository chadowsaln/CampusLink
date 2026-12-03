"""PDF validation and bilingual (Arabic/English) page-aware text extraction via PyMuPDF."""

from __future__ import annotations

import io
import re
import unicodedata
from dataclasses import dataclass

try:
    import fitz  # PyMuPDF (primary high-accuracy engine)
except ImportError:  # pragma: no cover - optional fallback in minimal environments
    fitz = None

try:
    from pypdf import PdfReader
except ImportError:  # pragma: no cover
    PdfReader = None

from app.core.errors import InvalidFileTypeError

PDF_MAGIC_BYTES = b"%PDF-"

# Control chars excluding tab (\x09), newline (\x0a), carriage return (\x0d)
_CONTROL_CHAR_RE = re.compile(r"[\x00-\x08\x0b\x0c\x0e-\x1f\x7f]")
_MULTI_SPACE_RE = re.compile(r"[ \t\u00a0]+")
_MULTI_NEWLINE_RE = re.compile(r"\n{3,}")
# Strip Unicode bidi control marks that confuse chunkers/LLMs while keeping Arabic script intact
_BIDI_CONTROL_RE = re.compile(r"[\u200e\u200f\u202a-\u202e\u2066-\u2069\ufeff]")


@dataclass(frozen=True, slots=True)
class ExtractedPage:
    page_number: int
    text: str


def is_valid_pdf_bytes(data: bytes) -> bool:
    """Inspect real file magic bytes (never trust Content-Type or filename alone)."""
    if not data or len(data) < len(PDF_MAGIC_BYTES):
        return False
    # Some PDFs have leading whitespace/BOM before %PDF- within first 1024 bytes per PDF spec
    head = data[:1024]
    return PDF_MAGIC_BYTES in head


def normalize_extracted_text(raw: str) -> str:
    """Clean extracted PDF text while preserving Arabic/English script and paragraph breaks."""
    if not raw:
        return ""
    # NFC keeps Arabic characters and diacritics intact without splitting ligatures aggressively
    text = unicodedata.normalize("NFC", raw)
    text = text.replace("\r\n", "\n").replace("\r", "\n")
    text = _CONTROL_CHAR_RE.sub("", text)
    text = _BIDI_CONTROL_RE.sub("", text)
    # Normalize spaces line-by-line to keep paragraph structure
    lines = [_MULTI_SPACE_RE.sub(" ", line).strip() for line in text.split("\n")]
    joined = "\n".join(lines)
    joined = _MULTI_NEWLINE_RE.sub("\n\n", joined)
    return joined.strip()


def extract_pdf_pages(pdf_bytes: bytes) -> tuple[list[ExtractedPage], int]:
    """Extract normalized text per page from PDF bytes; returns (pages_with_text, total_pages)."""
    if not is_valid_pdf_bytes(pdf_bytes):
        raise InvalidFileTypeError("File header does not match valid PDF magic bytes (%PDF-).")

    if fitz is not None:
        try:
            doc = fitz.open(stream=pdf_bytes, filetype="pdf")
        except Exception as exc:  # noqa: BLE001
            raise InvalidFileTypeError(f"Failed to parse PDF document: {exc}") from exc

        try:
            total_pages = doc.page_count
            pages: list[ExtractedPage] = []
            for idx in range(total_pages):
                page = doc.load_page(idx)
                raw_text = page.get_text("text", sort=True)
                cleaned = normalize_extracted_text(raw_text)
                if cleaned:
                    pages.append(ExtractedPage(page_number=idx + 1, text=cleaned))
            return pages, total_pages
        finally:
            doc.close()

    if PdfReader is not None:
        try:
            reader = PdfReader(io.BytesIO(pdf_bytes))
            total_pages = len(reader.pages)
            pages = []
            for idx, page in enumerate(reader.pages):
                raw_text = page.extract_text() or ""
                cleaned = normalize_extracted_text(raw_text)
                if cleaned:
                    pages.append(ExtractedPage(page_number=idx + 1, text=cleaned))
            return pages, total_pages
        except Exception as exc:  # noqa: BLE001
            raise InvalidFileTypeError(f"Failed to parse PDF document: {exc}") from exc

    raise RuntimeError("No PDF extraction engine installed (install pymupdf or pypdf).")
