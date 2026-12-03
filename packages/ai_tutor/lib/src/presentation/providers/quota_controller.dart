import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../domain/entities/quota_status.dart';
import 'ai_tutor_providers.dart';

final quotaStatusProvider = FutureProvider.autoDispose<QuotaStatus>((ref) async {
  return ref.watch(aiTutorRepositoryProvider).getQuotaStatus();
});
