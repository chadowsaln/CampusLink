import 'dart:convert';

import 'package:campuslink_community/src/domain/entities/community_post.dart';
import 'package:campuslink_local_storage/campuslink_local_storage.dart';
import 'package:drift/drift.dart';

/// Local Drift persistence for offline community post drafts (`LocalPostDrafts`).
class LocalPostDraftsDataSource {
  const LocalPostDraftsDataSource(this._db);

  final AppDatabase _db;

  Stream<List<PostDraft>> watchDrafts({
    required String universityId,
    required String authorId,
  }) {
    final query = _db.select(_db.localPostDrafts)
      ..where(
        (tbl) =>
            tbl.universityId.equals(universityId) &
            tbl.authorId.equals(authorId) &
            tbl.isDeleted.equals(false),
      )
      ..orderBy(<OrderingTerm Function(LocalPostDrafts)>[
        (tbl) =>
            OrderingTerm(expression: tbl.updatedAt, mode: OrderingMode.desc),
      ]);

    return query.watch().map(
      (rows) => rows.map(_mapRow).toList(growable: false),
    );
  }

  Future<void> saveDraft(PostDraft draft) async {
    final encodedContent = jsonEncode(<String, Object?>{
      'title': draft.title,
      'body': draft.content,
      'tags': draft.tags,
    });
    await _db
        .into(_db.localPostDrafts)
        .insertOnConflictUpdate(
          LocalPostDraftsCompanion.insert(
            id: draft.id,
            universityId: draft.universityId,
            authorId: draft.authorId,
            content: encodedContent,
            attachmentUrlsJson: Value<String>(jsonEncode(draft.attachmentUrls)),
            isAnonymous: Value<bool>(draft.isAnonymous),
            isDeleted: const Value<bool>(false),
            createdAt: draft.createdAt.toUtc(),
            updatedAt: draft.updatedAt.toUtc(),
          ),
        );
  }

  Future<void> deleteDraft(String draftId) async {
    await (_db.delete(
      _db.localPostDrafts,
    )..where((tbl) => tbl.id.equals(draftId))).go();
  }

  PostDraft _mapRow(LocalPostDraft row) {
    var title = '';
    var body = row.content;
    var tags = const <String>[];

    try {
      final decoded = jsonDecode(row.content);
      if (decoded is Map<String, Object?>) {
        title = (decoded['title'] as String?) ?? '';
        body = (decoded['body'] as String?) ?? '';
        tags = ((decoded['tags'] as List<Object?>?) ?? const <Object?>[])
            .map((e) => e.toString())
            .toList(growable: false);
      }
    } catch (_) {
      // Fallback for plain-text legacy drafts
    }

    var attachments = const <String>[];
    try {
      final decodedAttachments = jsonDecode(row.attachmentUrlsJson);
      if (decodedAttachments is List<Object?>) {
        attachments = decodedAttachments
            .map((e) => e.toString())
            .toList(growable: false);
      }
    } catch (_) {
      // Ignore malformed attachment JSON
    }

    return PostDraft(
      id: row.id,
      universityId: row.universityId,
      authorId: row.authorId,
      title: title,
      content: body,
      tags: tags,
      attachmentUrls: attachments,
      isAnonymous: row.isAnonymous,
      createdAt: row.createdAt.toUtc(),
      updatedAt: row.updatedAt.toUtc(),
    );
  }
}
