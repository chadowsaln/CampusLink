import 'dart:io';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../domain/entities/ai_document.dart';

/// Handles uploading PDF files to Supabase Storage bucket `ai-documents`
/// and managing the `ai_documents` database records with Realtime streaming.
class SupabaseDocStorageDatasource {
  const SupabaseDocStorageDatasource(this._supabase);

  final SupabaseClient _supabase;

  static const _bucket = 'ai-documents';
  static const _table = 'ai_documents';

  // ── Upload ────────────────────────────────────────────────────────────────

  Future<AiDocument> uploadAndRegister({
    required File file,
    required String userId,
    required String documentId,
    required String fileName,
    String? courseId,
  }) async {
    final storagePath = '$userId/$documentId/$fileName';

    // 1. Upload to Supabase Storage.
    await _supabase.storage.from(_bucket).upload(
          storagePath,
          file,
          fileOptions: const FileOptions(upsert: false),
        );

    // 2. Insert record in ai_documents.
    final now = DateTime.now().toUtc().toIso8601String();
    final row = await _supabase
        .from(_table)
        .insert({
          'id': documentId,
          'user_id': userId,
          if (courseId != null) 'course_id': courseId,
          'file_name': fileName,
          'storage_path': storagePath,
          'status': 'pending',
          'created_at': now,
          'updated_at': now,
          'file_size_bytes': await file.length(),
        })
        .select()
        .single();

    return _rowToEntity(row);
  }

  // ── List ──────────────────────────────────────────────────────────────────

  Future<List<AiDocument>> listDocuments({required String userId, String? courseId}) async {
    var query = _supabase
        .from(_table)
        .select()
        .eq('user_id', userId)
        .order('created_at', ascending: false);

    final rows = await query;
    return rows.map(_rowToEntity).toList();
  }

  // ── Realtime stream ───────────────────────────────────────────────────────

  Stream<AiDocument> watchDocument(String documentId) {
    return _supabase
        .from(_table)
        .stream(primaryKey: ['id'])
        .eq('id', documentId)
        .map((rows) {
          if (rows.isEmpty) throw StateError('Document $documentId not found');
          return _rowToEntity(rows.first);
        });
  }

  // ── Delete ────────────────────────────────────────────────────────────────

  Future<void> deleteDocument({
    required String documentId,
    required String storagePath,
  }) async {
    await Future.wait([
      _supabase.from(_table).delete().eq('id', documentId),
      _supabase.storage.from(_bucket).remove([storagePath]),
    ]);
  }

  // ── Parser ────────────────────────────────────────────────────────────────

  AiDocument _rowToEntity(Map<String, dynamic> row) {
    final statusStr = row['status'] as String? ?? 'pending';
    final status = switch (statusStr) {
      'processing' => DocumentStatus.processing,
      'ready' => DocumentStatus.ready,
      'failed' => DocumentStatus.failed,
      _ => DocumentStatus.pending,
    };

    return AiDocument(
      id: row['id'] as String,
      userId: row['user_id'] as String,
      courseId: row['course_id'] as String?,
      fileName: row['file_name'] as String,
      storagePath: row['storage_path'] as String,
      status: status,
      createdAt: DateTime.parse(row['created_at'] as String),
      updatedAt: DateTime.parse(row['updated_at'] as String),
      pageCount: (row['page_count'] as num?)?.toInt(),
      chunksCount: (row['chunks_count'] as num?)?.toInt(),
      errorMessage: row['error_message'] as String?,
      fileSizeBytes: (row['file_size_bytes'] as num?)?.toInt(),
    );
  }
}
