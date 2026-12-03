import 'package:flutter/widgets.dart';

/// Bilingual Arabic (RTL) & English (LTR) strings for the Resource Hub package.
class ResourcesStrings {
  const ResourcesStrings._(this.isArabic);

  factory ResourcesStrings.of(BuildContext context) {
    final locale = Localizations.maybeLocaleOf(context);
    final isRtl = Directionality.maybeOf(context) == TextDirection.rtl;
    return ResourcesStrings._(locale?.languageCode == 'ar' || isRtl);
  }

  final bool isArabic;
  String get languageCode => isArabic ? 'ar' : 'en';

  String get hubTitle => isArabic ? 'مكتبة الموارد والملخصات' : 'Resource Hub';
  String get offlineLibraryTitle =>
      isArabic ? 'الملفات المحفوظة أوفلاين' : 'Offline Library';
  String get searchHint => isArabic
      ? 'ابحث في الملخصات، المراجع، أو المواد...'
      : 'Search summaries, past exams, or courses...';
  String get allCategories => isArabic ? 'الكل' : 'All';
  String get sortNewest => isArabic ? 'الأحدث' : 'Newest';
  String get sortTopRated => isArabic ? 'الأعلى تقييماً' : 'Top Rated';
  String get sortMostDownloaded =>
      isArabic ? 'الأكثر تحميلاً' : 'Most Downloaded';
  String get uploadResource => isArabic ? 'رفع ملخص جديد' : 'Upload Resource';
  String get offlineBanner => isArabic
      ? 'أنت غير متصل بالإنترنت — يمكنك تصفح وفتح الملفات المحمّلة في مكتبتك المحلية.'
      : 'You are offline — open your saved files from the Offline Library.';
  String get openOfflineLibrary =>
      isArabic ? 'المكتبة المحلية' : 'Offline Library';
  String get emptyResourcesTitle =>
      isArabic ? 'لا توجد موارد مطابقة' : 'No matching resources';
  String get emptyResourcesMessage => isArabic
      ? 'جرّب تغيير البحث أو كن أول من يشارك ملخصاً لزملائك في الجامعة.'
      : 'Try adjusting your search or be the first to share a summary with your university.';
  String get emptyOfflineTitle =>
      isArabic ? 'لا توجد ملفات محفوظة دون إنترنت' : 'No offline files yet';
  String get emptyOfflineMessage => isArabic
      ? 'قم بتحميل أي ملخص أو مرجع من مكتبة الموارد لقراءته في أي وقت بدون إنترنت.'
      : 'Download any summary or reference from Resource Hub to read it offline anytime.';
  String get downloadForOffline =>
      isArabic ? 'تحميل للقراءة دون إنترنت' : 'Download for Offline';
  String get savedOfflineBadge =>
      isArabic ? 'متاح دون إنترنت' : 'Available Offline';
  String get openOfflineFile =>
      isArabic ? 'فتح النسخة المحلية' : 'Open Offline Copy';
  String get removeOffline => isArabic ? 'حذف من الجهاز' : 'Remove Offline';
  String get ratingsHeader =>
      isArabic ? 'التقييمات والمراجعات' : 'Ratings & Reviews';
  String get addRating => isArabic ? 'أضف تقييمك' : 'Rate this Resource';
  String get reviewHint => isArabic
      ? 'اكتب ملاحظتك المختصرة عن جودة الملخص (اختياري)'
      : 'Share a short review about this summary (optional)';
  String get submitRating => isArabic ? 'إرسال التقييم' : 'Submit Rating';
  String get reportResource => isArabic ? 'الإبلاغ عن ملف' : 'Report Resource';
  String get reportReasonHint => isArabic
      ? 'مثال: محتوى غير دقيق، ملف تالف، حقوق نشر'
      : 'e.g. Inaccurate notes, broken file, copyright issue';
  String get submitReport => isArabic ? 'إرسال البلاغ' : 'Submit Report';
  String get cancel => isArabic ? 'إلغاء' : 'Cancel';
  String get titleLabel =>
      isArabic ? 'عنوان الملخص أو المرجع' : 'Resource Title';
  String get descriptionLabel =>
      isArabic ? 'الوصف (اختياري)' : 'Description (optional)';
  String get courseLabel =>
      isArabic ? 'اسم المقرر (اختياري)' : 'Course Name (optional)';
  String get fileNameLabel => isArabic ? 'اسم الملف' : 'File Name';
  String get categoryLabel => isArabic ? 'التصنيف' : 'Category';
  String get publishNow => isArabic ? 'نشر الملف' : 'Publish Resource';
  String get offlineUploadDisabled => isArabic
      ? 'يتطلب رفع الملفات اتصالاً بالإنترنت.'
      : 'Uploading resources requires an internet connection.';
  String get downloadedSuccess => isArabic
      ? 'تم حفظ الملف للقراءة دون إنترنت.'
      : 'Saved for offline reading.';
  String get ratingSubmitted =>
      isArabic ? 'تم حفظ تقييمك بنجاح.' : 'Your rating has been saved.';
  String get reportSubmitted => isArabic
      ? 'تم استلام البلاغ وسيراجعه المشرفون.'
      : 'Report submitted to moderators.';
  String get downloadsLabel => isArabic ? 'تحميل' : 'downloads';
  String get offlineViewerTitle =>
      isArabic ? 'معاينة الملف المحفوظ' : 'Offline File Ready';
  String get close => isArabic ? 'إغلاق' : 'Close';
}
