# CampusLink v2.0 — Firebase Security Rules & Storage Policies (`RLS_POLICIES.md`)

**Policy Scope**: 31/31 Cloud Firestore collections (`100% Rule Coverage` + default deny) + 4 Firebase Cloud Storage namespaces  
**Firestore Rules**: [`firebase/firestore.rules`](../firebase/firestore.rules)  
**Storage Rules**: [`firebase/storage.rules`](../firebase/storage.rules)  
**Automated Verification**: [`firebase/tests/security_rules.test.mjs`](../firebase/tests/security_rules.test.mjs)

---

## 1. Security Architecture & O(1) Zero-Recursion Lookups

Cloud Firestore Security Rules enforce tenant isolation (`university_id`), personal academic privacy, and anti-spoofing guarantees directly at the edge before any document read or write executes:

- **Firebase Auth Custom Claims First**: `onAuthUserCreated` and `onProfileUpdated` Cloud Functions mirror `{ role, university_id, plan_tier, is_university_verified }` onto the Firebase Auth ID token (`request.auth.token`), avoiding unnecessary `get()` calls on most requests while falling back cleanly to `get(/databases/$(database)/documents/profiles/$(uid()))` right after onboarding.
- **Deterministic Composite Document IDs**: Membership and uniqueness checks (`enrollments/{uid}_{courseId}`, `group_members/{groupId}_{uid}`, `conversation_participants/{convId}_{uid}`, `resource_ratings/{resId}_{uid}`, `reactions/{uid}_{type}_{id}`, `usage_quotas/{uid}_{date}`) execute via direct `O(1)` `exists()` / `get()` path lookups with zero query fan-out and zero circular dependencies.
- **Delta Sync Anti-Spoofing**: All 9 syncable collections require `request.resource.data.server_updated_at == request.time`, forcing clients to use `FieldValue.serverTimestamp()` and preventing forged sync cursors.
- **Admin SDK Exclusivity**: Server-critical writes (`ai_document_chunks`, `usage_quotas`, `audit_logs`, `notifications` creation) are hard-denied (`allow write: if false`) for all client SDKs and performed exclusively via the Firebase Admin SDK (FastAPI backend & Cloud Functions).

---

## 2. Role Hierarchy & Defense-in-Depth

| Role / Context | Scope | Key Restrictions |
| :--- | :--- | :--- |
| Unauthenticated (`request.auth == null`) | Public onboarding reference data only | Read-only on active `universities`, `faculties`, `resource_categories`, and `avatars/*`. Zero access to any student data. |
| `student` | Own private data + own `university_id` shared data | Cannot modify `role`, `plan_tier`, `is_university_verified`, `verification_method`, `ai_documents.status`, `ai_document_chunks`, `usage_quotas`, `notifications` (create), or `audit_logs`. |
| `moderator` | Student permissions + moderation in own `university_id` | Can moderate `resources`, `posts`, `comments`, `reports`, publish `announcements`, and create official `events` strictly inside own `university_id`. |
| `university_admin` | Moderator permissions + institution admin in own `university_id` | Can manage `faculties`, `courses`, `study_groups`, and read `audit_logs` strictly for own `university_id`. |
| `super_admin` | Cross-tenant platform administration | Can manage `universities`, `resource_categories`, and inspect cross-tenant collections for governance/support. |
| Firebase Admin SDK (FastAPI / ARQ / Cloud Functions) | Server-side privileged operations | Bypasses Security Rules; exclusively executes atomic `usage_quotas` transactions, `ai_document_chunks` vector writes, `notifications` + FCM delivery, `audit_logs` appends, and `ai_documents` status transitions. Never shipped in Flutter clients. |

---

## 3. Complete 31-Collection Permission Matrix

| # | Collection | Unauth | `read` (`authenticated`) | `create` (`authenticated`) | `update` (`authenticated`) | `delete` (`authenticated`) |
| :---: | :--- | :--- | :--- | :--- | :--- | :--- |
| 1 | `universities` | Active only | Active or `super_admin` | `super_admin` | `super_admin` | `super_admin` |
| 2 | `faculties` | Active uni only | Active uni or `super_admin` | `uni_admin` (own uni) | `uni_admin` (own uni) | `uni_admin` (own uni) |
| 3 | `profiles` | None | Own doc, same uni (`!is_deleted`), or `super_admin` | Own doc (`student/free/unverified` + `serverTimestamp`) | Own doc (privileged fields blocked + `serverTimestamp`) or `super_admin` | `super_admin` |
| 4 | `courses` | None | Same uni, creator, or `super_admin` | Same uni (`created_by == uid`) or `uni_admin` | Creator or `uni_admin` | `uni_admin` |
| 5 | `enrollments` | None | Own (`user_id == uid`) or `super_admin` | Own (`{uid}_{courseId}` + same uni) | Own + same uni | Own |
| 6 | `schedules` | None | Own (`user_id == uid`) or `super_admin` | Own + same uni (`day_of_week 0..6`) | Own + same uni | Own |
| 7 | `assignments` | None | Own (`user_id == uid`) or `super_admin` | Own + same uni | Own + same uni | Own |
| 8 | `exams` | None | Own (`user_id == uid`) or `super_admin` | Own + same uni | Own + same uni | Own |
| 9 | `task_status` | None | Own (`user_id == uid`) or `super_admin` | Own (`{uid}_{kind}_{id}`, `0..100`) | Own (`0..100`) | Own |
| 10 | `sync_idempotency_keys` | None | Own (`user_id == uid`) | Own (`id == idempotency_key`) | Denied (immutable) | Denied (immutable) |
| 11 | `ai_documents` | None | Owner, `canAccessAiDocument`, or `super_admin` | Own (`status == 'pending'`, same uni & group member if set) | Owner (cannot alter `status`, `page_count`, `error_message`) | Owner |
| 12 | `ai_document_chunks` | None | `canAccessAiDocument` or `super_admin` | **Admin SDK only** | **Admin SDK only** | **Admin SDK only** |
| 13 | `ai_sessions` | None | Own (`user_id == uid`) or `super_admin` | Own (must have access to `document_id` if set) | Own | Own |
| 14 | `ai_messages` | None | Own (`user_id == uid`) or `super_admin` | Own + owns `ai_sessions/{session_id}` | Denied | Own |
| 15 | `resource_categories` | All | All | `super_admin` | `super_admin` | `super_admin` |
| 16 | `resources` | None | Same uni (`approved` / uploader / mod) or `super_admin` | Own + same uni | Uploader or uni mod/admin | Uploader or uni mod/admin |
| 17 | `resource_ratings` | None | `canAccessResource` | Own (`{resId}_{uid}`, `1..5`) + accessible | Own (`1..5`) + accessible | Own |
| 18 | `study_groups` | None | Same uni (`!is_private`, creator, member, or mod) or `super_admin` | Own + same uni | Group admin/mod or uni mod/admin | Group admin or `uni_admin` |
| 19 | `group_members` | None | Self, fellow members, or uni mod | Self-join public group (`member`), or group admin/mod | Group admin (roles) / mod (mute) | Self (leave) or group admin/mod |
| 20 | `conversations` | None | Participants or `super_admin` | Direct conv in same uni (recommended via `createDirectConversation`) | Participants | Denied |
| 21 | `conversation_participants` | None | Self, fellow participants, or `super_admin` | Same-uni participant (`{convId}_{uid}`) | Self (`last_read_at`) | Self |
| 22 | `messages` | None | Participants or `super_admin` | Participant + not muted (`muted_until <= request.time`) | Sender or group/uni mod | Sender or group/uni mod |
| 23 | `posts` | None | Same uni (`approved` / author / mod) or `super_admin` | Own + same uni (`is_pinned != true` unless mod) | Author or uni mod/admin | Author or uni mod/admin |
| 24 | `comments` | None | `canAccessPost` | Own + `canAccessPost` | Author or post uni mod | Author or post uni mod |
| 25 | `reactions` | None | Accessible post/comment | Own (`{uid}_{type}_{id}`) + accessible | Own | Own |
| 26 | `events` | None | Same uni (`!is_deleted`) or `super_admin` | Own + same uni (`is_official != true` unless mod) | Creator or uni mod/admin | Creator or uni mod/admin |
| 27 | `announcements` | None | Same uni (`!is_deleted`) or `super_admin` | **Uni mod/admin only** | **Uni mod/admin only** | **Uni mod/admin only** |
| 28 | `notifications` | None | Own (`user_id == uid`) | **Admin SDK only** | Own (`is_read` & `read_at` only) | Own |
| 29 | `reports` | None | Reporter or uni mod/admin | Own + same uni (`status == 'open'`, unresolved) | **Uni mod/admin only** | Denied |
| 30 | `audit_logs` | None | `uni_admin` (own uni) or `super_admin` | **Admin SDK only** | **Denied** | **Denied** |
| 31 | `usage_quotas` | None | Own (`user_id == uid`) or `super_admin` | **Admin SDK only** | **Admin SDK only** | **Admin SDK only** |

---

## 4. Firebase Cloud Storage Security Rules ([`firebase/storage.rules`](../firebase/storage.rules))

| Path Namespace | Visibility | Max Size | Allowed Content Types | Access Control Summary |
| :--- | :--- | :---: | :--- | :--- |
| `avatars/{userId}/{fileName}` | Public read | 2 MB | `image/jpeg`, `image/png`, `image/webp` | Public `read`; owner-only `write` when `request.auth.uid == userId`. |
| `ai-documents/{userId}/{documentId}/{fileName}` | Strictly private | 150 MB | `application/pdf` | Owner-only `read` and `write`. FastAPI & ARQ Worker read via Firebase Admin SDK after verifying `ai_documents.user_id == uid`. |
| `resources/{universityId}/{uploaderId}/{resourceId}/{fileName}` | University-isolated | 50 MB | PDF, DOCX, PPTX, JPEG, PNG, WEBP | Same-university `read` (checked via custom claim or cross-service `firestore.get`); uploader `create`/`update`; uploader or uni mod `delete`. |
| `community-media/{universityId}/{userId}/{fileName}` | University-isolated | 15 MB | JPEG, PNG, WEBP, GIF, PDF | Same-university `read`; owner `create`/`update`; owner or uni mod `delete`. |
