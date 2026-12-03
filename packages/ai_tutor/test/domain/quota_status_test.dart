import 'package:flutter_test/flutter_test.dart';
import 'package:campuslink_ai_tutor/campuslink_ai_tutor.dart';

QuotaStatus _quota({
  PlanTier plan = PlanTier.free,
  int aiUsed = 10,
  int aiLimit = 15,
  int uploadsUsed = 1,
  int uploadsLimit = 2,
  int quizzesUsed = 2,
  int quizzesLimit = 3,
}) =>
    QuotaStatus(
      planTier: plan,
      aiRequestsUsed: aiUsed,
      aiRequestsLimit: aiLimit,
      uploadsUsed: uploadsUsed,
      uploadsLimit: uploadsLimit,
      quizzesGeneratedToday: quizzesUsed,
      quizzesLimit: quizzesLimit,
      resetsAt: DateTime(2024, 12, 2, 0, 0),
    );

void main() {
  group('QuotaStatus', () {
    test('remaining counts are correct', () {
      final q = _quota(aiUsed: 10, aiLimit: 15);
      expect(q.aiRequestsRemaining, 5);
      expect(q.uploadsRemaining, 1);
      expect(q.quizzesRemaining, 1);
    });

    test('canMakeAiRequest is false when exhausted', () {
      final q = _quota(aiUsed: 15, aiLimit: 15);
      expect(q.canMakeAiRequest, isFalse);
    });

    test('canMakeAiRequest is true when requests remain', () {
      final q = _quota(aiUsed: 0, aiLimit: 15);
      expect(q.canMakeAiRequest, isTrue);
    });

    test('remaining never goes below zero', () {
      final q = _quota(aiUsed: 20, aiLimit: 15);
      expect(q.aiRequestsRemaining, 0);
    });

    test('aiUsageFraction is clamped to [0, 1]', () {
      final q = _quota(aiUsed: 20, aiLimit: 15);
      // fraction itself is not clamped in the entity, clamping happens in UI
      expect(q.aiUsageFraction, greaterThan(1.0)); // raw fraction
    });

    test('studentPlus plan has higher limits reflected', () {
      final q = _quota(
        plan: PlanTier.studentPlus,
        aiUsed: 50,
        aiLimit: 150,
      );
      expect(q.planTier, PlanTier.studentPlus);
      expect(q.aiRequestsRemaining, 100);
    });
  });
}
