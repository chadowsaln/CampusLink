# CampusLink v2.0 — FastAPI AI & RAG Backend Specification (`API_SPEC.md`)

**Base Path**: `/api/v1`  
**Backend Platform**: Firebase (Firebase Auth + Cloud Firestore Vector Search `1536` + Firebase Cloud Storage + FCM)  
**Service**: `backend/api` (FastAPI Modular Monolith + ARQ/Redis Workers)  
**Consumers**: Flutter Unified App (`packages/core` `FastApiClient`, `packages/ai_tutor`)

---

## 1. Authentication & Standard Headers

All endpoints except `GET /api/v1/health` require a valid **Firebase Auth ID Token** verified locally via Google's public JWKS (`RS256`, `https://www.googleapis.com/service_accounts/v1/jwk/securetoken@system.gserviceaccount.com`), enforcing `aud == FIREBASE_PROJECT_ID`, `iss == https://securetoken.google.com/{FIREBASE_PROJECT_ID}`, `exp`, and `sub` (Firebase UID):

| Header | Required | Description |
| :--- | :--- | :--- |
| `Authorization` | Yes (except `/health`) | `Bearer <FIREBASE_ID_TOKEN>` |
| `Content-Type` | Yes (POST) | `application/json` |
| `X-Idempotency-Key` | Optional | UUID v4 to deduplicate sensitive operations such as `/documents/{id}/ingest` |
| `X-Request-ID` | Optional | Client trace ID echoed back on all responses (auto-generated if omitted) |

---

## 2. Daily Plan Quotas & Rate Limiting

### Sliding-Window Rate Limits (Redis)
- **Per Authenticated User**: `30 requests / minute` (default, configurable via `RATE_LIMIT_USER_PER_MINUTE`)
- **Per Client IP**: `60 requests / minute` (default, configurable via `RATE_LIMIT_IP_PER_MINUTE`)
- Exceeded limits return `429 Too Many Requests` (`code: "rate_limited"`) with a `Retry-After` header.

### Daily Plan Quotas (Atomic Firestore Transaction, Reset at `00:00:00Z` UTC)

| `plan_tier` | AI Requests / Day | PDF Uploads / Day | Max PDF File Size | Quizzes / Day |
| :--- | :---: | :---: | :---: | :---: |
| `free` | 15 | 2 | 15 MB (`15,728,640` B) | 3 |
| `student_plus` | 150 | 20 | 100 MB (`104,857,600` B) | 30 |
| `university_enterprise` | 300 | 50 | 150 MB (`157,286,400` B) | 60 |

---

## 3. Unified Error Envelope

All non-2xx responses return the canonical error envelope consumed by `FastApiClient`:

```json
{
  "error": {
    "code": "quota_exceeded",
    "message": "Daily ai_requests limit reached for plan 'free' (15/15). Upgrade to Student Plus or wait until UTC midnight reset.",
    "details": {
      "quota_kind": "ai_requests",
      "plan_tier": "free",
      "used": 15,
      "limit": 15,
      "resets_at": "2026-12-03T00:00:00Z"
    },
    "request_id": "5b757653-3c88-46c2-bb1d-c5c5bb1e20fd"
  }
}
```

### Standard Error Codes
| HTTP Status | `error.code` | Cause |
| :---: | :--- | :--- |
| `401` | `unauthorized` | Missing, malformed, expired, or invalid Firebase ID token |
| `403` | `forbidden` | Caller does not own or have access to the requested Firestore document/session |
| `404` | `not_found` / `storage_object_not_found` | Target Firestore doc or Firebase Storage blob does not exist |
| `413` | `file_too_large` | PDF exceeds `max_file_size_bytes` for the user's `plan_tier` |
| `415` | `invalid_file_type` | Uploaded object failed real PDF magic-bytes check (`%PDF-`) |
| `422` | `validation_error` | Pydantic request validation failure or document status is not `ready` |
| `429` | `quota_exceeded` | User reached daily `ai_requests`, `pdf_uploads`, or `quizzes` allowance |
| `429` | `rate_limited` | Per-user or per-IP sliding-window rate limit exceeded |
| `502` | `upstream_ai_error` | Upstream OpenRouter/OpenAI provider failure |
| `503` | `ai_budget_circuit_open` / `queue_unavailable` | Global FinOps daily cost cap reached or Redis/ARQ unavailable |

---

## 4. Endpoints Reference (9 Canonical Endpoints)

### 4.1 `GET /api/v1/health`
Checks FastAPI and Redis readiness (no authentication required).

**Response `200 OK`** (`503` if Redis is unreachable):
```json
{
  "status": "ok",
  "service": "campuslink-ai-api",
  "backend": "firebase",
  "version": "2.0.0",
  "redis": "ok"
}
```

---

### 4.2 `POST /api/v1/documents/{document_id}/ingest`
Verifies `ai_documents/{document_id}.user_id == uid`, plan file-size & upload quota, and PDF magic bytes (`%PDF-`) in Firebase Storage (`ai-documents/{uid}/{document_id}/{filename}.pdf`), then enqueues an ARQ job (`process_pdf_document`).

**Headers**: `Authorization: Bearer <FIREBASE_ID_TOKEN>`, optional `X-Idempotency-Key: <UUID>`  
**Response `202 Accepted`**:
```json
{
  "document_id": "88888888-8888-4888-8888-888888888801",
  "status": "processing",
  "job_id": "pdf-ingest:9c4d1f2a-..."
}
```

> **Background Worker Lifecycle**: The ARQ worker downloads the PDF from Firebase Cloud Storage, extracts bilingual Arabic/English text page-by-page (PyMuPDF), splits into overlapping chunks (~650 tokens), generates `1536`-dim embeddings in batches, writes `ai_document_chunks` with Firestore native `Vector(1536)` fields, updates `ai_documents/{id}.status = 'ready'` (which streams live to Flutter via Firestore snapshots), records embedding tokens/cost in `usage_quotas`, writes a `notifications` document, and sends an FCM push notification when `fcm_tokens` exist.

---

### 4.3 `GET /api/v1/documents/{document_id}/status`
Returns live ingestion status, total page count, indexed chunk count, and failure message if any.

**Response `200 OK`**:
```json
{
  "document_id": "88888888-8888-4888-8888-888888888801",
  "status": "ready",
  "page_count": 42,
  "chunks_count": 31,
  "error_message": null
}
```

---

### 4.4 `POST /api/v1/ai/summarize`
Summarizes a processed PDF (`document_id`) or raw text (`text`), persists `ai_sessions` (`session_type = 'summary'`) and `ai_messages` in Firestore, and consumes daily AI quota atomically.

**Request**:
```json
{
  "document_id": "88888888-8888-4888-8888-888888888801",
  "course_id": "44444444-4444-4444-8444-444444444401",
  "language": "ar",
  "detail_level": "standard"
}
```

**Response `200 OK`**:
```json
{
  "session_id": "a1b2c3d4-0000-4000-8000-000000000001",
  "document_id": "88888888-8888-4888-8888-888888888801",
  "language": "ar",
  "detail_level": "standard",
  "summary": "## ملخص خوارزميات الجدولة\n- ...",
  "key_terms": ["Round Robin", "Time Quantum", "SJF"],
  "citations": [
    {
      "chunk_id": "88888888-8888-4888-8888-888888888801_0",
      "document_id": "88888888-8888-4888-8888-888888888801",
      "page_number": 3,
      "excerpt": "Round Robin scheduling gives each process a fixed time quantum q."
    }
  ],
  "usage": {
    "prompt_tokens": 820,
    "completion_tokens": 340,
    "total_tokens": 1160,
    "cost_usd": 0.000327,
    "model_used": "openai/gpt-4o-mini"
  }
}
```

---

### 4.5 `POST /api/v1/ai/explain`
Explains a study topic at `beginner | university | advanced` rigor, optionally grounded via Firestore Vector Search (`find_nearest`, `COSINE`) over `document_ids`.

**Request**:
```json
{
  "topic": "Explain Shortest Job First starvation",
  "document_ids": ["88888888-8888-4888-8888-888888888801"],
  "course_id": "44444444-4444-4444-8444-444444444401",
  "language": "en",
  "level": "university"
}
```

**Response `200 OK`**:
```json
{
  "session_id": "a1b2c3d4-0000-4000-8000-000000000002",
  "topic": "Explain Shortest Job First starvation",
  "language": "en",
  "level": "university",
  "explanation": "### Starvation in SJF\n...",
  "citations": [
    {
      "chunk_id": "88888888-8888-4888-8888-888888888801_1",
      "document_id": "88888888-8888-4888-8888-888888888801",
      "page_number": 7,
      "excerpt": "Shortest Job First (SJF) minimizes average waiting time but risks starvation."
    }
  ],
  "usage": {
    "prompt_tokens": 640,
    "completion_tokens": 410,
    "total_tokens": 1050,
    "cost_usd": 0.000342,
    "model_used": "openai/gpt-4o-mini"
  }
}
```

---

### 4.6 `POST /api/v1/ai/quizzes/generate`
Generates a schema-validated interactive quiz (`mcq`, `true_false`) with automatic JSON repair retry, persists `structured_payload` in Firestore `ai_messages`, and atomically increments `ai_requests_count` and `quizzes_generated`.

**Request**:
```json
{
  "document_id": "88888888-8888-4888-8888-888888888801",
  "question_count": 10,
  "difficulty": "medium",
  "question_types": ["mcq", "true_false"],
  "language": "ar"
}
```

**Response `200 OK`**:
```json
{
  "session_id": "a1b2c3d4-0000-4000-8000-000000000003",
  "quiz_title": "اختبار تدريبي: جدولة المعالج",
  "difficulty": "medium",
  "language": "ar",
  "questions": [
    {
      "id": "q1",
      "type": "mcq",
      "question": "أي خوارزمية تخصص شريحة زمنية ثابتة لكل عملية؟",
      "options": ["FCFS", "Round Robin", "SJF", "Priority"],
      "correct_index": 1,
      "explanation": "تستخدم Round Robin شريحة زمنية ثابتة q لضمان العدالة.",
      "source_page": 3
    }
  ],
  "usage": {
    "prompt_tokens": 1200,
    "completion_tokens": 780,
    "total_tokens": 1980,
    "cost_usd": 0.000648,
    "model_used": "openai/gpt-4o-mini"
  }
}
```

---

### 4.7 `POST /api/v1/ai/flashcards/generate`
Generates a structured active-recall flashcard deck persisted in Firestore `ai_sessions` (`session_type = 'flashcards'`).

**Request**:
```json
{
  "document_id": "88888888-8888-4888-8888-888888888801",
  "card_count": 12,
  "language": "en"
}
```

**Response `200 OK`**:
```json
{
  "session_id": "a1b2c3d4-0000-4000-8000-000000000004",
  "deck_title": "CPU Scheduling Flashcards",
  "language": "en",
  "cards": [
    {
      "id": "fc1",
      "front": "What is a time quantum in Round Robin?",
      "back": "A fixed CPU time slice assigned to each process in the ready queue.",
      "hint": "Usually denoted q",
      "source_page": 3
    }
  ],
  "usage": {
    "prompt_tokens": 980,
    "completion_tokens": 520,
    "total_tokens": 1500,
    "cost_usd": 0.000459,
    "model_used": "openai/gpt-4o-mini"
  }
}
```

---

### 4.8 `POST /api/v1/ai/chat`
Multi-turn RAG chat grounded via Firestore Vector Search (`1536`-dim cosine) with strict document ownership/visibility verification. Creates a new `ai_sessions` document if `session_id` is omitted, or verifies session ownership and appends to the existing conversation.

**Request**:
```json
{
  "message": "How does Round Robin differ from SJF?",
  "session_id": null,
  "document_ids": ["88888888-8888-4888-8888-888888888801"],
  "language": "en"
}
```

**Response `200 OK`**:
```json
{
  "session_id": "a1b2c3d4-0000-4000-8000-000000000005",
  "message_id": "m1b2c3d4-0000-4000-8000-000000000099",
  "answer": "Round Robin rotates processes by a fixed time quantum [Page 3], whereas SJF prioritizes the shortest burst time [Page 7].",
  "citations": [
    {
      "chunk_id": "88888888-8888-4888-8888-888888888801_0",
      "document_id": "88888888-8888-4888-8888-888888888801",
      "page_number": 3,
      "excerpt": "Round Robin scheduling gives each process a fixed time quantum q."
    }
  ],
  "usage": {
    "prompt_tokens": 710,
    "completion_tokens": 180,
    "total_tokens": 890,
    "cost_usd": 0.000215,
    "model_used": "openai/gpt-4o-mini"
  }
}
```

---

### 4.9 `GET /api/v1/quotas/me`
Returns the authenticated student's active plan limits, UTC daily consumption from `usage_quotas/{uid}_{YYYY-MM-DD}`, remaining balance, and next UTC reset timestamp.

**Response `200 OK`**:
```json
{
  "user_id": "fbUidStudentFree000000000001",
  "plan_tier": "free",
  "quota_date": "2026-12-02",
  "resets_at": "2026-12-03T00:00:00Z",
  "limits": {
    "ai_requests_daily": 15,
    "pdf_uploads_daily": 2,
    "max_file_size_bytes": 15728640,
    "quizzes_daily": 3
  },
  "used": {
    "ai_requests_count": 4,
    "ai_tokens_used": 6200,
    "pdf_uploads_count": 1,
    "quizzes_generated": 1,
    "estimated_cost_usd": 0.00231
  },
  "remaining": {
    "ai_requests": 11,
    "pdf_uploads": 1,
    "quizzes": 2
  }
}
```
