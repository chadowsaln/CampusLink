import 'package:campuslink_academic/campuslink_academic.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'auth_controller.dart';

final Provider<AcademicStudent?> academicStudentProvider =
    Provider<AcademicStudent?>((ref) {
  final auth = ref.watch(authControllerProvider);
  final user = auth.user;
  if (user == null) {
    return null;
  }
  final profile = auth.profile ?? const <String, dynamic>{};
  return AcademicStudent(
    id: user.id,
    email: user.email ?? '',
    fullName: profile['full_name']?.toString() ??
        user.userMetadata?['full_name']?.toString() ??
        '',
    universityId: profile['university_id']?.toString(),
    facultyId: profile['faculty_id']?.toString(),
    academicYear: (profile['academic_year'] as num?)?.toInt(),
    preferredLocale: profile['preferred_locale']?.toString() ?? 'ar',
    isUniversityVerified:
        profile['is_university_verified'] == true,
    verificationMethod:
        profile['verification_method']?.toString() ?? 'none',
    planTier: profile['plan_tier']?.toString() ?? 'free',
  );
});
