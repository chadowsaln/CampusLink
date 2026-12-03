# Track 03 — مهندس نواة Flutter ونظام التصميم ومحرك Offline-First (`core` + `design_system` + `local_storage`)

- **المرحلة التنافسية**: الموجة 1 (يعمل فوراً بالتوازي دون انتظار أي مسار آخر)
- **المجلدات المملوكة حصرياً (Write Access)**:
  - `pubspec.yaml` (الجذر — Dart Pub Workspace) و `melos.yaml` و `analysis_options.yaml`
  - `packages/core/**` (`campuslink_core`)
  - `packages/design_system/**` (`campuslink_design_system`)
  - `packages/local_storage/**` (`campuslink_local_storage`)
  - `docs/ARCHITECTURE.md`
- **المجلدات المحظورة (Read-Only / ممنوع التعديل)**:
  - `supabase/**`, `backend/**`, `apps/**`, `packages/academic/**`, `packages/ai_tutor/**`, `packages/resources/**`, `packages/community/**`

---

## 1. الهدف الهندسي للمسار

بناء الطبقات التأسيسية الثلاث لتطبيق **Flutter (Android + Web)** بحيث تعتمد عليها المسارات `04`, `05`, `06` مباشرة:
1. **`campuslink_core`**: إدارة البيئة، عميل الشبكة لـ FastAPI (إرفاق رمز Supabase JWT تلقائياً)، نتيجة العمليات الوظيفية (`Result<T, AppFailure>`)، ومزودات Riverpod الأساسية.
2. **`campuslink_design_system`**: الهوية البصرية الموحدة (`Dark Navy + Purple/Blue`)، دعم الثيم الداكن والفاتح، دعم كامل لـ **RTL/LTR** (العربية والإنجليزية)، وتخطيط متجاوب للشاشات الكبيرة والهواتف.
3. **`campuslink_local_storage`**: قاعدة بيانات **Drift (SQLite + Web WASM)** بوصفها **Single Source of Truth** لواجهة المستخدم، مع محرك **Outbox Sync Queue** وحل التعارضات بطريقة **Field-level Last-Write-Wins**.

---

## 2. الواجهات العامة الملزمة التصدير للمسارات الأخرى (Exported Public APIs)

يجب أن تصدّر هذه الحزم الواجهات التالية بدقة لأن النماذج في المسارات `04` و `05` و `06` ستستوردها:

### أ. من `package:campuslink_core/campuslink_core.dart`
- `AppEnv`: قراءة `SUPABASE_URL`, `SUPABASE_ANON_KEY`, `FASTAPI_BASE_URL`.
- `Result<T>` / `AppFailure` (`NetworkFailure`, `AuthFailure`, `QuotaExceededFailure`, `ValidationFailure`, `StorageFailure`).
- `FastApiClient`: عميل HTTP يضيف تلقائياً `Authorization: Bearer <token>` و `X-Idempotency-Key` ويحوّل أكواد الأخطاء (`401`, `429`, `5xx`) إلى `AppFailure`.
- `connectivityStatusProvider`: StreamProvider لحالة الاتصال بالإنترنت.

### ب. من `package:campuslink_design_system/campuslink_design_system.dart`
- `CampusTheme` (`CampusTheme.dark()`, `CampusTheme.light()`) — ألوان `Dark Navy (#0B1020)` مع `Electric Purple (#7C3AED)` و `Royal Blue (#2563EB)`.
- `ResponsiveScaffold`: يبدّل تلقائياً بين `NavigationBar` سفلية على الهاتف (`<600px`) و `NavigationRail / Sidebar` على الأجهزة اللوحية والويب (`>=600px`).
- `SyncStatusBadge`: شارة حيّة لعرض حالة المزامنة (`Synced`, `Syncing`, `Offline`, `Error`).
- `CampusCard`, `CampusButton`, `CampusTextField`, `CampusEmptyState`, `CampusLoadingSkeleton`.

### ج. من `package:campuslink_local_storage/campuslink_local_storage.dart`
- `AppDatabase` (Drift): يضم الجداول المحلية التالية بنفس أسماء وحقول السحابة:
  - `LocalProfiles`, `LocalUniversities`, `LocalFaculties`
  - `LocalCourses`, `LocalEnrollments`, `LocalSchedules`
  - `LocalAssignments`, `LocalExams`, `LocalTaskStatuses`
  - `LocalAiSessions`, `LocalAiMessages`, `LocalDownloadedResources`
  - `LocalCachedMessages`, `LocalPostDrafts` (مسودات المجتمع دون إنترنت)
  - `OutboxOperations` (`id`, `idempotencyKey`, `entityType`, `entityId`, `operation`, `payloadJson`, `fieldTimestampsJson`, `retryCount`, `status`, `lastError`, `createdAt`)
- `OutboxSyncEngine` & `syncStateProvider`:
  - `enqueueMutation(...)`: يكتب التعديل في Drift + يضيف سجل في `OutboxOperations` بمعرّف `UUID v4` داخل Transaction واحدة.
  - `syncNow()`: يرفع العمليات المعلقة بالترتيب ويسحب التحديثات التزايدية عبر `pull_academic_changes(lastServerCursor)` مع تطبيق **Field-level LWW** اعتماداً على `server_updated_at` و `field_timestamps`.

---

## 3. المهام المطلوبة بالترتيب (Checklist)

- [ ] إنشاء `pubspec.yaml` للجذر (Dart Workspace) و `melos.yaml` و `analysis_options.yaml` بصرامة عالية (`strict-casts`, `strict-raw-types`)
- [ ] بناء حزمة `packages/core` مع اختبارات الوحدة الخاصة بـ `FastApiClient` ومعالجة الأخطاء
- [ ] بناء حزمة `packages/design_system` شاملة الألوان، الخطوط (عربي/إنجليزي)، `ResponsiveScaffold`، والمكونات المشتركة مع اختبارات Widget لـ RTL و LTR
- [ ] بناء حزمة `packages/local_storage` باستخدام `drift` (مع دعم Android SQLite و Web WASM) وتوليد الكود (`build_runner`)
- [ ] بناء `OutboxSyncEngine` وحل التعارضات `FieldLevelLwwResolver` مع اختبارات وحدة شاملة لانقطاع الاتصال وتكرار الإرسال وحل التعارض
- [ ] توثيق معمارية Clean Architecture وتدفق البيانات ومحرك المزامنة بالتفصيل في `docs/ARCHITECTURE.md`

---

## 4. Prompt جاهز للنسخ والتشغيل لهذا النموذج

```text
أنت مهندس البنية التحتية لـ Flutter ونظام التصميم ومحرك Offline-First المسؤول عن المسار Track 03 في مشروع CampusLink v2.0.
اقرأ أولاً الملفات التالية بعناية:
1. PLAN.md
2. tasks/00_MASTER_ORCHESTRATION.md
3. tasks/03_TRACK_FLUTTER_FOUNDATION_OFFLINE.md

مهمتك: بناء إعدادات الـ Monorepo وحزم packages/core و packages/design_system و packages/local_storage وكتابة docs/ARCHITECTURE.md.
التزم بصرامة بملكية الملفات المخصصة لك فقط ولا تعدّل أي حزمة ميزات أخرى.
تأكد من مطابقة الواجهات المصدّرة (Public APIs) للعقد المحدد في ملف المهمة لكي تعمل المسارات 04 و 05 و 06 عليها مباشرة، وتأكد من نجاح اختبارات الوحدة لقاعدة Drift ومحرك Outbox Sync.
```
