# CampusLink v2.0 — Cloud Firestore Database Schema Reference (`DATABASE_SCHEMA.md`)

**Database Engine**: Google Cloud Firestore (Firebase Native Mode)  
**Vector Search**: Firestore Native Vector Search (`vector(1536)` + `COSINE` distance)  
**Total Collections**: 31 top-level collections across 8 functional groups  
**Configuration & Triggers**: [`firebase/`](../firebase/)

---

## 1. Core Architectural Guarantees

1. **Multi-Tenancy from Day One (`university_id`)**: Every shared institutional collection (`courses`, `resources`, `study_groups`, `conversations`, `posts`, `events`, `announcements`, `reports`) stores `university_id` and is strictly isolated by Firestore Security Rules and Firebase Auth Custom Claims (`role`, `university_id`, `plan_tier`).
2. **Open Email Signup + Optional Auto-Verification**: Any valid email (`gmail.com`, `outlook.com`, `icloud.com`, etc.) can register via Firebase Auth without domain blocking. The `onAuthUserCreated` Cloud Function queries active `universities` where `allowed_domains` contains the email domain; if matched, it sets `university_id`, `is_university_verified = true`, `verification_method = 'domain_auto'`, and syncs Custom Claims.
3. **Offline-First Delta Sync Contract**: All 9 syncable collections (`profiles`, `courses`, `enrollments`, `schedules`, `assignments`, `exams`, `task_status`, `resources`, `posts`) carry:
   - `id` (`string`, UUID v4 or Firebase UID for `profiles`)
   - `created_at` (`Timestamp` / ISO-8601 UTC)
   - `updated_at` (`Timestamp`, client edit time)
   - `server_updated_at` (`Timestamp`, enforced as `FieldValue.serverTimestamp()` via `request.resource.data.server_updated_at == request.time` in `firestore.rules`)
   - `is_deleted` (`boolean`, soft-delete tombstones for cross-device Drift sync)
   - `field_timestamps` (`map<string, string>` on `schedules`, `assignments`, `exams` for Field-level Last-Write-Wins conflict resolution)
   - `sync_idempotency_keys` prevents duplicate Outbox retries.
4. **Deterministic Composite Document IDs (Uniqueness + O(1) Rules)**:
   Firestore enforces uniqueness natively and enables `O(1)` `exists()`/`get()` checks in Security Rules via deterministic document IDs:
   - `profiles/{uid}`
   - `enrollments/{user_id}_{course_id}`
   - `task_status/{user_id}_{task_kind}_{task_id}`
   - `sync_idempotency_keys/{idempotency_key}`
   - `resource_ratings/{resource_id}_{user_id}`
   - `group_members/{group_id}_{user_id}`
   - `conversation_participants/{conversation_id}_{user_id}`
   - `reactions/{user_id}_{target_type}_{target_id}`
   - `usage_quotas/{user_id}_{YYYY-MM-DD}`
5. **Semantic Search (`vector(1536)`)**: `ai_document_chunks.embedding` stores Firestore's native `Vector` type (`1536` dimensions) backed by composite vector indexes in [`firebase/firestore.indexes.json`](../firebase/firestore.indexes.json) (`document_id + embedding`, `user_id + embedding`, `embedding`), queried with `DistanceMeasure.COSINE`.

---

## 2. Collection Relationships Overview

```mermaid
erDiagram
    universities ||--o{ faculties : scopes
    universities ||--o{ profiles : hosts
    faculties ||--o{ profiles : belongs_to
    universities ||--o{ courses : offers
    profiles ||--o{ enrollments : enrolls
    courses ||--o{ enrollments : has
    profiles ||--o{ schedules : plans
    profiles ||--o{ assignments : owns
    profiles ||--o{ exams : owns
    profiles ||--o{ task_status : tracks
    profiles ||--o{ sync_idempotency_keys : deduplicates

    profiles ||--o{ ai_documents : uploads
    ai_documents ||--o{ ai_document_chunks : indexed_as_vec1536
    profiles ||--o{ ai_sessions : starts
    ai_sessions ||--o{ ai_messages : contains
    profiles ||--o{ usage_quotas : metered_by

    resource_categories ||--o{ resources : classifies
    resources ||--o{ resource_ratings : rated_by

    universities ||--o{ study_groups : scopes
    study_groups ||--o{ group_members : has
    study_groups |o--|| conversations : backs
    conversations ||--o{ conversation_participants : has
    conversations ||--o{ messages : contains

    universities ||--o{ posts : isolates
    posts ||--o{ comments : has
    universities ||--o{ events : hosts
    universities ||--o{ announcements : publishes
```

---

## 3. Complete 31-Collection Catalog (8 Groups)

### Group 1: Identity & Multi-Tenancy
| # | Collection | Document ID | Key Fields |
| :---: | :--- | :--- | :--- |
| 1 | `universities` | `{university_id}` | `id`, `name`, `name_ar`, `slug`, `country_code`, `institution_type` (`university\|institute\|high_school`), `allowed_domains` (`string[]`), `logo_url`, `is_active`, `created_at`, `updated_at` |
| 2 | `faculties` | `{faculty_id}` | `id`, `university_id`, `name`, `name_ar`, `code`, `created_at`, `updated_at` |
| 3 | `profiles` | `{uid}` (Firebase Auth UID) | `id`, `university_id`, `faculty_id`, `email`, `full_name`, `username`, `avatar_url`, `academic_year` (1..12), `role` (`student\|moderator\|university_admin\|super_admin`), `plan_tier` (`free\|student_plus\|university_enterprise`), `is_university_verified`, `verification_method` (`none\|domain_auto\|student_id_manual\|admin_approved`), `preferred_locale` (`ar\|en`), `fcm_tokens` (`string[]`), sync fields |

### Group 2: Academic Core
| # | Collection | Document ID | Key Fields |
| :---: | :--- | :--- | :--- |
| 4 | `courses` | `{course_id}` | `id`, `university_id`, `faculty_id`, `code`, `name`, `name_ar`, `credit_hours`, `semester`, `academic_year`, `instructor_name`, `created_by`, sync fields |
| 5 | `enrollments` | `{user_id}_{course_id}` | `id`, `user_id`, `course_id`, `university_id`, `color_hex`, `status` (`active\|completed\|dropped`), sync fields |
| 6 | `schedules` | `{schedule_id}` | `id`, `user_id`, `course_id`, `university_id`, `day_of_week` (0..6), `start_time`, `end_time`, `location`, `session_type` (`lecture\|lab\|section\|online`), `field_timestamps`, sync fields |

### Group 3: Tasks & Offline Sync
| # | Collection | Document ID | Key Fields |
| :---: | :--- | :--- | :--- |
| 7 | `assignments` | `{assignment_id}` | `id`, `user_id`, `course_id`, `university_id`, `title`, `description`, `due_at`, `priority` (`low\|medium\|high\|urgent`), `weight_percent`, `estimated_minutes`, `field_timestamps`, sync fields |
| 8 | `exams` | `{exam_id}` | `id`, `user_id`, `course_id`, `university_id`, `title`, `exam_type` (`quiz\|midterm\|final\|practical`), `exam_at`, `duration_minutes`, `location`, `seat_number`, `syllabus_notes`, `field_timestamps`, sync fields |
| 9 | `task_status` | `{user_id}_{task_kind}_{task_id}` | `id`, `user_id`, `task_kind` (`assignment\|exam`), `task_id`, `status` (`todo\|in_progress\|completed\|overdue`), `progress_percent` (0..100), `completed_at`, `updated_at`, `server_updated_at`, `is_deleted` |
| 10 | `sync_idempotency_keys` | `{idempotency_key}` | `idempotency_key`, `user_id`, `entity_type`, `entity_id`, `operation`, `applied_at`, `response_payload` |

### Group 4: AI & RAG (Firestore Vector Search `1536`)
| # | Collection | Document ID | Key Fields |
| :---: | :--- | :--- | :--- |
| 11 | `ai_documents` | `{document_id}` | `id`, `user_id`, `university_id`, `course_id`, `study_group_id`, `title`, `storage_path`, `mime_type`, `file_size_bytes`, `page_count`, `status` (`pending\|processing\|ready\|failed`), `error_message`, `visibility` (`private\|group\|course`), `created_at`, `updated_at`, `is_deleted` |
| 12 | `ai_document_chunks` | `{document_id}_{chunk_index}` | `id`, `document_id`, `user_id`, `university_id`, `chunk_index`, `page_number`, `content`, `token_count`, `metadata`, **`embedding` (`Vector(1536)`)**, `created_at` |
| 13 | `ai_sessions` | `{session_id}` | `id`, `user_id`, `university_id`, `course_id`, `document_id`, `session_type` (`tutor\|summary\|quiz\|flashcards\|study_plan`), `title`, `model_used`, `created_at`, `updated_at`, `is_deleted` |
| 14 | `ai_messages` | `{message_id}` | `id`, `session_id`, `user_id`, `role` (`system\|user\|assistant`), `content`, `structured_payload`, `citations`, `prompt_tokens`, `completion_tokens`, `model_used`, `cost_usd`, `created_at` |

### Group 5: Resource Hub
| # | Collection | Document ID | Key Fields |
| :---: | :--- | :--- | :--- |
| 15 | `resource_categories` | `{category_id}` | `id`, `name`, `name_ar`, `slug`, `icon`, `sort_order` |
| 16 | `resources` | `{resource_id}` | `id`, `uploader_id`, `university_id`, `faculty_id`, `course_id`, `category_id`, `title`, `description`, `storage_path`, `file_name`, `mime_type`, `file_size_bytes`, `download_count`, `avg_rating`, `ratings_count`, `moderation_status` (`pending\|approved\|rejected\|flagged`), sync fields |
| 17 | `resource_ratings` | `{resource_id}_{user_id}` | `id`, `resource_id`, `user_id`, `rating` (1..5), `review`, `created_at`, `updated_at` |

### Group 6: Study Groups & Realtime Chat
| # | Collection | Document ID | Key Fields |
| :---: | :--- | :--- | :--- |
| 18 | `study_groups` | `{group_id}` | `id`, `university_id`, `faculty_id`, `course_id`, `created_by`, `name`, `description`, `avatar_url`, `is_private`, `invite_code`, `max_members`, `created_at`, `updated_at`, `is_deleted` |
| 19 | `group_members` | `{group_id}_{user_id}` | `id`, `group_id`, `user_id`, `role` (`admin\|moderator\|member`), `joined_at`, `muted_until` |
| 20 | `conversations` | `group_{group_id}` or `dm_{uidA}_{uidB}` | `id`, `university_id`, `conversation_type` (`group\|direct`), `study_group_id`, `created_at`, `last_message_at` |
| 21 | `conversation_participants` | `{conversation_id}_{user_id}` | `id`, `conversation_id`, `user_id`, `last_read_at`, `joined_at` |
| 22 | `messages` | `{message_id}` | `id`, `conversation_id`, `sender_id`, `content`, `message_type` (`text\|file\|image\|system`), `attachment_path`, `reply_to_id`, `created_at`, `updated_at`, `is_deleted` |

### Group 7: Campus Community (Social)
| # | Collection | Document ID | Key Fields |
| :---: | :--- | :--- | :--- |
| 23 | `posts` | `{post_id}` | `id`, `author_id`, `university_id`, `faculty_id`, `course_id`, `title`, `content`, `media_paths`, `tags`, `likes_count`, `comments_count`, `is_pinned`, `moderation_status`, sync fields |
| 24 | `comments` | `{comment_id}` | `id`, `post_id`, `author_id`, `parent_comment_id`, `content`, `created_at`, `updated_at`, `is_deleted` |
| 25 | `reactions` | `{user_id}_{target_type}_{target_id}` | `id`, `user_id`, `target_type` (`post\|comment`), `target_id`, `reaction_kind` (`like\|helpful\|celebrate\|insightful`), `created_at` |
| 26 | `events` | `{event_id}` | `id`, `university_id`, `faculty_id`, `created_by`, `title`, `description`, `location`, `starts_at`, `ends_at`, `cover_image_path`, `registration_url`, `is_official`, `created_at`, `updated_at`, `is_deleted` |
| 27 | `announcements` | `{announcement_id}` | `id`, `university_id`, `faculty_id`, `author_id`, `title`, `body`, `priority` (`normal\|important\|urgent`), `expires_at`, `is_pinned`, `created_at`, `updated_at`, `is_deleted` |

### Group 8: System, Quotas & Governance
| # | Collection | Document ID | Key Fields |
| :---: | :--- | :--- | :--- |
| 28 | `notifications` | `{notification_id}` | `id`, `user_id`, `type`, `title`, `body`, `data`, `is_read`, `read_at`, `created_at` |
| 29 | `reports` | `{report_id}` | `id`, `reporter_id`, `university_id`, `target_type` (`post\|comment\|resource\|message\|user`), `target_id`, `reason`, `details`, `status` (`open\|reviewing\|resolved\|dismissed`), `resolved_by`, `resolved_at`, `created_at` |
| 30 | `audit_logs` | `{log_id}` | `id`, `actor_id`, `university_id`, `action`, `entity_type`, `entity_id`, `metadata`, `ip_address`, `created_at` |
| 31 | `usage_quotas` | `{user_id}_{YYYY-MM-DD}` | `id`, `user_id`, `quota_date`, `ai_requests_count`, `ai_tokens_used`, `pdf_uploads_count`, `quizzes_generated`, `estimated_cost_usd`, `updated_at` |

---

## 4. Cloud Functions Triggers & Callable RPCs ([`firebase/functions/src/index.ts`](../firebase/functions/src/index.ts))

### Background Triggers
- **`onAuthUserCreated`**: Creates `profiles/{uid}` for any regular email, checks `universities.allowed_domains` for optional automatic `domain_auto` verification, and syncs Firebase Auth Custom Claims (`role`, `university_id`, `plan_tier`, `is_university_verified`).
- **`onProfileUpdated`**: Revokes `domain_auto` verification if a user switches `university_id` away from their email's verified institution, and keeps Firebase Auth Custom Claims synchronized.
- **`onResourceRatingWritten` / `onCommentWritten` / `onReactionWritten` / `onMessageCreated`**: Maintain denormalized `avg_rating`, `ratings_count`, `comments_count`, `likes_count`, and `last_message_at`.
- **`onStudyGroupCreated` / `onGroupMemberWritten`**: Provision group admin membership, `conversations/group_{groupId}`, and mirror `group_members` into `conversation_participants`.

### Callable Functions (RPCs)
1. **`pullAcademicChanges({ since })`**: Incremental Delta Sync pull returning `{ server_cursor, profiles, courses, enrollments, schedules, assignments, exams, task_status }` scoped strictly to `request.auth.uid`.
2. **`joinStudyGroupByInviteCode({ invite_code })`**: Validates same-university isolation and `max_members` before enrolling the student in a private study group.
3. **`incrementResourceDownloadCount({ resource_id })`**: Atomically increments `download_count` for approved same-university resources.
4. **`createDirectConversation({ other_user_id })`**: Atomically creates or reuses a deterministic `dm_{uidA}_{uidB}` conversation between peers in the same university.

---

## 5. Local Emulator & Seeding Commands

```bash
# 1. Start Firebase Local Emulator Suite (Auth, Firestore, Storage, Functions)
cd firebase && firebase emulators:start

# 2. Seed initial universities, faculties, resource categories, and courses
FIRESTORE_EMULATOR_HOST=127.0.0.1:8080 FIREBASE_PROJECT_ID=campuslink-dev \
  python3 firebase/seed/seed_firestore.py

# 3. Run automated Firestore & Storage Security Rules tests
cd firebase/tests && npm install && npm test
```
