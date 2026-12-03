import 'package:flutter/foundation.dart';

/// Processing state of an uploaded PDF document.
enum DocumentStatus { pending, processing, ready, failed }

/// Represents a PDF document uploaded by a student for AI processing.
@immutable
class AiDocument {
  const AiDocument({
    required this.id,
    required this.userId,
    required this.courseId,
    required this.fileName,
    required this.storagePath,
    required this.status,
    required this.createdAt,
    required this.updatedAt,
    this.pageCount,
    this.chunksCount,
    this.errorMessage,
    this.fileSizeBytes,
  });

  final String id;
  final String userId;
  final String? courseId;
  final String fileName;
  final String storagePath;
  final DocumentStatus status;
  final DateTime createdAt;
  final DateTime updatedAt;
  final int? pageCount;
  final int? chunksCount;
  final String? errorMessage;
  final int? fileSizeBytes;

  bool get isReady => status == DocumentStatus.ready;
  bool get isProcessing => status == DocumentStatus.processing || status == DocumentStatus.pending;
  bool get hasFailed => status == DocumentStatus.failed;

  AiDocument copyWith({
    String? id,
    String? userId,
    String? courseId,
    String? fileName,
    String? storagePath,
    DocumentStatus? status,
    DateTime? createdAt,
    DateTime? updatedAt,
    int? pageCount,
    int? chunksCount,
    String? errorMessage,
    int? fileSizeBytes,
  }) {
    return AiDocument(
      id: id ?? this.id,
      userId: userId ?? this.userId,
      courseId: courseId ?? this.courseId,
      fileName: fileName ?? this.fileName,
      storagePath: storagePath ?? this.storagePath,
      status: status ?? this.status,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      pageCount: pageCount ?? this.pageCount,
      chunksCount: chunksCount ?? this.chunksCount,
      errorMessage: errorMessage ?? this.errorMessage,
      fileSizeBytes: fileSizeBytes ?? this.fileSizeBytes,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is AiDocument && runtimeType == other.runtimeType && id == other.id;

  @override
  int get hashCode => id.hashCode;

  @override
  String toString() => 'AiDocument(id: $id, fileName: $fileName, status: $status)';
}
