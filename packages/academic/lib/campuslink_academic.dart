/// CampusLink academic module public API.
///
/// Feature packages depend only on this barrel file:
/// ```dart
/// import 'package:campuslink_academic/campuslink_academic.dart';
/// ```
library;

// Domain.
export 'src/domain/entities/academic_student.dart';
export 'src/domain/entities/assignment.dart';
export 'src/domain/entities/course.dart';
export 'src/domain/entities/exam.dart';
export 'src/domain/entities/institution.dart';
export 'src/domain/entities/schedule_slot.dart';
export 'src/domain/entities/task_status.dart';
export 'src/domain/repositories/academic_repository.dart';
export 'src/domain/usecases/build_tracked_tasks.dart';
export 'src/domain/usecases/calculate_progress.dart';
export 'src/domain/usecases/detect_schedule_conflicts.dart';
export 'src/domain/usecases/find_next_session.dart';

// Data.
export 'src/data/datasources/supabase_academic_remote_datasource.dart';
export 'src/data/repositories/drift_academic_repository.dart';
export 'src/data/sync/supabase_sync_transport.dart';

// Presentation.
export 'src/presentation/l10n/academic_strings.dart';
export 'src/presentation/models/agenda_entry.dart';
export 'src/presentation/providers/academic_providers.dart';
export 'src/presentation/screens/academic_assignments_screen.dart';
export 'src/presentation/screens/academic_courses_screen.dart';
export 'src/presentation/screens/academic_dashboard_screen.dart';
export 'src/presentation/screens/academic_exams_screen.dart';
export 'src/presentation/screens/academic_schedule_screen.dart';
export 'src/presentation/screens/assignment_editor_sheet.dart';
export 'src/presentation/screens/exam_editor_sheet.dart';
export 'src/presentation/screens/schedule_editor_sheet.dart';
export 'src/presentation/utils/academic_format.dart';
export 'src/presentation/widgets/academic_widgets.dart';
