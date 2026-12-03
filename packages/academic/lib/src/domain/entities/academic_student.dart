import 'package:meta/meta.dart';

/// The signed-in student's academic identity as the module needs it.
///
/// The app shell owns authentication and profile persistence; it maps the
/// `profiles` row (and the Supabase user) into this compact value object so the
/// academic package stays independent from the auth implementation.
@immutable
class AcademicStudent {
  const AcademicStudent({
    required this.id,
    required this.email,
    this.fullName = '',
    this.universityId,
    this.facultyId,
    this.academicYear,
    this.preferredLocale = 'ar',
    this.isUniversityVerified = false,
    this.verificationMethod = 'none',
    this.planTier = 'free',
  });

  final String id;
  final String email;
  final String fullName;
  final String? universityId;
  final String? facultyId;

  /// 1..12, matching `profiles.academic_year`.
  final int? academicYear;

  /// `ar` or `en`.
  final String preferredLocale;

  final bool isUniversityVerified;
  final String verificationMethod;
  final String planTier;

  bool get isArabic => preferredLocale == 'ar';

  bool get needsOnboarding => universityId == null;
}
