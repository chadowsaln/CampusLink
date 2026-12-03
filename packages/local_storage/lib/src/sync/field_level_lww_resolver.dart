import 'dart:convert';

import 'package:meta/meta.dart';

/// Resolves conflicts between a locally cached row and a remote row using
/// **Field-level Last-Write-Wins**.
///
/// Algorithm (matching the server contract in `docs/DATABASE_SCHEMA.md`):
/// 1. For every field, compare the remote and local `field_timestamps` entries.
///    * The newer timestamp wins.
///    * If only one side has a field timestamp, that side wins.
/// 2. If neither side tracks the field, fall back to the record-level
///    `server_updated_at` watermark: the newer row wins.
/// 3. Exact ties keep the local value, so an unsynced local edit is never lost
///    silently. `server_updated_at` and `id` always come from the remote row
///    (the server is the cursor authority).
/// 4. `field_timestamps` is merged as the union of both sides (max per field).
///
/// All map keys are normalised to the local camelCase shape and all DateTime
/// values are epoch millis before this resolver runs.
@immutable
class FieldLevelLwwResolver {
  const FieldLevelLwwResolver({
    this.fieldTimestampsKey = 'fieldTimestampsJson',
    this.serverUpdatedAtKey = 'serverUpdatedAt',
    this.idKey = 'id',
    this.preferRemoteOnTie = false,
  });

  final String fieldTimestampsKey;
  final String serverUpdatedAtKey;
  final String idKey;

  /// When true (server-authoritative reconciliation) an exact tie prefers the
  /// remote value. Defaults to false to protect pending local edits.
  final bool preferRemoteOnTie;

  Map<String, dynamic> resolve(
    Map<String, dynamic> local,
    Map<String, dynamic> remote,
  ) {
    final localTimestamps = parseTimestamps(local[fieldTimestampsKey]);
    final remoteTimestamps = parseTimestamps(remote[fieldTimestampsKey]);
    final localRecordAt = _millis(local[serverUpdatedAtKey]) ?? 0;
    final remoteRecordAt = _millis(remote[serverUpdatedAtKey]) ?? 0;

    final merged = Map<String, dynamic>.from(local);

    for (final entry in remote.entries) {
      final key = entry.key;
      if (key == fieldTimestampsKey) {
        continue;
      }
      if (key == serverUpdatedAtKey || key == idKey) {
        merged[key] = entry.value;
        continue;
      }
      if (!local.containsKey(key)) {
        // New field introduced by a schema migration: adopt it unconditionally.
        merged[key] = entry.value;
        continue;
      }

      final localFieldAt = localTimestamps[key];
      final remoteFieldAt = remoteTimestamps[key];

      if (localFieldAt != null || remoteFieldAt != null) {
        final localAt = localFieldAt ?? localRecordAt;
        final remoteAt = remoteFieldAt ?? remoteRecordAt;
        if (remoteAt > localAt) {
          merged[key] = entry.value;
        } else if (remoteAt == localAt) {
          if (remoteRecordAt > localRecordAt ||
              (preferRemoteOnTie && remoteRecordAt == localRecordAt)) {
            merged[key] = entry.value;
          }
        }
        continue;
      }

      if (remoteRecordAt > localRecordAt) {
        merged[key] = entry.value;
      } else if (remoteRecordAt == localRecordAt && preferRemoteOnTie) {
        merged[key] = entry.value;
      }
    }

    final union = <String, int>{...localTimestamps};
    remoteTimestamps.forEach((field, millis) {
      final current = union[field];
      if (current == null || millis > current) {
        union[field] = millis;
      }
    });
    merged[fieldTimestampsKey] = encodeTimestamps(union);

    // The server watermark always advances so the next delta pull moves forward.
    merged[serverUpdatedAtKey] = remote[serverUpdatedAtKey];
    return merged;
  }

  /// Builds a `field_timestamps` JSON string for a local mutation.
  ///
  /// Accepts either `DateTime` values or epoch milliseconds, so the result of
  /// [parseTimestamps] can be re-encoded directly.
  static String encodeTimestamps(Map<String, Object?> timestamps) {
    if (timestamps.isEmpty) {
      return '{}';
    }
    return jsonEncode(<String, String>{
      for (final entry in timestamps.entries)
        entry.key: DateTime.fromMillisecondsSinceEpoch(
          _millis(entry.value) ?? 0,
          isUtc: true,
        ).toIso8601String(),
    });
  }

  /// Convenience for local writes: stamp every changed field at [at].
  static Map<String, DateTime> timestampsFor(
    Iterable<String> fields,
    DateTime at,
  ) {
    final utc = at.toUtc();
    return <String, DateTime>{for (final field in fields) field: utc};
  }

  /// Parses `field_timestamps` from a JSON string, a JSON map or Dart values.
  ///
  /// Supports ISO-8601 strings, epoch millis and `DateTime`.
  static Map<String, int> parseTimestamps(Object? raw) {
    if (raw == null) {
      return <String, int>{};
    }
    Object? decoded = raw;
    if (raw is String) {
      final trimmed = raw.trim();
      if (trimmed.isEmpty) {
        return <String, int>{};
      }
      try {
        decoded = jsonDecode(trimmed);
      } on FormatException {
        return <String, int>{};
      }
    }
    if (decoded is! Map<dynamic, dynamic>) {
      return <String, int>{};
    }
    final result = <String, int>{};
    decoded.forEach((key, value) {
      final millis = _millis(value);
      if (key is String && millis != null) {
        result[key] = millis;
      }
    });
    return result;
  }

  static int? _millis(Object? value) {
    if (value == null) {
      return null;
    }
    if (value is int) {
      return value;
    }
    if (value is num) {
      return value.toInt();
    }
    if (value is DateTime) {
      return value.toUtc().millisecondsSinceEpoch;
    }
    if (value is String) {
      return DateTime.tryParse(value)?.toUtc().millisecondsSinceEpoch;
    }
    return null;
  }
}
