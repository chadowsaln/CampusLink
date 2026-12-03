# Track 05 — مهندس واجهات المساعد الذكي والاختبارات (`packages/ai_tutor`)

- **المرحلة التنافسية**: الموجة 2 (يعمل بالتوازي الكامل مع المسارين `04` و `06`)
- **المجلدات المملوكة حصرياً (Write Access)**:
  - `packages/ai_tutor/**` (`campuslink_ai_tutor`)
- **المجلدات المحظورة (Read-Only / ممنوع التعديل)**:
  - جميع المجلدات الأخرى خارج `packages/ai_tutor/**`

---

## 1. الهدف الهندسي للمسار

بناء حزمة المساعد التعليمي الذكي **`packages/ai_tutor`** بتجربة تفاعلية متكاملة تتصل بـ Supabase Storage وبوابة **FastAPI (`Track 02`)** وتخزّن سجل الجلسات والملخصات والاختبارات السابقة محلياً في **Drift (`Track 03`)** لمراجعتها دون إنترنت:
1. رفع ملفات PDF للمقررات إلى Bucket `ai-documents` وتتبع حالتها لحظياً (`pending` ← `processing` ← `ready` / `failed`).
2. واجهة تلخيص المحاضرات وشرح المفاهيم المعقدة مع تنسيق Markdown والاستشهاد بأرقام الصفحات.
3. مشغّل الاختبارات التفاعلي (**Interactive Quiz Player**) لعرض أسئلة الاختيار من متعدد والصح/خطأ، حساب الدرجة، وشرح سبب كل إجابة.
4. عارض بطاقات الاستذكار (**Flashcards Deck**) بتأثير قلب البطاقة وتتبع البطاقات المتقنة.
5. واجهة المحادثة مع الملفات (**Document RAG Q&A**) وعرض عداد الحصة اليومية المتبقية (`usage_quotas`).

---

## 2. هيكل الحزمة المطلوب (`packages/ai_tutor/`)

```text
packages/ai_tutor/
├── pubspec.yaml
├── lib/
│   ├── campuslink_ai_tutor.dart     # يصدر aiTutorRoutes + الشاشات الرئيسية + المزودات العامة
│   └── src/
│       ├── domain/
│       │   ├── entities/            # AiDocument, AiSession, AiMessage, QuizPayload, Flashcard, QuotaStatus
│       │   └── repositories/        # AiTutorRepository
│       ├── data/
│       │   ├── datasources/         # FastApiAiRemoteDataSource, SupabaseDocStorageDataSource, LocalAiCacheDataSource
│       │   └── repositories/        # AiTutorRepositoryImpl
│       └── presentation/
│           ├── providers/           # Riverpod Controllers (Upload, Quota, Session, QuizRunner, FlashcardDeck)
│           ├── screens/
│           │   ├── ai_hub_screen.dart
│           │   ├── document_manager_screen.dart
│           │   ├── summary_and_explain_screen.dart
│           │   ├── quiz_player_screen.dart
│           │   ├── flashcards_screen.dart
│           │   └── rag_chat_screen.dart
│           └── widgets/             # QuotaMeterWidget, CitationChip, ProcessingStatusBanner
└── test/
```

---

## 3. قواعد التكامل مع الخلفية والعمل دون إنترنت

1. **التوافق الحرفي مع مسارات FastAPI (`Track 02`)**:
   - استخدم `FastApiClient` من `campuslink_core` لاستدعاء المسارات القياسية المحددة في `tasks/00_MASTER_ORCHESTRATION.md` (`/api/v1/documents/{id}/ingest`, `/api/v1/ai/summarize`, `/api/v1/ai/explain`, `/api/v1/ai/quizzes/generate`, `/api/v1/ai/flashcards/generate`, `/api/v1/ai/chat`, `/api/v1/quotas/me`).
2. **مسار رفع الملفات الآمن (Non-Blocking Upload Pipeline)**:
   - يرفع الملف إلى مسار `{user_id}/{document_id}/{filename}.pdf` في Bucket `ai-documents`.
   - ينشئ سجل `ai_documents` في Supabase، ثم يستدعي `/api/v1/documents/{id}/ingest`.
   - يستمع لتغير حالة السجل عبر Supabase Realtime Stream لعرض التحول التلقائي من `جاري المعالجة...` إلى `جاهز للمذاكرة` دون الحاجة لتحديث الصفحة يدوياً.
3. **سلوك عدم الاتصال بالإنترنت (Offline Policy)**:
   - عند انقطاع الاتصال (`connectivityStatusProvider == offline`):
     - تظل جميع الجلسات السابقة، الملخصات المحفوظة، الاختبارات المولّدة سابقاً، وبطاقات الاستذكار **متاحة بالكامل للقراءة وإعادة التدرب عليها محلياً** من جداول Drift (`LocalAiSessions`, `LocalAiMessages`).
     - يتم تعطيل أزرار "توليد جديد / رفع ملف / إرسال رسالة ذكية" برسالة واضحة أن الميزة تتطلب اتصالاً بالخادم.
4. **معالجة انتهاء الحصة اليومية (`429 QuotaExceededFailure`)**:
   - عرض نافذة أنيقة توضح استهلاك الحصة اليومية وموعد تجددها ومزايا الترقية إلى خطة `Student Plus`.

---

## 4. المهام المطلوبة بالترتيب (Checklist)

- [ ] بناء طبقة `domain` للوثائق والجلسات والاختبارات وبطاقات الاستذكار والحصص اليومية
- [ ] بناء `data` للربط مع Supabase Storage + Realtime و FastAPI وحفظ النسخة المحلية في Drift
- [ ] بناء شاشة المساعد الذكي الرئيسية (`AiHubScreen`) مع شريط الحصة اليومية (`QuotaMeterWidget`)
- [ ] بناء شاشة رفع وإدارة ملفات PDF مع التتبع الحي لحالة المعالجة في الخلفية
- [ ] بناء شاشة الملخصات وشرح الدروس مع عرض شرائح الاقتباس (`CitationChip` برقم الصفحة)
- [ ] بناء مشغّل الاختبارات التفاعلي (`QuizPlayerScreen`) وعارض البطاقات (`FlashcardsScreen`) وشاشة المحادثة (`RagChatScreen`)
- [ ] كتابة اختبارات الوحدة والـ Widget لمشغل الاختبارات وحالات انقطاع الإنترنت وانتهاء الحصة

---

## 5. Prompt جاهز للنسخ والتشغيل لهذا النموذج

```text
أنت مهندس واجهات المساعد الذكي والاختبارات المسؤول عن المسار Track 05 في مشروع CampusLink v2.0.
اقرأ أولاً الملفات التالية بعناية:
1. PLAN.md
2. tasks/00_MASTER_ORCHESTRATION.md
3. tasks/02_TRACK_FASTAPI_AI_BACKEND.md (لفهم عقود API والاستجابات المهيكلة)
4. tasks/03_TRACK_FLUTTER_FOUNDATION_OFFLINE.md (لفهم الحزم التأسيسية المشتركة)
5. tasks/05_TRACK_FLUTTER_AI_TUTOR.md

مهمتك: بناء حزمة packages/ai_tutor بالكامل بواجهة متجاوبة (Android + Web, RTL/LTR) وفق Clean Architecture.
التزم بصرامة بملكية الملفات المخصصة لك فقط (packages/ai_tutor/**) ولا تعدّل أي حزمة أخرى.
تأكد من عمل أرشيف الجلسات والملخصات والاختبارات المولّدة سابقاً دون إنترنت عبر Drift، ومعالجة حالات المعالجة الخلفية للملفات وانتهاء الحصة اليومية بسلاسة، مع كتابة الاختبارات الآلية للحزمة.
```
