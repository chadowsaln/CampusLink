import 'dart:typed_data';

/// Cross-platform local file cache used by Resource Hub downloads.
///
/// On Android/iOS/desktop an app-level IO implementation can persist bytes to
/// the application documents directory; on Web or in unit tests
/// [MemoryOfflineFileStore] stores bytes in memory / browser cache cleanly.
abstract interface class OfflineFileStore {
  Future<String> saveFile({
    required String resourceId,
    required String fileName,
    required Uint8List bytes,
  });

  Future<Uint8List?> readFile(String localPath);

  Future<void> deleteFile(String localPath);
}

/// Platform-agnostic in-memory cache store (safe on Flutter Web & tests).
class MemoryOfflineFileStore implements OfflineFileStore {
  final Map<String, Uint8List> _files = <String, Uint8List>{};

  @override
  Future<String> saveFile({
    required String resourceId,
    required String fileName,
    required Uint8List bytes,
  }) async {
    final sanitizedName = fileName.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
    final path = 'offline_resources/$resourceId/$sanitizedName';
    _files[path] = Uint8List.fromList(bytes);
    return path;
  }

  @override
  Future<Uint8List?> readFile(String localPath) async {
    final bytes = _files[localPath];
    return bytes == null ? null : Uint8List.fromList(bytes);
  }

  @override
  Future<void> deleteFile(String localPath) async {
    _files.remove(localPath);
  }
}
