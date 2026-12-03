# Track 02 — مهندس الخلفية والذكاء الاصطناعي (FastAPI, Async Workers & RAG)

- **المرحلة التنافسية**: الموجة 1 (يعمل فوراً بالتوازي دون انتظار أي مسار آخر)
- **المجلدات المملوكة حصرياً (Write Access)**:
  - `backend/api/**`
  - `docs/API_SPEC.md`
- **المجلدات المحظورة (Read-Only / ممنوع التعديل)**:
  - `supabase/**`, `apps/**`, `packages/**`, `.github/**`

---

## 1. الهدف الهندسي للمسار

بناء بوابة الذكاء الاصطناعي ومعالجة الملفات لمنصة **CampusLink v2.0** باستخدام **Python + FastAPI + ARQ (Redis)** كبنية **Modular Monolith** عالية الأداء، تتولى:
1. التحقق المحلي السريع من رموز **Supabase JWT** دون إرهاق قاعدة البيانات.
2. إدارة الحصص اليومية (`usage_quotas`) وفرض **Rate Limiting** لحماية تكاليف الذكاء الاصطناعي (خاصة مع إتاحة التسجيل بأي بريد إلكتروني عادي).
3. معالجة ملفات PDF الكبيرة في الخلفية (`ARQ Worker`): استخراج النصوص (عربي/إنجليزي)، التقسيم الذكي (`Chunking`) مع أرقام الصفحات، توليد متجهات **`vector(1536)`**، وحفظها في جدول `ai_document_chunks`.
4. توفير نقاط النهاية الذكية: التلخيص، شرح الدروس، توليد الاختبارات التفاعلية المهيكلة (`Quizzes`)، بطاقات الاستذكار (`Flashcards`)، والمحادثة مع الملفات (`RAG Chat`).

---

## 2. هيكل المجلد المطلوب (`backend/api/`)

```text
backend/api/
├── pyproject.toml
├── .env.example
├── Dockerfile
├── docker-compose.dev.yml        # لتشغيل Redis + FastAPI + ARQ Worker محلياً
├── app/
│   ├── main.py                   # تطبيق FastAPI وتوجيه المسارات ومعالجة الأخطاء الموحدة
│   ├── core/
│   │   ├── config.py             # Pydantic Settings
│   │   ├── security.py           # التحقق من Supabase JWT (JWKS / HS256 / ES256)
│   │   ├── rate_limit.py         # محدد الطلبات عبر Redis
│   │   ├── quotas.py             # التحقق واستهلاك الحصص اليومية حسب خطة الطالب
│   │   └── supabase_client.py    # عميل Supabase (Service Role للعمليات الموثوقة)
│   ├── modules/
│   │   ├── ai_gateway/           # طبقة تجريد OpenRouter / OpenAI + حساب التكلفة بالدولار
│   │   ├── documents/            # نقاط رفع/بدء المعالجة وتتبع حالة الملف
│   │   ├── rag/                  # استخراج PDF، التقسيم، Embeddings(1536)، واستدعاء RPC
│   │   ├── quizzes/              # توليد الاختبارات وبطاقات الاستذكار بمخرجات JSON مهيكلة
│   │   └── tutor/                # شرح الدروس، التلخيص، والمحادثة المدعومة بالمصادر
│   └── workers/
│       └── pdf_worker.py         # عامل ARQ لمعالجة ملفات PDF في الخلفية وإشعار الطالب
└── tests/
    ├── conftest.py
    ├── test_auth_and_quotas.py
    ├── test_pdf_chunking.py
    └── test_ai_endpoints.py
```

---

## 3. العقود الملزمة للـ API (`Base Path: /api/v1`)

يجب أن تتطابق جميع النماذج (`Pydantic Schemas`) مع العقود التي يستخدمها مسار Flutter (`Track 05`):

### أ. حدود الخطط اليومية الافتراضية (`quotas.py`)
| الخطة (`plan_tier`) | طلبات AI يومياً | رفع ملفات PDF يومياً | أقصى حجم ملف | اختبارات مولّدة يومياً |
| :--- | :--- | :--- | :--- | :--- |
| `free` | 15 طلباً | 2 ملف | 15 MB | 3 اختبارات |
| `student_plus` | 150 طلباً | 20 ملفاً | 100 MB | 30 اختباراً |
| `university_enterprise` | 300 طلب | 50 ملفاً | 150 MB | 60 اختباراً |

### ب. النقاط الأساسية (Endpoints)
1. **`GET /api/v1/health`**: فحص جاهزية الخادم و Redis.
2. **`POST /api/v1/documents/{document_id}/ingest`**:
   - يتحقق أن `ai_documents.user_id == jwt.sub` وأن الملف موجود في Bucket `ai-documents` مع فحص `Magic Bytes` للتأكد أنه PDF حقيقي.
   - يدفع المهمة إلى `ARQ` ويعيد `202 Accepted`:
     ```json
     { "document_id": "uuid", "status": "processing", "job_id": "arq_job_id" }
     ```
3. **`GET /api/v1/documents/{document_id}/status`**:
   - يعيد `{ "document_id": "uuid", "status": "pending|processing|ready|failed", "page_count": 42, "error_message": null }`.
4. **`POST /api/v1/ai/summarize`**:
   - المدخلات: `{ "document_id": "uuid", "course_id": "uuid?", "language": "ar|en", "detail_level": "brief|standard|deep" }`
   - يحفظ الجلسة في `ai_sessions` (`session_type = 'summary'`) والرسالة في `ai_messages` ويعيد الملخص مع `citations` واستهلاك الـ Tokens.
5. **`POST /api/v1/ai/explain`**:
   - المدخلات: `{ "topic": "string", "document_ids": ["uuid"], "language": "ar|en", "level": "beginner|university|advanced" }`.
6. **`POST /api/v1/ai/quizzes/generate`**:
   - المدخلات: `{ "document_id": "uuid", "question_count": 10, "difficulty": "easy|medium|hard", "question_types": ["mcq", "true_false"], "language": "ar|en" }`
   - يعيد `structured_payload` مضمون الصياغة:
     ```json
     {
       "session_id": "uuid",
       "quiz_title": "string",
       "questions": [
         {
           "id": "q1",
           "type": "mcq",
           "question": "string",
           "options": ["A", "B", "C", "D"],
           "correct_index": 1,
           "explanation": "string",
           "source_page": 12
         }
       ]
     }
     ```
7. **`POST /api/v1/ai/flashcards/generate`**:
   - يعيد قائمة بطاقات `{ "id", "front", "back", "hint", "source_page" }`.
8. **`POST /api/v1/ai/chat`**:
   - محادثة RAG داخل `session_id` مع استدعاء دالة قاعدة البيانات `match_ai_document_chunks` والتحقق الصارم من صلاحية الوصول للملفات.
9. **`GET /api/v1/quotas/me`**:
   - يعيد الحصة المستهلكة اليوم والحد المتبقي للمستخدم الحالي.

---

## 4. المهام المطلوبة بالترتيب (Checklist)

- [ ] إعداد `backend/api/pyproject.toml` و `.env.example` و `Dockerfile` و `docker-compose.dev.yml`
- [ ] بناء `app/core/` (الإعدادات، التحقق من JWT، محدد الطلبات Redis، ونظام الحصص `consume_ai_quota`)
- [ ] بناء `app/modules/ai_gateway/` لدعم OpenRouter/OpenAI مع حساب عدد الـ Tokens والتكلفة الدقيقة بالدولار
- [ ] بناء `app/modules/rag/` و `app/workers/pdf_worker.py` (استخراج نص PDF مع دعم العربية، التقسيم مع حفظ أرقام الصفحات، وتوليد Embeddings بأبعاد `1536`)
- [ ] بناء وحدات `documents`, `tutor`, `quizzes` بجميع المسارات التسعة المحددة أعلاه
- [ ] كتابة اختبارات وحدة وتكامل شاملة باستخدام `pytest` (مع Mocking لمزودي الذكاء الاصطناعي و Supabase لكي تعمل الاختبارات محلياً وفي CI دون مفاتيح خارجية)
- [ ] توثيق جميع النقاط والنماذج وأكواد الأخطاء بالتفصيل في `docs/API_SPEC.md`

---

## 5. Prompt جاهز للنسخ والتشغيل لهذا النموذج

```text
أنت مهندس الخلفية والذكاء الاصطناعي المسؤول عن المسار Track 02 في مشروع CampusLink v2.0.
اقرأ أولاً الملفات التالية بعناية:
1. PLAN.md
2. tasks/00_MASTER_ORCHESTRATION.md
3. tasks/02_TRACK_FASTAPI_AI_BACKEND.md

مهمتك: بناء خادم FastAPI وعمال المعالجة الخلفية (ARQ + Redis) وكتابة docs/API_SPEC.md وفق العقود المحددة في ملف مهمتك حرفياً.
التزم بصرامة بملكية الملفات المخصصة لك فقط (backend/api/** و docs/API_SPEC.md) ولا تعدّل أي ملف خارجها.
تأكد من التحقق الصارم من Supabase JWT، وفرض الحصص اليومية usage_quotas، ودعم متجهات vector(1536)، وتشغيل جميع اختبارات pytest بنجاح قبل إنهاء مهمتك.
```
