"""Token-aware overlapping text chunker preserving page numbers and Arabic/English boundaries."""

from __future__ import annotations

import math
import re
from dataclasses import dataclass, field
from typing import Any

from app.modules.rag.pdf_extractor import ExtractedPage

# Matches English and Arabic word tokens or standalone punctuation
_TOKEN_RE = re.compile(r"[\w\u0600-\u06FF]+|[^\s\w\u0600-\u06FF]", re.UNICODE)
_ARABIC_CHAR_RE = re.compile(r"[\u0600-\u06FF]")
_SENTENCE_SPLIT_RE = re.compile(r"(?<=[.!?؟؛。])\s+")


@dataclass(frozen=True, slots=True)
class DocumentChunk:
    chunk_index: int
    page_number: int
    content: str
    token_count: int
    metadata: dict[str, Any] = field(default_factory=dict)


def estimate_token_count(text: str) -> int:
    """Fast multilingual token estimator (~BPE parity for both Arabic and English)."""
    if not text or not text.strip():
        return 0
    raw_units = _TOKEN_RE.findall(text)
    # Arabic words tokenize slightly denser in OpenAI BPE (~1.5x per word vs ~1.25x English)
    arabic_chars = len(_ARABIC_CHAR_RE.findall(text))
    total_chars = max(1, len(text))
    arabic_ratio = arabic_chars / total_chars
    multiplier = 1.30 + (0.35 * arabic_ratio)
    return max(1, int(math.ceil(len(raw_units) * multiplier)))


def _split_long_paragraph(paragraph: str, max_tokens: int) -> list[str]:
    """Split an oversized paragraph on sentence boundaries, then hard word splits if needed."""
    if estimate_token_count(paragraph) <= max_tokens:
        return [paragraph]

    sentences = [s.strip() for s in _SENTENCE_SPLIT_RE.split(paragraph) if s.strip()]
    segments: list[str] = []
    current_parts: list[str] = []
    current_tokens = 0

    for sentence in sentences:
        sent_tokens = estimate_token_count(sentence)
        if sent_tokens > max_tokens:
            if current_parts:
                segments.append(" ".join(current_parts))
                current_parts = []
                current_tokens = 0
            # Hard word-level split for unpunctuated wall-of-text pages
            words = sentence.split()
            word_buf: list[str] = []
            for word in words:
                candidate = " ".join([*word_buf, word])
                if word_buf and estimate_token_count(candidate) > max_tokens:
                    segments.append(" ".join(word_buf))
                    word_buf = [word]
                else:
                    word_buf.append(word)
            if word_buf:
                segments.append(" ".join(word_buf))
            continue

        if current_parts and current_tokens + sent_tokens > max_tokens:
            segments.append(" ".join(current_parts))
            current_parts = [sentence]
            current_tokens = sent_tokens
        else:
            current_parts.append(sentence)
            current_tokens += sent_tokens

    if current_parts:
        segments.append(" ".join(current_parts))
    return segments


def _tail_overlap_units(units: list[tuple[int, str]], overlap_tokens: int) -> list[tuple[int, str]]:
    """Keep trailing paragraph units totaling up to overlap_tokens for contextual continuity."""
    if overlap_tokens <= 0 or not units:
        return []
    kept: list[tuple[int, str]] = []
    running = 0
    for page_num, text in reversed(units):
        t_count = estimate_token_count(text)
        if kept and running + t_count > overlap_tokens:
            break
        kept.append((page_num, text))
        running += t_count
        if running >= overlap_tokens:
            break
    kept.reverse()
    return kept


def chunk_pages(
    pages: list[ExtractedPage],
    *,
    target_tokens: int = 650,
    overlap_tokens: int = 90,
) -> list[DocumentChunk]:
    """Chunk extracted PDF pages into overlapping ~500-800 token segments with page numbers."""
    if target_tokens < 100:
        raise ValueError("target_tokens must be >= 100")
    if overlap_tokens < 0 or overlap_tokens >= target_tokens:
        raise ValueError("overlap_tokens must be >= 0 and < target_tokens")

    # Flatten pages into atomic paragraph/sentence units annotated with source page_number
    atomic_units: list[tuple[int, str]] = []
    for page in pages:
        paragraphs = [p.strip() for p in re.split(r"\n{2,}", page.text) if p.strip()]
        for para in paragraphs:
            for piece in _split_long_paragraph(para, max_tokens=target_tokens):
                atomic_units.append((page.page_number, piece))

    if not atomic_units:
        return []

    chunks: list[DocumentChunk] = []
    buffer: list[tuple[int, str]] = []
    buffer_tokens = 0

    def flush(buf: list[tuple[int, str]]) -> None:
        if not buf:
            return
        content = "\n\n".join(text for _, text in buf).strip()
        if not content:
            return
        page_numbers = sorted({p for p, _ in buf})
        primary_page = buf[0][0]
        chunks.append(
            DocumentChunk(
                chunk_index=len(chunks),
                page_number=primary_page,
                content=content,
                token_count=estimate_token_count(content),
                metadata={
                    "page_start": page_numbers[0],
                    "page_end": page_numbers[-1],
                    "pages": page_numbers,
                    "char_count": len(content),
                },
            )
        )

    for page_num, unit_text in atomic_units:
        unit_tokens = estimate_token_count(unit_text)
        if buffer and buffer_tokens + unit_tokens > target_tokens:
            flush(buffer)
            overlap = _tail_overlap_units(buffer, overlap_tokens=overlap_tokens)
            # Ensure forward progress even if overlap + unit exceeds target_tokens
            if overlap and (
                sum(estimate_token_count(t) for _, t in overlap) + unit_tokens > target_tokens
            ):
                overlap = overlap[-1:] if estimate_token_count(overlap[-1][1]) < target_tokens else []
            buffer = [*overlap, (page_num, unit_text)]
            buffer_tokens = sum(estimate_token_count(t) for _, t in buffer)
        else:
            buffer.append((page_num, unit_text))
            buffer_tokens += unit_tokens

    flush(buffer)
    return chunks
