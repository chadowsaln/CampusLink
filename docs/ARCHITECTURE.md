# CampusLink v2.0 — Architecture (`ARCHITECTURE.md`)

**Scope**: Flutter client foundation (Track 03) — `campuslink_core`, `campuslink_design_system`, `campuslink_local_storage` and the offline-first sync engine.  
**Related contracts**: [`PLAN.md`](../PLAN.md), [`tasks/00_MASTER_ORCHESTRATION.md`](../tasks/00_MASTER_ORCHESTRATION.md), [`docs/DATABASE_SCHEMA.md`](./DATABASE_SCHEMA.md), [`docs/RLS_POLICIES.md`](./RLS_POLICIES.md).

---

## 1. Architectural Principles

1. **Offline-first, local-first.** Drift (SQLite / WASM) is the *single source of truth* for the UI. Screens watch local queries; they never wait for the network to render.
2. **Write locally, sync later.** Every mutation is applied optimistically to Drift and appended to the Outbox in **one transaction**. The network is a background detail.
3. **No silent data loss.** Deletes are soft (`is_deleted`), retries reuse a stable `idempotency_key`, and conflicts are resolved per field instead of per row.
4. **Strict layer boundaries.** UI → domain → data. Feature packages (`academic`, `ai_tutor`, `resources`, `community`) may depend on the three foundation packages; they must not depend on each other.
5. **Failures are values.** No infrastructure exception crosses a layer boundary. Every fallible operation returns `Result<T>` carrying an `AppFailure`.
6. **One codebase, two directions, three sizes.** Arabic/English (RTL/LTR) and phone/tablet/desktop layouts are first-class from the design system up.

---

## 2. Repository & Package Graph

```text
campuslink/
├── pubspec.yaml                 # Dart pub workspace root (Track 03)
├── melos.yaml                   # scripts: analyze / test / format / generate
├── analysis_options.yaml        # strict-casts + strict-inference + strict-raw-types
├── packages/
│   ├── core/                    # campuslink_core
│   ├── design_system/           # campuslink_design_system
│   ├── local_storage/           # campuslink_local_storage
│   ├── academic/                # Track 04 (feature)
│   ├── ai_tutor/                # Track 05 (feature)
│   ├── resources/               # Track 06 (feature)
│   └── community/               # Track 06 (feature)
├── apps/campuslink_app/         # Track 04 composition root (GoRouter, ProviderScope)
├── backend/api/                 # Track 02 (FastAPI)
└── supabase/                    # Track 01 (PostgreSQL, RLS, RPC)
```

```mermaid
flowchart TD
    APP["apps/campuslink_app<br/>GoRouter · ProviderScope · Auth"]
    ACAD["academic"]
    AI["ai_tutor"]
    RES["resources"]
    COM["community"]

    CORE["campuslink_core<br/>Result · AppEnv · FastApiClient · connectivity"]
    DS["campuslink_design_system<br/>Theme · ResponsiveScaffold · Widgets"]
    LS["campuslink_local_storage<br/>Drift · Outbox · LWW · syncStateProvider"]

    APP --> ACAD & AI & RES & COM
    ACAD --> CORE & DS & LS
    AI --> CORE & DS & LS
    RES --> CORE & DS & LS
    COM --> CORE & DS & LS

    DS --> CORE
```

**Isolation rule:** feature packages never import each other. The composition root (`apps/campuslink_app`) is the only place that wires routes and providers across features.

---

## 3. `campuslink_core`

### 3.1 Result and failure model

```dart
sealed class Result<T> { ... }        // Ok<T> | Err<T>
Result.guard(() async => ...)         // converts throws into failures
```

```dart
sealed class AppFailure
├── NetworkFailure          // offline, timeout, 5xx, transport errors
├── AuthFailure             // 401 (re-auth), 403 (forbidden)
├── QuotaExceededFailure    // 429 + Retry-After, plan limits
├── ValidationFailure       // 400/404/409/422 + field errors
└── StorageFailure          // Drift / filesystem / unexpected local errors
```

Why: the UI can show precise, localized recovery actions (retry, sign in, upgrade plan, fix a form field) without parsing strings or leaking stack traces/secrets.

### 3.2 `AppEnv`

Resolves, in order:

1. Explicit constructor / `AppEnv.fromMap` (tests, `.env` loaders).
2. Compile-time `--dart-define` (`SUPABASE_URL`, `SUPABASE_ANON_KEY`, `FASTAPI_BASE_URL`, `APP_ENV`, `VERBOSE_LOGGING`).
3. Native process environment (no-op on web).

`AppEnv.fromEnvironment()` fails fast with the list of missing keys; `AppEnv.tryFromEnvironment()` returns `Result<AppEnv>`. `normalizedFastApiBaseUrl` guarantees exactly one `/api/v1` suffix. Only the **anon** key is shipped; service-role and AI keys stay in FastAPI.

### 3.3 `FastApiClient`

* Joins the configured base URL with every path (`/api/v1/...`).
* Adds `Authorization: Bearer <SUPABASE_ACCESS_TOKEN>` via an `AccessTokenProvider` callback (sync or async), so token refresh remains owned by the auth layer.
* Adds a fresh `X-Idempotency-Key: <UUID v4>` to every mutating request by default; callers can pass a stable key for Outbox replays.
* Decodes JSON, exposes `getJson` / `postJson` / `getBytes` (signed resource downloads).
* Maps non-2xx responses to the failure hierarchy, including FastAPI `422` field errors and `Retry-After`.

| HTTP / condition | Failure |
| :--- | :--- |
| 401 | `AuthFailure` (`requiresReauthentication = true`) |
| 403 | `AuthFailure` (`code = forbidden`) |
| 429 | `QuotaExceededFailure` (+ `retryAfter`) |
| 400/404/409/422 | `ValidationFailure` (+ `fieldErrors`) |
| 5xx | `NetworkFailure` (`code = server_error`) |
| timeout / `ClientException` / other transport | `NetworkFailure` |

### 3.4 Connectivity and sync status

* `connectivityStatusProvider` (`StreamProvider<ConnectivityStatus>`) emits the current status immediately, then platform changes. Tests override `connectivityServiceProvider` instead of touching platform channels.
* `SyncStatus` (`synced`, `syncing`, `offline`, `error`) is shared by core, design system and local storage so the badge and engine cannot drift apart.

---

## 4. `campuslink_design_system`

### 4.1 Theme

`CampusTheme.dark()` / `CampusTheme.light()` build a Material 3 theme from:

| Token | Value |
| :--- | :--- |
| Dark Navy surface | `#0B1020` (scaffold `#070B18`) |
| Electric Purple (primary) | `#7C3AED` |
| Royal Blue (secondary) | `#2563EB` |
| Success / Warning / Error / Info | `#10B981` / `#F59E0B` / `#EF4444` / `#38BDF8` |

Typography: Inter for English, Cairo for Arabic, with `fontFamilyFallback` chains that include `IBM Plex Sans Arabic`, `Noto Sans Arabic`, Roboto and `sans-serif`. Apps may register the font assets; missing assets degrade gracefully to the platform font.

Component themes cover cards, inputs, filled/outlined/text buttons, navigation bar/rail, snackbars, tooltips and dividers, so feature packages only compose widgets.

### 4.2 Responsive shell

| Width | Navigation | Content |
| :--- | :--- | :--- |
| `< 600px` | `NavigationBar` (bottom) | single pane |
| `600–1023px` | compact `NavigationRail` | single pane |
| `>= 1024px` | extended `NavigationRail` | multi-pane ready |

`ResponsiveScaffold` is direction-aware: in RTL the rail is placed on the right and the bottom bar mirrors automatically. It exposes stable keys (`campus-mobile-nav`, `campus-wide-nav`) for widget tests.

### 4.3 Shared widgets

`CampusCard`, `CampusButton` (primary/secondary/outline/ghost/danger + loading), `CampusTextField`, `CampusEmptyState`, `CampusLoadingSkeleton` (dependency-free shimmer, reduced-motion aware) and `SyncStatusBadge` (`synced` / `syncing` / `offline` / `error` + pending count/custom labels).

---

## 5. `campuslink_local_storage`

### 5.1 Drift database

`AppDatabase` opens:

* **Native** — `$name.sqlite` in the application documents directory, with `shareAcrossIsolates` for background work.
* **Web** — `WasmDatabase` using `web/sqlite3.wasm` and `web/drift_worker.js` (see §9).

Local tables mirror the cloud schema and use cloud-compatible column names (camelCase in Dart, snake_case in SQL):

| Group | Local tables |
| :--- | :--- |
| Identity | `LocalUniversities`, `LocalFaculties`, `LocalProfiles` |
| Academic | `LocalCourses`, `LocalEnrollments`, `LocalSchedules` |
| Tasks | `LocalAssignments`, `LocalExams`, `LocalTaskStatuses` |
| AI Tutor | `LocalAiSessions`, `LocalAiMessages` |
| Resources | `LocalDownloadedResources` |
| Community | `LocalCachedMessages`, `LocalPostDrafts` |
| Sync | `OutboxOperations`, `LocalSyncMetadata` |

Every syncable table stores `serverUpdatedAt`, `isDeleted`, and (for schedules/assignments/exams) `fieldTimestampsJson`. `OutboxOperations` adds `idempotencyKey` (unique), `retryCount`, `status`, `lastError`, `createdAt`, `lastAttemptAt`.

`AppDatabase` helpers: `pendingOutboxOperations`, `watchPendingOutboxCount`, `pendingOutboxCount`, `markOutboxAttempt`, `deleteOutboxOperation`, `read/writeMetadata`, `read/writeAcademicCursor`, `clearAllData`.

### 5.2 Outbox state machine

```mermaid
stateDiagram-v2
    [*] --> pending: enqueueMutation()
    pending --> pending: NetworkFailure (retryCount++ / backoff)
    pending --> pending: QuotaExceeded (retry later)
    pending --> failed: AuthFailure / ValidationFailure / StorageFailure
    pending --> [*]: push OK (row deleted)
    failed --> pending: manual retry (app decides)
```

* `enqueueMutation` wraps the local write **and** the Outbox insert in one `db.transaction`.
* `idempotencyKey` is generated once (UUID v4) and reused for every retry. Passing the same key twice returns the existing row.
* Backoff is `min(2^retryCount, 300s)`; `syncNow(force: true)` bypasses it for user-initiated retry ("Sync now").

### 5.3 Pull and Field-level LWW

```mermaid
sequenceDiagram
    participant UI
    participant Engine as OutboxSyncEngine
    participant Drift
    participant Supa as Supabase RPC
    UI->>Engine: syncNow()
    Engine->>Drift: pendingOutboxOperations()
    loop FIFO
        Engine->>Supa: push(idempotency_key, payload)
        alt success
            Engine->>Drift: delete outbox row
        else network error
            Engine->>Drift: retryCount++, lastAttemptAt, pending
            Engine-->>UI: SyncState(offline)
        end
    end
    Engine->>Drift: readAcademicCursor()
    Engine->>Supa: rpc pull_academic_changes(p_since = cursor)
    Supa-->>Engine: { profiles, courses, ... , server_cursor }
    Engine->>Drift: transaction: resolve LWW + upsert + write cursor
    Engine-->>UI: SyncState(synced, pending = 0)
```

`FieldLevelLwwResolver.resolve(local, remote)`:

1. Compare `field_timestamps[field]` on both sides → newer wins.
2. If only one side has a field timestamp → that side wins.
3. Otherwise fall back to `server_updated_at` (newer row wins).
4. Exact ties keep the **local** value by default (`preferRemoteOnTie: false`) so unsynced edits are never silently dropped.
5. Fields that exist only on the remote row (schema migrations) are adopted unconditionally.
6. `id` and `server_updated_at` always come from the server; `field_timestamps` is the per-field max union.
7. Soft-deleted rows (`is_deleted = true`) propagate like any other newer field.

### 5.4 Riverpod providers

| Provider | Type | Purpose |
| :--- | :--- | :--- |
| `syncEngineProvider` | `Provider<OutboxSyncEngine>` | Overridden by the app shell with a configured engine |
| `syncStateProvider` | `StreamProvider<SyncState>` | Live badge state + pending count |
| `syncStatusProvider` | `Provider<SyncStatus>` | Convenience for `SyncStatusBadge` |
| `pendingSyncCountProvider` | `Provider<int>` | Pending mutation count |

---

## 6. End-to-End Data Flow

```mermaid
flowchart LR
    UI["Screen (Riverpod)"] -->|watch local query| DRIFT[(Drift)]
    UI -->|intent| UC["Use case / repository"]
    UC -->|enqueueMutation + optimistic write| DRIFT
    DRIFT -->|Outbox row| ENGINE["OutboxSyncEngine"]
    ENGINE -->|push idempotent| SUPA[("Supabase<br/>sync_idempotency_keys")]
    SUPA -->|pull_academic_changes| ENGINE
    ENGINE -->|LWW merge| DRIFT
    UC -->|AI / resources| API["FastAPI /api/v1"]
    API -->|JSON| UI
```

* Academic reads/writes **never** hit the network directly.
* AI calls go through `FastApiClient` (JWT + idempotency + quota mapping) and cache their results in Drift for offline review.
* Resources download bytes via `getBytes` and register a `LocalDownloadedResources` row; the file is opened from disk offline.

---

## 7. Authentication Flow

1. Supabase Auth issues a JWT (any email, optional university-domain verification).
2. The auth repository stores the session securely and exposes `AccessTokenProvider`.
3. `FastApiClient` attaches `Authorization: Bearer <token>` automatically.
4. FastAPI validates the JWT locally, extracts `user_id`/role and enforces quotas (`429` → `QuotaExceededFailure`).
5. On `401` (`AuthFailure.requiresReauthentication`), the app shell refreshes the session or routes to sign-in; the Outbox remains intact and resumes later.

---

## 8. Testing Strategy

| Layer | Tests |
| :--- | :--- |
| `campuslink_core` | `Result` algebra, `AppEnv` normalization, `FastApiClient` headers/error mapping via `MockClient`, connectivity mapping |
| `campuslink_design_system` | Theme tokens, RTL/LTR direction, responsive breakpoints, navigation switching, component behaviour, reduced-motion skeleton |
| `campuslink_local_storage` | LWW field/record/tie/tombstone cases, atomic enqueue + rollback, duplicate-key dedupe, offline retry with the same key, backoff, pull apply + cursor persistence, database helpers |

Run:

```bash
melos run analyze
melos run test
# or, per package:
cd packages/core && flutter test
cd packages/design_system && flutter test
cd packages/local_storage && flutter test
```

Drift tests use `AppDatabase(NativeDatabase.memory())`, so they require no emulator and no network.

---

## 9. Operational Setup

### Environment

```bash
flutter run \
  --dart-define=SUPABASE_URL=https://<project>.supabase.co \
  --dart-define=SUPABASE_ANON_KEY=<anon-key> \
  --dart-define=FASTAPI_BASE_URL=https://api.campuslink.app/api/v1
```

### Web (Drift WASM)

Place these files in `apps/campuslink_app/web/` before building for web:

* `sqlite3.wasm` — from the `sqlite3` package release.
* `drift_worker.js` — from the `drift` package release.

See <https://drift.simonbinder.eu/web/#prerequisites>. Without them, `AppDatabase.defaults()` cannot open on web.

### Code generation

`app_database.g.dart` is generated by `drift_dev` and committed for reproducible builds:

```bash
cd packages/local_storage
dart run build_runner build
# or
melos run generate
```

Do not edit `*.g.dart` by hand.

---

## 10. Extending the Foundation (Tracks 04/05/06)

### Adding a feature package

1. Create `packages/<feature>/pubspec.yaml` with `resolution: workspace` and path dependencies on `campuslink_core`, `campuslink_design_system`, `campuslink_local_storage`.
2. Add the path to the root `pubspec.yaml` `workspace:` list.
3. Add the path to `melos.yaml` `packages:`.
4. Include the shared analyzer config: `include: ../../analysis_options.yaml`.

### Adding a syncable entity

1. Add a Drift table (with `serverUpdatedAt`, `isDeleted`, and optional `fieldTimestampsJson`).
2. Regenerate with `build_runner`.
3. Add a `SyncEntityAdapter` (normalize snake_case remote rows to the local camelCase JSON shape).
4. Register the adapter in the engine's `adapters` map under the same key the RPC returns.
5. Extend `pull_academic_changes` (Track 01) or add a new RPC and a second pull profile.

### Production sync transport

Track 04 implements `SyncTransport`:

* `pushOperation` — upsert the entity then insert into `sync_idempotency_keys` (`ON CONFLICT DO NOTHING`), returning the stored response. This makes "server applied but response lost" retries safe.
* `pullChanges` — `supabase.rpc('pull_academic_changes', params: {'p_since': since?.toIso8601String() ?? '1970-01-01T00:00:00Z'})`, then `SyncPullResponse.fromJson(...)`.

Wire it in the composition root:

```dart
final engine = OutboxSyncEngine(
  database: db,
  transport: SupabaseSyncTransport(client),
  adapters: buildAcademicSyncAdapters(db),
  isOnline: () async =>
      (await connectivity.check()).isOnline,
);

ProviderScope(
  overrides: [syncEngineProvider.overrideWithValue(engine)],
  child: const CampusLinkApp(),
);
```

Trigger `syncNow()`:

* after a successful local mutation (debounced),
* when `connectivityStatusProvider` transitions to online,
* on app resume,
* when the user taps the `SyncStatusBadge`.

---

## 11. Non-Goals / Ownership Boundaries

Track 03 does **not** own:

* `apps/**` (Track 04), `packages/academic/**` (Track 04), `packages/ai_tutor/**` (Track 05), `packages/resources/**`, `packages/community/**` (Track 06).
* `backend/**` (Track 02), `supabase/**` (Track 01), `.github/workflows/**` (Track 07).

It publishes the contracts those tracks consume. Any change to an exported signature in §3–§5 must be coordinated through the orchestrator to avoid breaking parallel work.
