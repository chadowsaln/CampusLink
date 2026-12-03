import 'dart:convert';

import 'package:campuslink_core/campuslink_core.dart';
import 'package:campuslink_local_storage/campuslink_local_storage.dart';
import 'package:supabase/supabase.dart';

import '../datasources/supabase_academic_remote_datasource.dart';

/// Production [SyncTransport] backed by Supabase/PostgREST.
///
/// * Push upserts the local row and records the operation's idempotency key in
///   `sync_idempotency_keys`, so a retried request is deduplicated server-side.
/// * Pull calls the `pull_academic_changes(p_since)` RPC and decodes the
///   incremental payload consumed by the outbox engine.
class SupabaseSyncTransport implements SyncTransport {
  SupabaseSyncTransport(this._client);

  final SupabaseClient _client;

  static const Map<String, String> _tableByEntity = <String, String>{
    'profiles': 'profiles',
    'courses': 'courses',
    'enrollments': 'enrollments',
    'schedules': 'schedules',
    'assignments': 'assignments',
    'exams': 'exams',
    'task_status': 'task_status',
  };

  @override
  Future<Result<Map<String, dynamic>>> pushOperation(
    OutboxOperation operation,
  ) {
    return Result.guard<Map<String, dynamic>>(
      () async {
        final table = _tableByEntity[operation.entityType];
        if (table == null) {
          throw ValidationFailure(
            'Unsupported sync entity "${operation.entityType}".',
          );
        }

        final payload = _decodePayload(operation.payloadJson);
        final userId = payload['user_id']?.toString() ??
            _client.auth.currentUser?.id;
        if (userId == null || userId.isEmpty) {
          throw const AuthFailure('Sign in again to sync your changes.');
        }

        if (operation.operation == SyncOperation.delete.wireName) {
          await _client.from(table).update(<String, dynamic>{
            'is_deleted': true,
            'updated_at': DateTime.now().toUtc().toIso8601String(),
          }).eq('id', operation.entityId);
        } else {
          final row = <String, dynamic>{...payload, 'id': operation.entityId};
          await _client.from(table).upsert(row);
        }

        await _client.from('sync_idempotency_keys').upsert(
          <String, dynamic>{
            'idempotency_key': operation.idempotencyKey,
            'user_id': userId,
            'entity_type': operation.entityType,
            'entity_id': operation.entityId,
            'operation': operation.operation,
            'response_payload': const <String, dynamic>{},
          },
          ignoreDuplicates: true,
        );

        return payload;
      },
      onError: mapSupabaseError,
    );
  }

  @override
  Future<Result<SyncPullResponse>> pullChanges({DateTime? since}) {
    return Result.guard<SyncPullResponse>(
      () async {
        final raw = await _client.rpc<dynamic>(
          'pull_academic_changes',
          params: <String, dynamic>{
            'p_since': since?.toUtc().toIso8601String(),
          },
        );
        if (raw is! Map) {
          throw const ValidationFailure(
            'Unexpected pull_academic_changes response.',
          );
        }
        return SyncPullResponse.fromJson(
          Map<String, dynamic>.from(raw),
        );
      },
      onError: mapSupabaseError,
    );
  }

  Map<String, dynamic> _decodePayload(String raw) {
    if (raw.trim().isEmpty) {
      return <String, dynamic>{};
    }
    final decoded = jsonDecode(raw);
    return decoded is Map
        ? Map<String, dynamic>.from(decoded)
        : <String, dynamic>{};
  }
}
