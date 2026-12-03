import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:campuslink_core/campuslink_core.dart' show SyncStatus, connectivityStatusProvider, ConnectivityStatus;
import 'package:campuslink_design_system/campuslink_design_system.dart';
import 'package:go_router/go_router.dart';
import '../providers/session_controller.dart';
import '../widgets/quota_meter_widget.dart';
import '../../domain/entities/ai_session.dart';

/// Landing screen for the AI Tutor module.
/// Shows the quota meter, quick-action cards, and recent session history.
class AiHubScreen extends ConsumerWidget {
  const AiHubScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isOnline =
        ref.watch(connectivityStatusProvider).valueOrNull == ConnectivityStatus.online;
    final recentAsync = ref.watch(cachedSessionsProvider(null));

    return Scaffold(
      appBar: AppBar(
        title: const Text('المساعد الذكي'),
        actions: [
          if (!isOnline)
            const Padding(
              padding: EdgeInsets.only(right: 12),
              child: const SyncStatusBadge(status: SyncStatus.offline),
            ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // Quota meter
          const QuotaMeterWidget(),
          const SizedBox(height: 20),

          // Offline notice
          if (!isOnline)
            const _OfflineBanner(),

          const SizedBox(height: 4),
          Text('الأدوات',
              style: Theme.of(context)
                  .textTheme
                  .titleSmall
                  ?.copyWith(fontWeight: FontWeight.w700)),
          const SizedBox(height: 12),

          // Quick-action grid
          _QuickActionsGrid(isOnline: isOnline),

          const SizedBox(height: 24),
          Text('الجلسات الأخيرة',
              style: Theme.of(context)
                  .textTheme
                  .titleSmall
                  ?.copyWith(fontWeight: FontWeight.w700)),
          const SizedBox(height: 12),

          recentAsync.when(
            loading: () =>
                const CampusLoadingSkeleton(itemCount: 3, itemHeight: 72),
            error: (_, __) => const CampusEmptyState(
              icon: Icons.history_rounded,
              message: 'لا توجد جلسات سابقة',
            ),
            data: (sessions) => sessions.isEmpty
                ? const CampusEmptyState(
                    icon: Icons.history_rounded,
                    message: 'لا توجد جلسات سابقة',
                  )
                : _RecentSessionsList(sessions: sessions),
          ),
        ],
      ),
    );
  }
}

class _OfflineBanner extends StatelessWidget {
  const _OfflineBanner();

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: CampusColors.warning.withOpacity(0.1),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: CampusColors.warning.withOpacity(0.4)),
      ),
      child: Row(
        children: [
          Icon(Icons.wifi_off_rounded, size: 18, color: CampusColors.warning),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'أنت غير متصل بالإنترنت. يمكنك مراجعة جلساتك السابقة فقط.',
              style: Theme.of(context)
                  .textTheme
                  .bodySmall
                  ?.copyWith(color: CampusColors.warning),
            ),
          ),
        ],
      ),
    );
  }
}

class _QuickActionsGrid extends StatelessWidget {
  const _QuickActionsGrid({required this.isOnline});

  final bool isOnline;

  @override
  Widget build(BuildContext context) {
    final actions = [
      _ActionCard(
        icon: Icons.upload_file_rounded,
        label: 'رفع ملف',
        color: CampusColors.electricPurple,
        route: '/ai/documents',
        requiresOnline: true,
        isOnline: isOnline,
      ),
      _ActionCard(
        icon: Icons.summarize_rounded,
        label: 'ملخص',
        color: const Color(0xFF059669),
        route: '/ai/summary',
        requiresOnline: true,
        isOnline: isOnline,
      ),
      _ActionCard(
        icon: Icons.quiz_rounded,
        label: 'اختبار',
        color: const Color(0xFFD97706),
        route: '/ai/quiz',
        requiresOnline: true,
        isOnline: isOnline,
      ),
      _ActionCard(
        icon: Icons.style_rounded,
        label: 'بطاقات',
        color: const Color(0xFF7C3AED),
        route: '/ai/flashcards',
        requiresOnline: true,
        isOnline: isOnline,
      ),
      _ActionCard(
        icon: Icons.chat_rounded,
        label: 'محادثة',
        color: const Color(0xFF2563EB),
        route: '/ai/chat',
        requiresOnline: true,
        isOnline: isOnline,
      ),
    ];

    return Wrap(
      spacing: 12,
      runSpacing: 12,
      children: actions,
    );
  }
}

class _ActionCard extends StatelessWidget {
  const _ActionCard({
    required this.icon,
    required this.label,
    required this.color,
    required this.route,
    required this.requiresOnline,
    required this.isOnline,
  });

  final IconData icon;
  final String label;
  final Color color;
  final String route;
  final bool requiresOnline;
  final bool isOnline;

  bool get _isDisabled => requiresOnline && !isOnline;

  @override
  Widget build(BuildContext context) {
    return Opacity(
      opacity: _isDisabled ? 0.45 : 1.0,
      child: GestureDetector(
        onTap: _isDisabled
            ? () => _showOfflineSnack(context)
            : () => context.push(route),
        child: Container(
          width: 90,
          padding: const EdgeInsets.symmetric(vertical: 14),
          decoration: BoxDecoration(
            color: color.withOpacity(0.12),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: color.withOpacity(0.3)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, color: color, size: 28),
              const SizedBox(height: 6),
              Text(label,
                  style: Theme.of(context)
                      .textTheme
                      .labelSmall
                      ?.copyWith(color: color, fontWeight: FontWeight.w600)),
            ],
          ),
        ),
      ),
    );
  }

  void _showOfflineSnack(BuildContext context) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('هذه الميزة تتطلب اتصالاً بالخادم'),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }
}

class _RecentSessionsList extends StatelessWidget {
  const _RecentSessionsList({required this.sessions});

  final List<AiSession> sessions;

  String _sessionIcon(SessionType type) => switch (type) {
        SessionType.summary => '📝',
        SessionType.explain => '💡',
        SessionType.quiz => '📋',
        SessionType.flashcards => '🃏',
        SessionType.chat => '💬',
      };

  String _sessionRoute(AiSession s) => switch (s.sessionType) {
        SessionType.chat => '/ai/chat?session=${s.id}',
        _ => '/ai/session/${s.id}',
      };

  @override
  Widget build(BuildContext context) {
    return Column(
      children: sessions
          .take(10)
          .map((s) => Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: CampusCard(
                  child: ListTile(
                    contentPadding:
                        const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                    leading: Text(_sessionIcon(s.sessionType),
                        style: const TextStyle(fontSize: 24)),
                    title: Text(s.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis),
                    subtitle: Text(
                      _formatDate(s.updatedAt),
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    trailing: const Icon(Icons.chevron_right_rounded, size: 20),
                    onTap: () => context.push(_sessionRoute(s)),
                  ),
                ),
              ))
          .toList(),
    );
  }

  String _formatDate(DateTime dt) {
    final local = dt.toLocal();
    return '${local.day}/${local.month}/${local.year}';
  }
}
