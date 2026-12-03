import 'package:flutter/foundation.dart';

/// A student's subscription plan tier.
enum PlanTier { free, studentPlus, universityEnterprise }

/// Daily usage quota for a student, returned by GET /api/v1/quotas/me.
@immutable
class QuotaStatus {
  const QuotaStatus({
    required this.planTier,
    required this.aiRequestsUsed,
    required this.aiRequestsLimit,
    required this.uploadsUsed,
    required this.uploadsLimit,
    required this.quizzesGeneratedToday,
    required this.quizzesLimit,
    required this.resetsAt,
  });

  final PlanTier planTier;
  final int aiRequestsUsed;
  final int aiRequestsLimit;
  final int uploadsUsed;
  final int uploadsLimit;
  final int quizzesGeneratedToday;
  final int quizzesLimit;

  /// UTC timestamp when the daily counters reset.
  final DateTime resetsAt;

  int get aiRequestsRemaining => (aiRequestsLimit - aiRequestsUsed).clamp(0, aiRequestsLimit);
  int get uploadsRemaining => (uploadsLimit - uploadsUsed).clamp(0, uploadsLimit);
  int get quizzesRemaining => (quizzesLimit - quizzesGeneratedToday).clamp(0, quizzesLimit);

  bool get canMakeAiRequest => aiRequestsRemaining > 0;
  bool get canUpload => uploadsRemaining > 0;
  bool get canGenerateQuiz => quizzesRemaining > 0;

  double get aiUsageFraction =>
      aiRequestsLimit == 0 ? 0 : aiRequestsUsed / aiRequestsLimit;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is QuotaStatus &&
          runtimeType == other.runtimeType &&
          planTier == other.planTier &&
          aiRequestsUsed == other.aiRequestsUsed;

  @override
  int get hashCode => Object.hash(planTier, aiRequestsUsed);

  @override
  String toString() =>
      'QuotaStatus($planTier, ai: $aiRequestsUsed/$aiRequestsLimit, uploads: $uploadsUsed/$uploadsLimit)';
}
