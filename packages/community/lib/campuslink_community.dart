/// CampusLink Study Groups & Campus Community package public API (`packages/community`).
///
/// Exports GoRouter routes, responsive RTL/LTR screens, reusable moderation
/// widgets, domain entities, repositories, Firebase/in-memory datasources,
/// and Riverpod providers.
library;

export 'src/data/datasources/community_remote_datasource.dart';
export 'src/data/datasources/local_chat_cache_datasource.dart';
export 'src/data/datasources/local_post_drafts_datasource.dart';
export 'src/data/repositories/campus_community_repository_impl.dart';
export 'src/data/repositories/study_groups_repository_impl.dart';
export 'src/domain/entities/announcement.dart';
export 'src/domain/entities/campus_event.dart';
export 'src/domain/entities/chat_message.dart';
export 'src/domain/entities/community_post.dart';
export 'src/domain/entities/content_report.dart';
export 'src/domain/entities/study_group.dart';
export 'src/domain/repositories/campus_community_repository.dart';
export 'src/domain/repositories/study_groups_repository.dart';
export 'src/presentation/community_routes.dart';
export 'src/presentation/events/announcements_banner.dart';
export 'src/presentation/events/campus_events_screen.dart';
export 'src/presentation/feed/campus_feed_screen.dart';
export 'src/presentation/feed/create_post_screen.dart';
export 'src/presentation/feed/post_detail_screen.dart';
export 'src/presentation/groups/group_chat_screen.dart';
export 'src/presentation/groups/group_members_sheet.dart';
export 'src/presentation/groups/study_groups_list_screen.dart';
export 'src/presentation/moderation/moderator_queue_screen.dart';
export 'src/presentation/moderation/report_content_dialog.dart';
export 'src/presentation/providers/community_providers.dart';
