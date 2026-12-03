# Track 01 — مهندس قواعد البيانات والأمان (Supabase, `pgvector` & RLS)

- **المرحلة التنافسية**: الموجة 1 (يعمل فوراً بالتوازي دون انتظار أي مسار آخر)
- **المجلدات المملوكة حصرياً (Write Access)**:
  - `supabase/migrations/**`
  - `supabase/seed.sql`
  - `supabase/tests/**`
  - `docs/DATABASE_SCHEMA.md`
  - `docs/RLS_POLICIES.md`
- **المجلدات المحظورة (Read-Only / ممنوع التعديل)**:
  - `apps/**`, `packages/**`, `backend/**`, `.github/**`

---

## 1. الهدف الهندسي للمسار

بناء البنية الكاملة لقاعدة بيانات **PostgreSQL 16 (Supabase)** لمنصة **CampusLink v2.0** بحيث تدعم:
1. **تعدد الجامعات والمدارس (`university_id`)** من اليوم الأول.
2. **التسجيل بأي بريد إلكتروني عادي** (Gmail, Outlook, إلخ) مع **توثيق جامعي تلقائي اختياري** عند مطابقة نطاق البريد لحقل `universities.allowed_domains`.
3. **محرك المزامنة دون إنترنت (Offline-First Sync)** عبر حقول `server_updated_at`, `is_deleted`, `field_timestamps`, وجدول عدم التكرار `sync_idempotency_keys`.
4. **البحث الدلالي للذكاء الاصطناعي (RAG)** عبر امتداد `pgvector` بأبعاد **`vector(1536)`** وفهرس **`HNSW`**.
5. **أمان مطلق (`RLS`)** على جميع الجداول و Storage Buckets دون ثغرات تكرار لانهائي (`Infinite Recursion`).

---

## 2. قائمة الجداول المطلوبة (31 جدولاً موزعة على 8 مجموعات)

يجب الالتزام الحرفي بأسماء الجداول والأعمدة التالية لأن المسارات 02 إلى 06 تبني كودها عليها مباشرة:

### المجموعة 1: Identity & Multi-Tenancy
1. `universities`: `id`, `name`, `name_ar`, `slug` (unique), `country_code`, `institution_type` (`university`|`institute`|`high_school`), `allowed_domains` (`text[]`), `logo_url`, `is_active`, `created_at`, `updated_at`.
2. `faculties`: `id`, `university_id` (FK), `name`, `name_ar`, `code`, `created_at`, `updated_at`.
3. `profiles`: `id` (PK & FK -> `auth.users`), `university_id`, `faculty_id`, `email`, `full_name`, `username` (unique), `avatar_url`, `academic_year`, `role` (`student`|`moderator`|`university_admin`|`super_admin`), `plan_tier` (`free`|`student_plus`|`university_enterprise`), `is_university_verified` (`boolean`), `verification_method` (`none`|`domain_auto`|`student_id_manual`|`admin_approved`), `preferred_locale` (`ar`|`en`), `fcm_tokens` (`text[]`), `created_at`, `updated_at`, `server_updated_at`, `is_deleted`.

### المجموعة 2: Academic Core
4. `courses`: `id`, `university_id`, `faculty_id`, `code`, `name`, `name_ar`, `credit_hours`, `semester`, `academic_year`, `instructor_name`, `created_by`, `created_at`, `updated_at`, `server_updated_at`, `is_deleted`.
5. `enrollments`: `id`, `user_id`, `course_id`, `university_id`, `color_hex`, `status` (`active`|`completed`|`dropped`), `created_at`, `updated_at`, `server_updated_at`, `is_deleted`, UNIQUE(`user_id`, `course_id`).
6. `schedules`: `id`, `user_id`, `course_id`, `university_id`, `day_of_week` (`0..6`), `start_time` (`time`), `end_time` (`time`), `location`, `session_type` (`lecture`|`lab`|`section`|`online`), `field_timestamps` (`jsonb`), `created_at`, `updated_at`, `server_updated_at`, `is_deleted`.

### المجموعة 3: Tasks & Offline Sync
7. `assignments`: `id`, `user_id`, `course_id`, `university_id`, `title`, `description`, `due_at`, `priority` (`low`|`medium`|`high`|`urgent`), `weight_percent`, `estimated_minutes`, `field_timestamps` (`jsonb`), `created_at`, `updated_at`, `server_updated_at`, `is_deleted`.
8. `exams`: `id`, `user_id`, `course_id`, `university_id`, `title`, `exam_type` (`quiz`|`midterm`|`final`|`practical`), `exam_at`, `duration_minutes`, `location`, `seat_number`, `syllabus_notes`, `field_timestamps` (`jsonb`), `created_at`, `updated_at`, `server_updated_at`, `is_deleted`.
9. `task_status`: `id`, `user_id`, `task_kind` (`assignment`|`exam`), `task_id` (`uuid`), `status` (`todo`|`in_progress`|`completed`|`overdue`), `progress_percent` (`0..100`), `completed_at`, `updated_at`, `server_updated_at`, `is_deleted`, UNIQUE(`user_id`, `task_kind`, `task_id`).
10. `sync_idempotency_keys`: `idempotency_key` (`uuid` PK), `user_id`, `entity_type`, `entity_id`, `operation`, `applied_at`, `response_payload` (`jsonb`).

### المجموعة 4: AI & RAG (`pgvector`)
11. `ai_documents`: `id`, `user_id`, `university_id`, `course_id`, `study_group_id`, `title`, `storage_path`, `mime_type`, `file_size_bytes`, `page_count`, `status` (`pending`|`processing`|`ready`|`failed`), `error_message`, `visibility` (`private`|`group`|`course`), `created_at`, `updated_at`, `is_deleted`.
12. `ai_document_chunks`: `id`, `document_id` (FK CASCADE), `user_id`, `university_id`, `chunk_index`, `page_number`, `content`, `token_count`, `metadata` (`jsonb`), `embedding` (`vector(1536)`), `created_at` — مع فهرس `HNSW (embedding vector_cosine_ops)`.
13. `ai_sessions`: `id`, `user_id`, `university_id`, `course_id`, `document_id`, `session_type` (`tutor`|`summary`|`quiz`|`flashcards`|`study_plan`), `title`, `model_used`, `created_at`, `updated_at`, `is_deleted`.
14. `ai_messages`: `id`, `session_id` (FK CASCADE), `user_id`, `role` (`system`|`user`|`assistant`), `content`, `structured_payload` (`jsonb`), `citations` (`jsonb`), `prompt_tokens`, `completion_tokens`, `model_used`, `cost_usd` (`numeric(10,6)`), `created_at`.

### المجموعة 5: Resource Hub
15. `resource_categories`: `id`, `name`, `name_ar`, `slug` (unique), `icon`, `sort_order`.
16. `resources`: `id`, `uploader_id`, `university_id`, `faculty_id`, `course_id`, `category_id`, `title`, `description`, `storage_path`, `file_name`, `mime_type`, `file_size_bytes`, `download_count`, `avg_rating` (`numeric(3,2)`), `ratings_count`, `moderation_status` (`pending`|`approved`|`rejected`|`flagged`), `created_at`, `updated_at`, `server_updated_at`, `is_deleted`.
17. `resource_ratings`: `id`, `resource_id`, `user_id`, `rating` (`1..5`), `review`, `created_at`, `updated_at`, UNIQUE(`resource_id`, `user_id`).

### المجموعة 6: Study Groups & Realtime Chat
18. `study_groups`: `id`, `university_id`, `faculty_id`, `course_id`, `created_by`, `name`, `description`, `avatar_url`, `is_private`, `invite_code` (unique), `max_members`, `created_at`, `updated_at`, `is_deleted`.
19. `group_members`: `id`, `group_id`, `user_id`, `role` (`admin`|`moderator`|`member`), `joined_at`, `muted_until`, UNIQUE(`group_id`, `user_id`).
20. `conversations`: `id`, `university_id`, `conversation_type` (`group`|`direct`), `study_group_id` (unique nullable), `created_at`, `last_message_at`.
21. `conversation_participants`: `id`, `conversation_id`, `user_id`, `last_read_at`, `joined_at`, UNIQUE(`conversation_id`, `user_id`).
22. `messages`: `id`, `conversation_id`, `sender_id`, `content`, `message_type` (`text`|`file`|`image`|`system`), `attachment_path`, `reply_to_id`, `created_at`, `updated_at`, `is_deleted`.

### المجموعة 7: Campus Community (Social)
23. `posts`: `id`, `author_id`, `university_id`, `faculty_id`, `course_id`, `title`, `content`, `media_paths` (`text[]`), `tags` (`text[]`), `likes_count`, `comments_count`, `is_pinned`, `moderation_status`, `created_at`, `updated_at`, `server_updated_at`, `is_deleted`.
24. `comments`: `id`, `post_id`, `author_id`, `parent_comment_id`, `content`, `created_at`, `updated_at`, `is_deleted`.
25. `reactions`: `id`, `user_id`, `target_type` (`post`|`comment`), `target_id`, `reaction_kind` (`like`|`helpful`|`celebrate`|`insightful`), `created_at`, UNIQUE(`user_id`, `target_type`, `target_id`).
26. `events`: `id`, `university_id`, `faculty_id`, `created_by`, `title`, `description`, `location`, `starts_at`, `ends_at`, `cover_image_path`, `registration_url`, `is_official`, `created_at`, `updated_at`, `is_deleted`.
27. `announcements`: `id`, `university_id`, `faculty_id`, `author_id`, `title`, `body`, `priority` (`normal`|`important`|`urgent`), `expires_at`, `is_pinned`, `created_at`, `updated_at`, `is_deleted`.

### المجموعة 8: System, Quotas & Governance
28. `notifications`: `id`, `user_id`, `type`, `title`, `body`, `data` (`jsonb`), `is_read`, `read_at`, `created_at`.
29. `reports`: `id`, `reporter_id`, `university_id`, `target_type` (`post`|`comment`|`resource`|`message`|`user`), `target_id`, `reason`, `details`, `status` (`open`|`reviewing`|`resolved`|`dismissed`), `resolved_by`, `resolved_at`, `created_at`.
30. `audit_logs`: `id`, `actor_id`, `university_id`, `action`, `entity_type`, `entity_id`, `metadata` (`jsonb`), `ip_address`, `created_at`.
31. `usage_quotas`: `id`, `user_id`, `quota_date` (`date`), `ai_requests_count`, `ai_tokens_used`, `pdf_uploads_count`, `quizzes_generated`, `estimated_cost_usd` (`numeric(10,6)`), `updated_at`, UNIQUE(`user_id`, `quota_date`).

---

## 3. الدوال والمحفّزات الإلزامية (Required Functions & RPCs)

1. `handle_new_user()` (Trigger على `auth.users`): ينشئ `profiles` لأي بريد إلكتروني عادي، وإذا طابق نطاق البريد `universities.allowed_domains` يملأ `university_id` ويجعل `is_university_verified = true` و `verification_method = 'domain_auto'`.
2. `set_server_updated_at()`: يضبط `NEW.server_updated_at = now()` و `NEW.updated_at = COALESCE(NEW.updated_at, now())` عند كل إدخال أو تعديل.
3. `protect_profile_privileged_columns()`: يمنع المستخدم العادي من تعديل `role`, `plan_tier`, `is_university_verified`, `verification_method` في جدول `profiles`.
4. `match_ai_document_chunks(query_embedding vector(1536), target_document_ids uuid[], match_threshold float DEFAULT 0.3, match_count int DEFAULT 8)`: استرجاع دلالي يتحقق من صلاحية المستخدم على كل ملف قبل إرجاع النتائج.
5. `consume_ai_quota(p_user_id uuid, p_requests int, p_tokens int, p_pdf_uploads int, p_quizzes int, p_cost_usd numeric)`: تحديث ذري آمن لحصة المستخدم اليومية (مخصص لـ `service_role` من FastAPI).
6. `pull_academic_changes(p_since timestamptz)`: تعيد `jsonb` موحّد بالتغييرات منذ `p_since` لمزامنة Drift السريعة.

---

## 4. المهام المطلوبة بالترتيب (Checklist)

- [ ] إنشاء `supabase/migrations/20261202000100_extensions_and_types.sql`
- [ ] إنشاء `supabase/migrations/20261202000200_identity_and_academic_tables.sql`
- [ ] إنشاء `supabase/migrations/20261202000300_ai_rag_and_resources_tables.sql`
- [ ] إنشاء `supabase/migrations/20261202000400_community_social_and_system_tables.sql`
- [ ] إنشاء `supabase/migrations/20261202000500_functions_triggers_and_rpc.sql`
- [ ] إنشاء `supabase/migrations/20261202000600_rls_and_storage_policies.sql` (شامل الـ 4 Storage Buckets: `avatars`, `ai-documents`, `resources`, `community-media`)
- [ ] إنشاء `supabase/seed.sql`
- [ ] إنشاء `supabase/tests/rls_verification_tests.sql` وتشغيله للتحقق من نجاح جميع الاختبارات
- [ ] توثيق كل شيء بالتفصيل في `docs/DATABASE_SCHEMA.md` و `docs/RLS_POLICIES.md`

---

## 5. Prompt جاهز للنسخ والتشغيل لهذا النموذج

```text
أنت مهندس قواعد البيانات والأمان المسؤول عن المسار Track 01 في مشروع CampusLink v2.0.
اقرأ أولاً الملفات التالية بعناية:
1. PLAN.md
2. tasks/00_MASTER_ORCHESTRATION.md
3. tasks/01_TRACK_DATABASE_SUPABASE.md

مهمتك: تنفيذ جميع بنود القائمة في tasks/01_TRACK_DATABASE_SUPABASE.md بالكامل وبجودة إنتاجية عالية.
التزم بصرامة بملكية الملفات المحددة لك فقط (supabase/** و docs/DATABASE_SCHEMA.md و docs/RLS_POLICIES.md)، ولا تعدّل أي ملف خارجها.
تأكد من تفعيل RLS على جميع الـ 31 جدولاً ومنع أي Infinite Recursion عبر دوال SECURITY DEFINER، ومن دعم التسجيل بأي بريد عادي مع التوثيق الجامعي التلقائي الاختياري، واختبر جميع ملفات SQL آلياً قبل إنهاء مهمتك.
```
