import 'package:meta/meta.dart';

enum ReportTargetType {
  post,
  comment,
  resource,
  message,
  user;

  static ReportTargetType fromString(String? raw) {
    return switch (raw) {
      'comment' => ReportTargetType.comment,
      'resource' => ReportTargetType.resource,
      'message' => ReportTargetType.message,
      'user' => ReportTargetType.user,
      _ => ReportTargetType.post,
    };
  }
}

enum ReportStatus {
  open,
  reviewing,
  resolved,
  dismissed;

  static ReportStatus fromString(String? raw) {
    return switch (raw) {
      'reviewing' => ReportStatus.reviewing,
      'resolved' => ReportStatus.resolved,
      'dismissed' => ReportStatus.dismissed,
      _ => ReportStatus.open,
    };
  }
}

@immutable
class ContentReport {
  const ContentReport({
    required this.id,
    required this.reporterId,
    required this.universityId,
    required this.targetType,
    required this.targetId,
    required this.reason,
    required this.createdAt,
    this.details,
    this.status = ReportStatus.open,
    this.resolvedBy,
    this.resolvedAt,
  });

  final String id;
  final String reporterId;
  final String universityId;
  final ReportTargetType targetType;
  final String targetId;
  final String reason;
  final String? details;
  final ReportStatus status;
  final String? resolvedBy;
  final DateTime? resolvedAt;
  final DateTime createdAt;

  ContentReport copyWith({
    ReportStatus? status,
    String? resolvedBy,
    DateTime? resolvedAt,
  }) {
    return ContentReport(
      id: id,
      reporterId: reporterId,
      universityId: universityId,
      targetType: targetType,
      targetId: targetId,
      reason: reason,
      details: details,
      status: status ?? this.status,
      resolvedBy: resolvedBy ?? this.resolvedBy,
      resolvedAt: resolvedAt ?? this.resolvedAt,
      createdAt: createdAt,
    );
  }

  factory ContentReport.fromJson(Map<String, Object?> json) {
    return ContentReport(
      id: (json['id'] as String?) ?? '',
      reporterId: (json['reporter_id'] as String?) ?? '',
      universityId: (json['university_id'] as String?) ?? '',
      targetType: ReportTargetType.fromString(json['target_type'] as String?),
      targetId: (json['target_id'] as String?) ?? '',
      reason: (json['reason'] as String?) ?? '',
      details: json['details'] as String?,
      status: ReportStatus.fromString(json['status'] as String?),
      resolvedBy: json['resolved_by'] as String?,
      resolvedAt: DateTime.tryParse(
        (json['resolved_at'] as String?) ?? '',
      )?.toUtc(),
      createdAt:
          DateTime.tryParse((json['created_at'] as String?) ?? '')?.toUtc() ??
          DateTime.now().toUtc(),
    );
  }
}
