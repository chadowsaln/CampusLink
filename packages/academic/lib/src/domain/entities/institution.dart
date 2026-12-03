import 'package:meta/meta.dart';

/// Institution kind mirrors the PostgreSQL `institution_type` enum.
enum InstitutionType {
  university('university'),
  institute('institute'),
  highSchool('high_school');

  const InstitutionType(this.wireName);

  final String wireName;

  static InstitutionType fromWire(String? value) {
    return InstitutionType.values.firstWhere(
      (type) => type.wireName == value,
      orElse: () => InstitutionType.university,
    );
  }
}

/// A university, higher institute or secondary school.
@immutable
class University {
  const University({
    required this.id,
    required this.name,
    required this.nameAr,
    required this.slug,
    required this.institutionType,
    this.countryCode = 'EG',
    this.allowedDomains = const <String>[],
    this.logoUrl,
  });

  final String id;
  final String name;
  final String nameAr;
  final String slug;
  final InstitutionType institutionType;
  final String countryCode;

  /// Domains that automatically grant the verified-student badge.
  final List<String> allowedDomains;

  final String? logoUrl;

  /// Display name in the requested UI language, falling back to the other one.
  String displayName({required bool arabic}) {
    if (arabic) {
      return nameAr.isNotEmpty ? nameAr : name;
    }
    return name.isNotEmpty ? name : nameAr;
  }

  /// True when [email]'s domain is listed in [allowedDomains].
  bool isDomainVerified(String email) {
    final at = email.lastIndexOf('@');
    if (at < 0 || at == email.length - 1) {
      return false;
    }
    final domain = email.substring(at + 1).toLowerCase();
    return allowedDomains.any((allowed) => allowed.toLowerCase() == domain);
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) || other is University && other.id == id;

  @override
  int get hashCode => id.hashCode;
}

/// A faculty/college inside a [University].
@immutable
class Faculty {
  const Faculty({
    required this.id,
    required this.universityId,
    required this.name,
    required this.nameAr,
    required this.code,
  });

  final String id;
  final String universityId;
  final String name;
  final String nameAr;
  final String code;

  String displayName({required bool arabic}) {
    if (arabic) {
      return nameAr.isNotEmpty ? nameAr : name;
    }
    return name.isNotEmpty ? name : nameAr;
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) || other is Faculty && other.id == id;

  @override
  int get hashCode => id.hashCode;
}
