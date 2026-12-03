import 'package:drift/drift.dart';

// ---------------------------------------------------------------------------
// Identity & multi-tenancy caches (read-mostly, populated by pull/onboarding).
// ---------------------------------------------------------------------------

@TableIndex(name: 'local_universities_slug', columns: {#slug}, unique: true)
class LocalUniversities extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  TextColumn get nameAr => text()();
  TextColumn get slug => text()();
  TextColumn get countryCode => text().withDefault(const Constant('EG'))();
  TextColumn get institutionType =>
      text().withDefault(const Constant('university'))();
  TextColumn get allowedDomainsJson =>
      text().withDefault(const Constant('[]'))();
  TextColumn get logoUrl => text().nullable()();
  BoolColumn get isActive => boolean().withDefault(const Constant(true))();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column<Object>> get primaryKey => <Column<Object>>{id};
}

@TableIndex(name: 'local_faculties_university', columns: {#universityId})
class LocalFaculties extends Table {
  TextColumn get id => text()();
  TextColumn get universityId => text()();
  TextColumn get name => text()();
  TextColumn get nameAr => text()();
  TextColumn get code => text()();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column<Object>> get primaryKey => <Column<Object>>{id};
}

@TableIndex(name: 'local_profiles_university', columns: {#universityId})
class LocalProfiles extends Table {
  TextColumn get id => text()();
  TextColumn get universityId => text().nullable()();
  TextColumn get facultyId => text().nullable()();
  TextColumn get email => text()();
  TextColumn get fullName => text().withDefault(const Constant(''))();
  TextColumn get username => text().nullable()();
  TextColumn get avatarUrl => text().nullable()();
  IntColumn get academicYear => integer().nullable()();
  TextColumn get role => text().withDefault(const Constant('student'))();
  TextColumn get planTier => text().withDefault(const Constant('free'))();
  BoolColumn get isUniversityVerified =>
      boolean().withDefault(const Constant(false))();
  TextColumn get verificationMethod =>
      text().withDefault(const Constant('none'))();
  TextColumn get preferredLocale => text().withDefault(const Constant('ar'))();
  TextColumn get fcmTokensJson => text().withDefault(const Constant('[]'))();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();
  DateTimeColumn get serverUpdatedAt => dateTime().nullable()();
  BoolColumn get isDeleted => boolean().withDefault(const Constant(false))();

  @override
  Set<Column<Object>> get primaryKey => <Column<Object>>{id};
}

// ---------------------------------------------------------------------------
// Academic core (mirrors the 7 tables returned by pull_academic_changes).
// ---------------------------------------------------------------------------

@TableIndex(name: 'local_courses_faculty', columns: {#facultyId})
class LocalCourses extends Table {
  TextColumn get id => text()();
  TextColumn get universityId => text()();
  TextColumn get facultyId => text().nullable()();
  TextColumn get code => text()();
  TextColumn get name => text()();
  TextColumn get nameAr => text().nullable()();
  RealColumn get creditHours => real().withDefault(const Constant(3))();
  TextColumn get semester => text().nullable()();
  TextColumn get academicYear => text().nullable()();
  TextColumn get instructorName => text().nullable()();
  TextColumn get createdBy => text().nullable()();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();
  DateTimeColumn get serverUpdatedAt => dateTime().nullable()();
  BoolColumn get isDeleted => boolean().withDefault(const Constant(false))();

  @override
  Set<Column<Object>> get primaryKey => <Column<Object>>{id};
}

@TableIndex(name: 'local_enrollments_user', columns: {#userId})
class LocalEnrollments extends Table {
  TextColumn get id => text()();
  TextColumn get userId => text()();
  TextColumn get courseId => text()();
  TextColumn get universityId => text()();
  TextColumn get colorHex => text().withDefault(const Constant('#7C3AED'))();
  TextColumn get status => text().withDefault(const Constant('active'))();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();
  DateTimeColumn get serverUpdatedAt => dateTime().nullable()();
  BoolColumn get isDeleted => boolean().withDefault(const Constant(false))();

  @override
  Set<Column<Object>> get primaryKey => <Column<Object>>{id};
}

@TableIndex(name: 'local_schedules_user_day', columns: {#userId, #dayOfWeek})
class LocalSchedules extends Table {
  TextColumn get id => text()();
  TextColumn get userId => text()();
  TextColumn get courseId => text()();
  TextColumn get universityId => text()();
  IntColumn get dayOfWeek => integer()();
  TextColumn get startTime => text()();
  TextColumn get endTime => text()();
  TextColumn get location => text().nullable()();
  TextColumn get sessionType => text().withDefault(const Constant('lecture'))();
  TextColumn get fieldTimestampsJson =>
      text().withDefault(const Constant('{}'))();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();
  DateTimeColumn get serverUpdatedAt => dateTime().nullable()();
  BoolColumn get isDeleted => boolean().withDefault(const Constant(false))();

  @override
  Set<Column<Object>> get primaryKey => <Column<Object>>{id};
}

@TableIndex(name: 'local_assignments_user_due', columns: {#userId, #dueAt})
class LocalAssignments extends Table {
  TextColumn get id => text()();
  TextColumn get userId => text()();
  TextColumn get courseId => text().nullable()();
  TextColumn get universityId => text()();
  TextColumn get title => text()();
  TextColumn get description => text().nullable()();
  DateTimeColumn get dueAt => dateTime()();
  TextColumn get priority => text().withDefault(const Constant('medium'))();
  RealColumn get weightPercent => real().nullable()();
  IntColumn get estimatedMinutes => integer().nullable()();
  TextColumn get fieldTimestampsJson =>
      text().withDefault(const Constant('{}'))();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();
  DateTimeColumn get serverUpdatedAt => dateTime().nullable()();
  BoolColumn get isDeleted => boolean().withDefault(const Constant(false))();

  @override
  Set<Column<Object>> get primaryKey => <Column<Object>>{id};
}

@TableIndex(name: 'local_exams_user_at', columns: {#userId, #examAt})
class LocalExams extends Table {
  TextColumn get id => text()();
  TextColumn get userId => text()();
  TextColumn get courseId => text().nullable()();
  TextColumn get universityId => text()();
  TextColumn get title => text()();
  TextColumn get examType => text().withDefault(const Constant('midterm'))();
  DateTimeColumn get examAt => dateTime()();
  IntColumn get durationMinutes => integer().withDefault(const Constant(60))();
  TextColumn get location => text().nullable()();
  TextColumn get seatNumber => text().nullable()();
  TextColumn get syllabusNotes => text().nullable()();
  TextColumn get fieldTimestampsJson =>
      text().withDefault(const Constant('{}'))();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();
  DateTimeColumn get serverUpdatedAt => dateTime().nullable()();
  BoolColumn get isDeleted => boolean().withDefault(const Constant(false))();

  @override
  Set<Column<Object>> get primaryKey => <Column<Object>>{id};
}

@TableIndex(name: 'local_task_status_user', columns: {#userId, #status})
@DataClassName('LocalTaskStatus')
class LocalTaskStatuses extends Table {
  TextColumn get id => text()();
  TextColumn get userId => text()();
  TextColumn get taskKind => text()();
  TextColumn get taskId => text()();
  TextColumn get status => text().withDefault(const Constant('todo'))();
  IntColumn get progressPercent => integer().withDefault(const Constant(0))();
  DateTimeColumn get completedAt => dateTime().nullable()();
  DateTimeColumn get updatedAt => dateTime()();
  DateTimeColumn get serverUpdatedAt => dateTime().nullable()();
  BoolColumn get isDeleted => boolean().withDefault(const Constant(false))();

  @override
  Set<Column<Object>> get primaryKey => <Column<Object>>{id};
}

// ---------------------------------------------------------------------------
// AI Tutor caches (offline review of sessions, messages, summaries, quizzes).
// ---------------------------------------------------------------------------

@TableIndex(name: 'local_ai_sessions_user', columns: {#userId})
class LocalAiSessions extends Table {
  TextColumn get id => text()();
  TextColumn get userId => text()();
  TextColumn get universityId => text().nullable()();
  TextColumn get courseId => text().nullable()();
  TextColumn get documentId => text().nullable()();
  TextColumn get sessionType => text().withDefault(const Constant('tutor'))();
  TextColumn get title => text().withDefault(const Constant('New Session'))();
  TextColumn get modelUsed => text().nullable()();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();
  BoolColumn get isDeleted => boolean().withDefault(const Constant(false))();

  @override
  Set<Column<Object>> get primaryKey => <Column<Object>>{id};
}

@TableIndex(
  name: 'local_ai_messages_session',
  columns: {#sessionId, #createdAt},
)
class LocalAiMessages extends Table {
  TextColumn get id => text()();
  TextColumn get sessionId => text()();
  TextColumn get userId => text()();
  TextColumn get role => text()();
  TextColumn get content => text()();
  TextColumn get structuredPayloadJson => text().nullable()();
  TextColumn get citationsJson => text().withDefault(const Constant('[]'))();
  IntColumn get promptTokens => integer().withDefault(const Constant(0))();
  IntColumn get completionTokens => integer().withDefault(const Constant(0))();
  TextColumn get modelUsed => text().nullable()();
  RealColumn get costUsd => real().withDefault(const Constant(0))();
  DateTimeColumn get createdAt => dateTime()();

  @override
  Set<Column<Object>> get primaryKey => <Column<Object>>{id};
}

// ---------------------------------------------------------------------------
// Resource Hub downloads, community cache and offline drafts.
// ---------------------------------------------------------------------------

class LocalDownloadedResources extends Table {
  TextColumn get id => text()();
  TextColumn get resourceId => text()();
  TextColumn get universityId => text().nullable()();
  TextColumn get courseId => text().nullable()();
  TextColumn get title => text()();
  TextColumn get fileName => text()();
  TextColumn get mimeType => text()();
  TextColumn get localPath => text()();
  IntColumn get fileSizeBytes => integer().withDefault(const Constant(0))();
  DateTimeColumn get downloadedAt => dateTime()();

  @override
  Set<Column<Object>> get primaryKey => <Column<Object>>{id};
}

@TableIndex(
  name: 'local_cached_messages_conversation',
  columns: {#conversationId, #createdAt},
)
class LocalCachedMessages extends Table {
  TextColumn get id => text()();
  TextColumn get conversationId => text()();
  TextColumn get senderId => text()();
  TextColumn get senderName => text().nullable()();
  TextColumn get content => text()();
  TextColumn get messageType => text().withDefault(const Constant('text'))();
  TextColumn get attachmentPath => text().nullable()();
  TextColumn get replyToId => text().nullable()();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime().nullable()();
  BoolColumn get isDeleted => boolean().withDefault(const Constant(false))();
  DateTimeColumn get cachedAt => dateTime()();

  @override
  Set<Column<Object>> get primaryKey => <Column<Object>>{id};
}

class LocalPostDrafts extends Table {
  TextColumn get id => text()();
  TextColumn get universityId => text()();
  TextColumn get authorId => text()();
  TextColumn get content => text()();
  TextColumn get attachmentUrlsJson =>
      text().withDefault(const Constant('[]'))();
  BoolColumn get isAnonymous => boolean().withDefault(const Constant(false))();
  BoolColumn get isDeleted => boolean().withDefault(const Constant(false))();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column<Object>> get primaryKey => <Column<Object>>{id};
}

// ---------------------------------------------------------------------------
// Sync infrastructure.
// ---------------------------------------------------------------------------

@TableIndex(
  name: 'outbox_idempotency_key_unique',
  columns: {#idempotencyKey},
  unique: true,
)
@TableIndex(name: 'outbox_status_created', columns: {#status, #createdAt})
class OutboxOperations extends Table {
  TextColumn get id => text()();
  TextColumn get idempotencyKey => text()();
  TextColumn get entityType => text()();
  TextColumn get entityId => text()();
  TextColumn get operation => text()();
  TextColumn get payloadJson => text()();
  TextColumn get fieldTimestampsJson => text().nullable()();
  IntColumn get retryCount => integer().withDefault(const Constant(0))();
  TextColumn get status => text().withDefault(const Constant('pending'))();
  TextColumn get lastError => text().nullable()();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get lastAttemptAt => dateTime().nullable()();

  @override
  Set<Column<Object>> get primaryKey => <Column<Object>>{id};
}

@TableIndex(name: 'local_sync_metadata_key', columns: {#key}, unique: true)
class LocalSyncMetadata extends Table {
  TextColumn get key => text()();
  TextColumn get value => text()();
  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column<Object>> get primaryKey => <Column<Object>>{key};
}
