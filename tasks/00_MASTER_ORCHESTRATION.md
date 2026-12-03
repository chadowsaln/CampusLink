# 00 — دليل التنسيق والتشغيل المتوازي للنماذج (Multi-Model Orchestration Guide)

صُمّم هذا المجلد (`tasks/`) لتمكين **عدة نماذج ذكاء اصطناعي (AI Agents / Models)** من العمل على مشروع **CampusLink v2.0** **في نفس الوقت وبالتوازي الكامل** دون حدوث تضارب في الكود (`Git Merge Conflicts`) أو عدم توافق بين الواجهة والخلفية وقاعدة البيانات.

---

## 1. خريطة توزيع النماذج والملكية الحصرية للملفات (Strict File Ownership Matrix)

> **القاعدة الذهبية للتوازي**: كل نموذج يمتلك مجلداته المحددة فقط، ويُمنع منعاً باتاً تعديل أي ملف خارج نطاق ملكيته. عند الحاجة لتغيير مشترك، يُسجّل في عقد مشترك أو يُنسّق عبر الـ Orchestrator.

| رقم المسار | ملف المهمة | دور النموذج (Agent Role) | المجلدات المملوكة حصرياً (Write Access) | يعمل بالتوازي في |
| :--- | :--- | :--- | :--- | :--- |
| **Track 01** | [01_TRACK_DATABASE_SUPABASE.md](./01_TRACK_DATABASE_SUPABASE.md) | مهندس قواعد البيانات والأمان (Supabase & RLS) | `supabase/**`, `docs/DATABASE_SCHEMA.md`, `docs/RLS_POLICIES.md` | **الموجة 1 (فوراً)** |
| **Track 02** | [02_TRACK_FASTAPI_AI_BACKEND.md](./02_TRACK_FASTAPI_AI_BACKEND.md) | مهندس الخلفية والذكاء الاصطناعي (FastAPI + RAG) | `backend/api/**`, `docs/API_SPEC.md` | **الموجة 1 (فوراً)** |
| **Track 03** | [03_TRACK_FLUTTER_FOUNDATION_OFFLINE.md](./03_TRACK_FLUTTER_FOUNDATION_OFFLINE.md) | مهندس نواة Flutter ونظام التصميم و Drift Sync | `pubspec.yaml` (root), `melos.yaml`, `packages/core/**`, `packages/design_system/**`, `packages/local_storage/**`, `docs/ARCHITECTURE.md` | **الموجة 1 (فوراً)** |
| **Track 04** | [04_TRACK_FLUTTER_ACADEMIC_CORE.md](./04_TRACK_FLUTTER_ACADEMIC_CORE.md) | مهندس الوحدة الأكاديمية والتطبيق الرئيسي | `packages/academic/**`, `apps/campuslink_app/**` | **الموجة 2** *(أو فوراً بواجهات مستقلة)* |
| **Track 05** | [05_TRACK_FLUTTER_AI_TUTOR.md](./05_TRACK_FLUTTER_AI_TUTOR.md) | مهندس واجهات المساعد الذكي والاختبارات | `packages/ai_tutor/**` | **الموجة 2** *(أو فوراً بواجهات مستقلة)* |
| **Track 06** | [06_TRACK_FLUTTER_COMMUNITY_RESOURCES.md](./06_TRACK_FLUTTER_COMMUNITY_RESOURCES.md) | مهندس مكتبة الموارد والمجموعات والمجتمع | `packages/resources/**`, `packages/community/**` | **الموجة 2** *(أو فوراً بواجهات مستقلة)* |
| **Track 07** | [07_TRACK_QA_SECURITY_DEVOPS.md](./07_TRACK_QA_SECURITY_DEVOPS.md) | مهندس الأتمتة والأمان والجودة (CI/CD & QA) | `.github/workflows/**`, `scripts/**`, `docs/PRD.md`, `docs/MVP_READINESS.md` | **الموجة 1 + التدقيق النهائي** |

---

## 2. خطة التشغيل المتوازي (Parallel Execution Waves)

```mermaid
flowchart LR
    subgraph W1["الموجة 1: تشتغل 4 نماذج معاً من الدقيقة الأولى"]
        T1["Track 01: Supabase + pgvector + RLS"]
        T2["Track 02: FastAPI + AI Workers"]
        T3["Track 03: Flutter Core + Design + Drift"]
        T7A["Track 07: CI/CD + Linting Scripts"]
    end

    subgraph W2["الموجة 2: تشتغل 3 نماذج واجهات وميزات معاً"]
        T4["Track 04: App Shell + Auth + Academic"]
        T5["Track 05: AI Tutor + Quizzes UI"]
        T6["Track 06: Resource Hub + Study Groups + Feed"]
    end

    subgraph W3["الموجة 3: الربط النهائي والتدقيق الأمني"]
        INT["دمج المسارات في apps/campuslink_app + اختبارات E2E & RLS"]
    end

    W1 --> W2 --> W3
```

### كيف تشغّل النماذج عملياً؟
1. **عبر Git Branches / Worktrees (الأفضل لمنع أي تداخل أثناء البناء)**:
   - أنشئ فرعاً لكل نموذج:
     - `feat/track-01-database`
     - `feat/track-02-fastapi-ai`
     - `feat/track-03-flutter-foundation`
     - `feat/track-04-academic-app`
     - `feat/track-05-ai-tutor`
     - `feat/track-06-community-resources`
     - `feat/track-07-devops-qa`
2. **أعطِ كل نموذج ملفه المخصص** (انسخ قسم **"Prompt جاهز للتشغيل"** الموجود في نهاية كل ملف مهمة).

---

## 3. العقود البرمجية المشتركة الملزمة لكل النماذج (Canonical Contracts)

لكي تعمل النماذج في وقت واحد دون انتظار بعضها، يجب على **جميع النماذج السبعة** الالتزام الحرفي بالعقود التالية:

### أ. القرارات الهندسية العامة
1. **المعرّفات**: جميع المفاتيح الأساسية والأجنبية هي `UUID v4` (`String` في Dart/JSON، `uuid` في PostgreSQL/Python).
2. **التواريخ**: جميع الطوابع الزمنية بصيغة `ISO-8601 UTC` (`timestamptz` في PostgreSQL).
3. **سياسة البريد الإلكتروني**: التسجيل مفتوح **بأي بريد إلكتروني عادي** (Gmail, Outlook, إلخ). إذا طابق نطاق البريد `universities.allowed_domains` يحصل المستخدم تلقائياً على `is_university_verified = true` و `verification_method = 'domain_auto'`، وإلا يكون `false` مع عمل كامل للتطبيق.
4. **أبعاد المتجهات**: `vector(1536)` مع فهرس `HNSW` (`vector_cosine_ops`).

### ب. عقد المزامنة دون إنترنت (Offline-First Sync Contract)
تحتوي الجداول القابلة للمزامنة (`profiles`, `courses`, `enrollments`, `schedules`, `assignments`, `exams`, `task_status`, `resources`, `posts`) على الأعمدة الإلزامية التالية:
- `id` (`uuid`)
- `created_at` (`timestamptz`)
- `updated_at` (`timestamptz` — توقيت التعديل المحلي)
- `server_updated_at` (`timestamptz` — يولّده الخادم فقط عبر Trigger ولا يُسمح للعميل بتزويره، ويُستخدم كمؤشر `cursor` في Delta Sync)
- `is_deleted` (`boolean DEFAULT false` — الحذف الناعم `Soft Delete` لضمان انتقال الحذف لبقية أجهزة الطالب)
- `field_timestamps` (`jsonb DEFAULT '{}'::jsonb` في `schedules`, `assignments`, `exams` — لحل التعارض بطريقة **Field-level Last-Write-Wins**).

### ج. عقد المصادقة ونقاط FastAPI (API Contract between Track 02 & Track 05)
- **ترويسة المصادقة**: `Authorization: Bearer <SUPABASE_ACCESS_TOKEN>` في كل طلب إلى FastAPI.
- **ترويسة عدم التكرار (اختيارية للعمليات الحساسة)**: `X-Idempotency-Key: <UUID>`.
- **المسارات القياسية في FastAPI** (Base URL: `/api/v1`):
  1. `POST /api/v1/documents/{document_id}/ingest` ← إرجاع `202 Accepted` مع `{"document_id": "...", "status": "processing", "job_id": "..."}`
  2. `GET /api/v1/documents/{document_id}/status` ← إرجاع حالة المعالجة وعدد الشظايا `chunks_count`
  3. `POST /api/v1/ai/summarize` ← تلخيص ملف أو نص (`document_id`, `language`, `detail_level`)
  4. `POST /api/v1/ai/explain` ← شرح مفهوم دراسي مع سياق اختياري من `document_ids`
  5. `POST /api/v1/ai/quizzes/generate` ← توليد اختبار مهيكل (`document_id`, `question_count`, `difficulty`, `question_types`)
  6. `POST /api/v1/ai/flashcards/generate` ← توليد بطاقات استذكار (`document_id`, `card_count`)
  7. `POST /api/v1/ai/chat` ← محادثة RAG مع الملفات مع إرجاع `citations: [{"chunk_id", "page_number", "excerpt"}]`
  8. `GET /api/v1/quotas/me` ← إرجاع استهلاك الطالب اليومي والحد الأقصى المتبقي حسب خطته (`free` | `student_plus` | `university_enterprise`).

### د. عقد أسماء حزم Dart في الـ Monorepo
- `campuslink_core` (`packages/core`)
- `campuslink_design_system` (`packages/design_system`)
- `campuslink_local_storage` (`packages/local_storage`)
- `campuslink_academic` (`packages/academic`)
- `campuslink_ai_tutor` (`packages/ai_tutor`)
- `campuslink_resources` (`packages/resources`)
- `campuslink_community` (`packages/community`)
- `campuslink_app` (`apps/campuslink_app`)

> **قاعدة عزل الحزم في الموجة 2**: يُمنع أن تستورد حزمة ميزة (`academic`, `ai_tutor`, `resources`, `community`) حزمة ميزة أخرى مباشرة! تعتمد حزم الميزات فقط على (`campuslink_core`, `campuslink_design_system`, `campuslink_local_storage`)، ويقوم التطبيق المجمع `apps/campuslink_app` فقط بربط المسارات (`GoRouter`) بينها.
