import 'package:meta/meta.dart';

/// Metadata for a resource saved locally for offline reading (`LocalDownloadedResources`).
@immutable
class DownloadedResource {
  const DownloadedResource({
    required this.id,
    required this.resourceId,
    required this.title,
    required this.fileName,
    required this.mimeType,
    required this.localPath,
    required this.fileSizeBytes,
    required this.downloadedAt,
    this.universityId,
    this.courseId,
  });

  final String id;
  final String resourceId;
  final String? universityId;
  final String? courseId;
  final String title;
  final String fileName;
  final String mimeType;
  final String localPath;
  final int fileSizeBytes;
  final DateTime downloadedAt;

  String get formattedSize {
    if (fileSizeBytes < 1024) {
      return '$fileSizeBytes B';
    }
    if (fileSizeBytes < 1024 * 1024) {
      return '${(fileSizeBytes / 1024).toStringAsFixed(1)} KB';
    }
    return '${(fileSizeBytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }
}
