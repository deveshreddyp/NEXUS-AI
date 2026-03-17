# professor.py - Semantic RAG engine for the Professor agent
# Uses sentence-transformers + FAISS for real vector search over PDF chunks.

from __future__ import annotations

import numpy as np

# ---------------------------------------------------------------------------
# Lazy-loaded globals (heavy imports deferred until first use)
# ---------------------------------------------------------------------------
_model = None          # SentenceTransformer instance
_index = None          # faiss.IndexFlatL2 instance
_chunks: list[str] = []  # parallel list of text chunks


def _load_model():
    """Load the sentence-transformers model on first call (lazy init)."""
    global _model
    if _model is None:
        from sentence_transformers import SentenceTransformer
        _model = SentenceTransformer("all-MiniLM-L6-v2")
    return _model


# ---------------------------------------------------------------------------
# Public API
# ---------------------------------------------------------------------------

def chunk_text(text: str, size: int = 300, overlap: int = 50) -> list[str]:
    """Split *text* into overlapping chunks of *size* characters."""
    if not text or not text.strip():
        return []
    chunks: list[str] = []
    start = 0
    while start < len(text):
        end = start + size
        chunk = text[start:end].strip()
        if chunk:
            chunks.append(chunk)
        start += size - overlap          # slide forward by (size - overlap)
    return chunks


def build_index(chunks: list[str]) -> int:
    """Embed *chunks* and store them in a FAISS IndexFlatL2 index.

    Returns the number of vectors indexed.
    """
    import faiss

    global _index, _chunks

    if not chunks:
        _index = None
        _chunks = []
        return 0

    model = _load_model()
    embeddings = model.encode(chunks, show_progress_bar=False, convert_to_numpy=True)
    embeddings = np.ascontiguousarray(embeddings, dtype="float32")

    dim = embeddings.shape[1]
    _index = faiss.IndexFlatL2(dim)
    _index.add(embeddings)
    _chunks = list(chunks)
    return _index.ntotal


def query_index(query: str, top_k: int = 3) -> list[str]:
    """Return the *top_k* most semantically similar chunks for *query*.

    Returns an empty list when no index is loaded.
    """
    if _index is None or not _chunks:
        return []

    model = _load_model()
    q_vec = model.encode([query], show_progress_bar=False, convert_to_numpy=True)
    q_vec = np.ascontiguousarray(q_vec, dtype="float32")

    k = min(top_k, _index.ntotal)
    _distances, indices = _index.search(q_vec, k)
    return [_chunks[i] for i in indices[0] if 0 <= i < len(_chunks)]


def has_index() -> bool:
    """Return True if a FAISS index is currently loaded."""
    return _index is not None and _index.ntotal > 0


def clear_index() -> None:
    """Wipe the in-memory FAISS index and chunk list."""
    global _index, _chunks
    _index = None
    _chunks = []


# ---------------------------------------------------------------------------
# ET Markets context scraper
# ---------------------------------------------------------------------------

def fetch_et_context(company_name: str) -> dict:
    """Scrape Economic Times search for *company_name* headlines.

    Returns a dict with:
        headlines  – list of up to 2 headline strings
        is_listed  – True if "NSE" or "BSE" found in the response
        ok         – True if scrape succeeded
    """
    import re as _re
    import urllib.parse
    import urllib.request

    result: dict = {"headlines": [], "is_listed": False, "ok": False}
    try:
        query = urllib.parse.quote_plus(company_name)
        url = f"https://economictimes.indiatimes.com/search?q={query}"
        req = urllib.request.Request(url, headers={
            "User-Agent": "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36"
        })
        with urllib.request.urlopen(req, timeout=3) as resp:
            html = resp.read().decode("utf-8", errors="ignore")

        # Check for stock exchange references
        result["is_listed"] = bool(_re.search(r"\b(NSE|BSE)\b", html))

        # Extract headlines from search result snippets
        # ET uses <a> tags with class 'eachStory' or data-article titles
        titles: list[str] = []
        # Pattern 1: og / article title attributes
        for m in _re.finditer(r'<a[^>]+title="([^"]{10,120})"', html):
            title = m.group(1).strip()
            if title and title not in titles and company_name.split()[0].lower() in title.lower():
                titles.append(title)
            if len(titles) >= 2:
                break
        # Pattern 2: broader headline fallback
        if len(titles) < 2:
            for m in _re.finditer(r'<h[23][^>]*>.*?<a[^>]*>([^<]{10,120})</a>', html, _re.DOTALL):
                title = m.group(1).strip()
                if title and title not in titles:
                    titles.append(title)
                if len(titles) >= 2:
                    break

        result["headlines"] = titles[:2]
        result["ok"] = True
    except Exception:
        pass  # Silently skip on failure / timeout
    return result
