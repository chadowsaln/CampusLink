"""RAG module: PDF text extraction, Arabic/English chunking, and pgvector retrieval."""

from app.modules.rag.chunker import DocumentChunk, chunk_pages, estimate_token_count
from app.modules.rag.pdf_extractor import (
    PDF_MAGIC_BYTES,
    ExtractedPage,
    extract_pdf_pages,
    is_valid_pdf_bytes,
)
from app.modules.rag.retriever import RagRetriever, RetrievedChunk

__all__ = [
    "PDF_MAGIC_BYTES",
    "DocumentChunk",
    "ExtractedPage",
    "RagRetriever",
    "RetrievedChunk",
    "chunk_pages",
    "estimate_token_count",
    "extract_pdf_pages",
    "is_valid_pdf_bytes",
]
