import 'package:campuslink_community/campuslink_community.dart';
import 'package:campuslink_core/campuslink_core.dart';
import 'package:campuslink_design_system/campuslink_design_system.dart';
import 'package:campuslink_local_storage/campuslink_local_storage.dart';
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _FixedConnectivity implements ConnectivityService {
  const _FixedConnectivity(this.status);

  final ConnectivityStatus status;

  @override
  Future<ConnectivityStatus> check() async => status;

  @override
  Stream<ConnectivityStatus> get changes =>
      Stream<ConnectivityStatus>.value(status);
}

Widget _wrapCommunity({
  required Widget child,
  required Locale locale,
  required AppDatabase db,
  required InMemoryCommunityRemoteDataSource remote,
  String role = 'student',
  ConnectivityStatus connectivity = ConnectivityStatus.online,
}) {
  return ProviderScope(
    overrides: <Override>[
      communityDatabaseProvider.overrideWithValue(db),
      communityRemoteDataSourceProvider.overrideWithValue(remote),
      connectivityServiceProvider.overrideWithValue(
        _FixedConnectivity(connectivity),
      ),
      communitySessionProvider.overrideWithValue(
        CommunitySessionContext(
          userId: 'uid-1',
          universityId: 'uni-1',
          displayName: 'Omar',
          role: role,
        ),
      ),
    ],
    child: MaterialApp(
      locale: locale,
      supportedLocales: const <Locale>[Locale('ar'), Locale('en')],
      localizationsDelegates: const <LocalizationsDelegate<dynamic>>[
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      theme: CampusTheme.dark(),
      home: child,
    ),
  );
}

void main() {
  testWidgets(
    'CampusFeedScreen shows Moderator Queue icon only for moderators in Arabic RTL',
    (tester) async {
      final db = AppDatabase(NativeDatabase.memory());
      final now = DateTime.now().toUtc();
      final remote = InMemoryCommunityRemoteDataSource(
        announcements: <Announcement>[
          Announcement(
            id: 'ann-1',
            universityId: 'uni-1',
            authorId: 'mod-1',
            title: 'إعلان جدول الامتحانات',
            body: 'تبدأ الامتحانات الأسبوع القادم.',
            priority: AnnouncementPriority.important,
            isPinned: true,
            createdAt: now,
            updatedAt: now,
          ),
        ],
      );
      addTearDown(() async {
        remote.dispose();
        await db.close();
      });

      // Regular student does NOT see moderator queue button
      await tester.pumpWidget(
        _wrapCommunity(
          child: const CampusFeedScreen(),
          locale: const Locale('ar'),
          db: db,
          remote: remote,
          role: 'student',
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('مجتمع الحرم الجامعي'), findsOneWidget);
      expect(find.text('إعلان جدول الامتحانات'), findsOneWidget);
      expect(
        find.byKey(const ValueKey<String>('moderator-queue-button')),
        findsNothing,
      );

      // Moderator DOES see moderator queue button
      await tester.pumpWidget(
        _wrapCommunity(
          child: const CampusFeedScreen(),
          locale: const Locale('ar'),
          db: db,
          remote: remote,
          role: 'moderator',
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey<String>('moderator-queue-button')),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'GroupChatScreen displays Drift cached messages and disables send when offline',
    (tester) async {
      final db = AppDatabase(NativeDatabase.memory());
      final remote = InMemoryCommunityRemoteDataSource();
      addTearDown(() async {
        remote.dispose();
        await db.close();
      });

      final now = DateTime.now().toUtc();
      final group = StudyGroup(
        id: 'g-1',
        universityId: 'uni-1',
        createdBy: 'uid-1',
        name: 'Algorithms Circle',
        createdAt: now,
        updatedAt: now,
      );

      final chatCache = LocalChatCacheDataSource(db);
      await chatCache.upsertMessages(<ChatMessage>[
        ChatMessage(
          id: 'msg-1',
          conversationId: group.effectiveConversationId,
          senderId: 'uid-2',
          senderName: 'Sara',
          content: 'Cached message readable offline!',
          createdAt: now,
        ),
      ]);

      await tester.pumpWidget(
        _wrapCommunity(
          child: GroupChatScreen(group: group),
          locale: const Locale('en'),
          db: db,
          remote: remote,
          connectivity: ConnectivityStatus.offline,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Cached message readable offline!'), findsOneWidget);
      final sendBtn = tester.widget<IconButton>(
        find.byKey(const ValueKey<String>('group-chat-send-button')),
      );
      expect(sendBtn.onPressed, isNull);
    },
  );

  testWidgets(
    'CreatePostScreen shows offline draft notice and saves draft to Drift',
    (tester) async {
      final db = AppDatabase(NativeDatabase.memory());
      final remote = InMemoryCommunityRemoteDataSource();
      addTearDown(() async {
        remote.dispose();
        await db.close();
      });

      await tester.pumpWidget(
        _wrapCommunity(
          child: const CreatePostScreen(),
          locale: const Locale('en'),
          db: db,
          remote: remote,
          connectivity: ConnectivityStatus.offline,
        ),
      );
      await tester.pumpAndSettle();

      // Publish button hidden while offline; Save as Local Draft button available
      expect(
        find.byKey(const ValueKey<String>('publish-post-button')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey<String>('save-draft-button')),
        findsOneWidget,
      );

      await tester.enterText(
        find.byType(TextFormField).at(0),
        'Offline Campus Note',
      );
      await tester.enterText(
        find.byType(TextFormField).at(1),
        'Draft body content',
      );
      await tester.tap(find.byKey(const ValueKey<String>('save-draft-button')));
      await tester.pumpAndSettle();

      final drafts = await LocalPostDraftsDataSource(
        db,
      ).watchDrafts(universityId: 'uni-1', authorId: 'uid-1').first;
      expect(drafts.length, 1);
      expect(drafts.single.title, 'Offline Campus Note');
    },
  );
}
