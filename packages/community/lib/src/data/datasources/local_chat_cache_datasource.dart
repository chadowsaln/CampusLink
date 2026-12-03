import 'package:campuslink_community/src/domain/entities/chat_message.dart';
import 'package:campuslink_local_storage/campuslink_local_storage.dart';
import 'package:drift/drift.dart';

/// Local Drift cache for group chat history (`LocalCachedMessages`)
/// so students can read past messages smoothly when offline.
class LocalChatCacheDataSource {
  const LocalChatCacheDataSource(this._db);

  final AppDatabase _db;

  Stream<List<ChatMessage>> watchConversation(String conversationId) {
    final query = _db.select(_db.localCachedMessages)
      ..where(
        (tbl) =>
            tbl.conversationId.equals(conversationId) &
            tbl.isDeleted.equals(false),
      )
      ..orderBy(<OrderingTerm Function(LocalCachedMessages)>[
        (tbl) => OrderingTerm(expression: tbl.createdAt),
      ]);

    return query.watch().map(
      (rows) => rows.map(_mapRow).toList(growable: false),
    );
  }

  Future<void> upsertMessages(List<ChatMessage> messages) async {
    if (messages.isEmpty) {
      return;
    }
    final cachedAt = DateTime.now().toUtc();
    await _db.batch((batch) {
      for (final msg in messages) {
        batch.insert(
          _db.localCachedMessages,
          LocalCachedMessagesCompanion.insert(
            id: msg.id,
            conversationId: msg.conversationId,
            senderId: msg.senderId,
            senderName: Value<String?>(msg.senderName),
            content: msg.content,
            messageType: Value<String>(msg.messageType.name),
            attachmentPath: Value<String?>(msg.attachmentPath),
            replyToId: Value<String?>(msg.replyToId),
            createdAt: msg.createdAt.toUtc(),
            updatedAt: Value<DateTime?>(msg.updatedAt?.toUtc()),
            isDeleted: Value<bool>(msg.isDeleted),
            cachedAt: cachedAt,
          ),
          mode: InsertMode.insertOrReplace,
        );
      }
    });
  }

  ChatMessage _mapRow(LocalCachedMessage row) {
    return ChatMessage(
      id: row.id,
      conversationId: row.conversationId,
      senderId: row.senderId,
      senderName: row.senderName,
      content: row.content,
      messageType: ChatMessageType.fromString(row.messageType),
      attachmentPath: row.attachmentPath,
      replyToId: row.replyToId,
      createdAt: row.createdAt.toUtc(),
      updatedAt: row.updatedAt?.toUtc(),
      isDeleted: row.isDeleted,
    );
  }
}
