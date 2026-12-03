import 'dart:io';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../domain/entities/ai_document.dart';
import 'ai_tutor_providers.dart';

/// State for the document upload flow.
sealed class UploadState {
  const UploadState();
}

class UploadIdle extends UploadState {
  const UploadIdle();
}

class UploadInProgress extends UploadState {
  const UploadInProgress(this.fileName);
  final String fileName;
}

class UploadSuccess extends UploadState {
  const UploadSuccess(this.document);
  final AiDocument document;
}

class UploadFailure extends UploadState {
  const UploadFailure(this.message);
  final String message;
}

class UploadController extends StateNotifier<UploadState> {
  UploadController(this._ref) : super(const UploadIdle());

  final Ref _ref;

  Future<void> upload({
    required File file,
    required String userId,
    String? courseId,
  }) async {
    final fileName = file.path.split('/').last;
    state = UploadInProgress(fileName);
    try {
      final repo = _ref.read(aiTutorRepositoryProvider);
      final doc = await repo.uploadDocument(
        file: file,
        userId: userId,
        courseId: courseId,
      );
      await repo.ingestDocument(doc.id);
      state = UploadSuccess(doc);
    } catch (e) {
      state = UploadFailure(e.toString());
    }
  }

  void reset() => state = const UploadIdle();
}

final uploadControllerProvider =
    StateNotifierProvider.autoDispose<UploadController, UploadState>(
  (ref) => UploadController(ref),
);

/// Stream provider for watching a single document's processing status.
final documentStatusProvider =
    StreamProvider.autoDispose.family<AiDocument, String>((ref, documentId) {
  return ref.watch(aiTutorRepositoryProvider).watchDocumentStatus(documentId);
});

/// Provider for the list of all documents (fetched once on mount).
final documentsListProvider =
    FutureProvider.autoDispose<List<AiDocument>>((ref) async {
  return ref.watch(aiTutorRepositoryProvider).listDocuments();
});
