import 'package:meta/meta.dart';

/// Enrollment lifecycle mirrors the PostgreSQL `enrollment_status` enum.
enum EnrollmentStatus {
  active('active'),
  completed('completed'),
  dropped('dropped');

  const EnrollmentStatus(this.wireName);

  final String wireName;

  static EnrollmentStatus fromWire(String? value) {
    return EnrollmentStatus.values.firstWhere(
      (status) => status.wireName == value,
      orElse: () => EnrollmentStatus.active,
    );
  }
}

/// A course offered by a university/faculty.
@immutable
class Course {
  const Course({
    required this.id,
    required this.universityId,
    required this.code,
    required this.name,
    this.facultyId,
    this.nameAr,
    this.creditHours = 3,
    this.semester,
    this.academicYear,
    this.instructorName,
  });

  final String id;
  final String universityId;
  final String? facultyId;
  final String code;
  final String name;
  final String? nameAr;
  final double creditHours;
  final String? semester;
  final String? academicYear;
  final String? instructorName;

  String displayName({required bool arabic}) {
    final localized = nameAr;
    if (arabic && localized != null && localized.isNotEmpty) {
      return localized;
    }
    return name;
  }

  /// Default palette used when a student enrolls without picking a color.
  static const String defaultColorHex = '#7C3AED';

  @override
  bool operator ==(Object other) =>
      identical(this, other) || other is Course && other.id == id;

  @override
  int get hashCode => id.hashCode;
}

/// The link between a student and a [Course] (`enrollments` table).
@immutable
class Enrollment {
  const Enrollment({
    required this.id,
    required this.userId,
    required this.courseId,
    required this.universityId,
    this.colorHex = Course.defaultColorHex,
    this.status = EnrollmentStatus.active,
  });

  final String id;
  final String userId;
  final String courseId;
  final String universityId;

  /// Student-chosen accent color for the course (`#RRGGBB`).
  final String colorHex;

  final EnrollmentStatus status;

  bool get isActive => status == EnrollmentStatus.active;

  Enrollment copyWith({String? colorHex, EnrollmentStatus? status}) {
    return Enrollment(
      id: id,
      userId: userId,
      courseId: courseId,
      universityId: universityId,
      colorHex: colorHex ?? this.colorHex,
      status: status ?? this.status,
    );
  }
}

/// A joined enrollment + course row, which is what every academic screen needs.
@immutable
class CourseRegistration {
  const CourseRegistration({required this.enrollment, required this.course});

  final Enrollment enrollment;
  final Course course;

  String get id => enrollment.id;

  String get colorHex => enrollment.colorHex;

  bool get isActive => enrollment.isActive;

  @override
  bool operator ==(Object other) =>
      identical(this, other) || other is CourseRegistration && other.id == id;

  @override
  int get hashCode => id.hashCode;
}
