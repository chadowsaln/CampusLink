import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:file_picker/file_picker.dart';
import 'package:campuslink_core/campuslink_core.dart';
import 'package:campuslink_design_system/campuslink_design_system.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../providers/upload_controller.dart';
import '../widgets/processing_status_banner.dart';

class DocumentManagerScreen extends ConsumerWidget {
  const DocumentManagerScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isOnline =
        ref.watch(connectivityStatusProvider).valueOrNull == ConnectivityStatus.online;
    final uploadState = ref.watch(uploadControllerProvider);
    final documentsAsync = ref.watch(documentsListProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('ملفاتي الدراسية')),
      floatingActionButton: isOnline
          ? FloatingActionButton.extended(
              onPressed: () => _pickAndUpload(context, ref),
              icon: const Icon(Icons.upload_file_rounded),
              label: const Text('رفع ملف PDF'),
            )
          : null,
      body: Column(
        children: [
          // Upload progress
          if (uploadState is UploadInProgress)
            LinearProgressIndicator(
              backgroundColor: Theme.of(context)
                  .colorScheme
                  .outline
                  .withOpacity(0.15),
            ),

          // Upload result banners
          if (uploadState is UploadFailure)
            Padding(
              padding: const EdgeInsets.all(12),
              child: _ErrorBanner(message: (uploadState).message),
            ),

          if (!isOnline)
            const Padding(
              padding: EdgeInsets.all(12),
              child: _OfflineNotice(),
            ),

          // Documents list
          Expanded(
            child: documentsAsync.when(
              loading: () => const CampusLoadingSkeleton(
                  itemCount: 4, itemHeight: 80),
              error: (e, _) =>
                  CampusEmptyState(icon: Icons.error_outline, message: e.toString()),
              data: (docs) => docs.isEmpty
                  ? const CampusEmptyState(
                      icon: Icons.upload_file_rounded,
                      message: 'لم ترفع أي ملفات بعد.\nارفع محاضراتك لتبدأ المذاكرة!',
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.all(16),
                      itemCount: docs.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 10),
                      itemBuilder: (_, i) => _DocumentCard(doc: docs[i]),
                    ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _pickAndUpload(BuildContext context, WidgetRef ref) async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['pdf'],
    );
    if (result == null || result.files.isEmpty) return;

    final path = result.files.single.path;
    if (path == null) return;

    final userId = Supabase.instance.client.auth.currentUser?.id ?? '';
    if (!context.mounted) return;

    await ref.read(uploadControllerProvider.notifier).upload(
          file: File(path),
          userId: userId,
        );

    // Refresh the list after upload
    ref.invalidate(documentsListProvider);
  }
}

class _DocumentCard extends ConsumerWidget {
  const _DocumentCard({required this.doc});

  final dynamic doc; // AiDocument

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Watch live status via Realtime
    final liveAsync = ref.watch(documentStatusProvider(doc.id));
    final liveDoc = liveAsync.valueOrNull ?? doc;

    return CampusCard(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.picture_as_pdf_rounded, size: 22,
                    color: Color(0xFFDC2626)),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    liveDoc.fileName,
                    style: Theme.of(context)
                        .textTheme
                        .bodyMedium
                        ?.copyWith(fontWeight: FontWeight.w600),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (liveDoc.pageCount != null)
                  Text('${liveDoc.pageCount} ص',
                      style: Theme.of(context).textTheme.labelSmall),
              ],
            ),
            const SizedBox(height: 8),
            ProcessingStatusBanner(document: liveDoc),
          ],
        ),
      ),
    );
  }
}

class _OfflineNotice extends StatelessWidget {
  const _OfflineNotice();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: CampusColors.warning.withOpacity(0.1),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: CampusColors.warning.withOpacity(0.4)),
      ),
      child: Row(
        children: [
          Icon(Icons.wifi_off_rounded, size: 16, color: CampusColors.warning),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'رفع الملفات يتطلب اتصالاً بالإنترنت',
              style: Theme.of(context)
                  .textTheme
                  .bodySmall
                  ?.copyWith(color: CampusColors.warning),
            ),
          ),
        ],
      ),
    );
  }
}

class _ErrorBanner extends StatelessWidget {
  const _ErrorBanner({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: CampusColors.error.withOpacity(0.1),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: CampusColors.error.withOpacity(0.4)),
      ),
      child: Row(
        children: [
          Icon(Icons.error_outline_rounded, size: 16, color: CampusColors.error),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: Theme.of(context)
                  .textTheme
                  .bodySmall
                  ?.copyWith(color: CampusColors.error),
            ),
          ),
        ],
      ),
    );
  }
}
