import 'package:flutter/widgets.dart';

/// Bilingual Arabic (RTL) & English (LTR) strings for Study Groups & Campus Community.
class CommunityStrings {
  const CommunityStrings._(this.isArabic);

  factory CommunityStrings.of(BuildContext context) {
    final locale = Localizations.maybeLocaleOf(context);
    final isRtl = Directionality.maybeOf(context) == TextDirection.rtl;
    return CommunityStrings._(locale?.languageCode == 'ar' || isRtl);
  }

  final bool isArabic;

  String get communityTitle =>
      isArabic ? 'مجتمع الحرم الجامعي' : 'Campus Community';
  String get studyGroupsTitle => isArabic ? 'مجموعات الدراسة' : 'Study Groups';
  String get eventsTitle => isArabic ? 'الفعاليات والأنشطة' : 'Campus Events';
  String get moderationTitle =>
      isArabic ? 'لوحة الإشراف والبلاغات' : 'Moderation Queue';
  String get createPostTitle => isArabic ? 'منشور جديد' : 'Create Post';
  String get postDetailTitle => isArabic ? 'تفاصيل المنشور' : 'Post Discussion';
  String get announcementsTitle =>
      isArabic ? 'إعلانات رسمية' : 'Official Announcements';
  String get newPost => isArabic ? 'منشور جديد' : 'New Post';
  String get createGroup => isArabic ? 'إنشاء مجموعة' : 'Create Group';
  String get joinWithCode =>
      isArabic ? 'انضمام برمز دعوة' : 'Join by Invite Code';
  String get inviteCodeLabel => isArabic ? 'رمز الدعوة' : 'Invite Code';
  String get groupNameLabel => isArabic ? 'اسم المجموعة' : 'Group Name';
  String get descriptionLabel =>
      isArabic ? 'الوصف (اختياري)' : 'Description (optional)';
  String get privateGroupLabel =>
      isArabic ? 'مجموعة خاصة (برمز دعوة)' : 'Private group (invite code)';
  String get join => isArabic ? 'انضمام' : 'Join';
  String get members => isArabic ? 'الأعضاء' : 'Members';
  String get groupMembersTitle =>
      isArabic ? 'أعضاء المجموعة والصلاحيات' : 'Group Members & Roles';
  String get promoteModerator =>
      isArabic ? 'ترقية إلى مشرف' : 'Promote to Moderator';
  String get demoteMember => isArabic ? 'تحويل إلى عضو' : 'Set as Member';
  String get muteHour => isArabic ? 'كتم لمدة ساعة' : 'Mute 1 Hour';
  String get unmute => isArabic ? 'إلغاء الكتم' : 'Unmute';
  String get remove => isArabic ? 'إزالة' : 'Remove';
  String get mutedBadge => isArabic ? 'مكتوم' : 'Muted';
  String get chatOfflineBanner => isArabic
      ? 'وضع عدم الاتصال — يمكنك قراءة الرسائل السابقة المحفوظة محلياً؛ إرسال رسالة جديدة يتطلب اتصالاً بالإنترنت.'
      : 'Offline mode — browsing cached chat history. Reconnect to send new messages.';
  String get messageHint =>
      isArabic ? 'اكتب رسالتك للمجموعة...' : 'Type a message...';
  String get offlineSendDisabled =>
      isArabic ? 'غير متصل — الإرسال معطّل' : 'Offline — sending disabled';
  String get emptyGroupsTitle =>
      isArabic ? 'لا توجد مجموعات دراسية بعد' : 'No study groups yet';
  String get emptyGroupsMessage => isArabic
      ? 'أنشئ مجموعة لمقررك الدراسي أو انضم برمز دعوة لزملائك.'
      : 'Create a group for your course or join with a classmate invite code.';
  String get emptyFeedTitle =>
      isArabic ? 'الساحة هادئة الآن' : 'No campus posts yet';
  String get emptyFeedMessage => isArabic
      ? 'شارك سؤالاً أو تجربة أو نصيحة دراسية مع طلاب جامعتك.'
      : 'Share a study tip, question, or campus update with your university.';
  String get emptyEventsTitle =>
      isArabic ? 'لا توجد فعاليات قادمة' : 'No upcoming events';
  String get emptyEventsMessage => isArabic
      ? 'ستظهر هنا الندوات والمسابقات والأنشطة الجامعية.'
      : 'Workshops, seminars, and student club events will appear here.';
  String get emptyReportsTitle =>
      isArabic ? 'لا توجد بلاغات معلّقة' : 'Moderation queue is clear';
  String get emptyReportsMessage => isArabic
      ? 'كل البلاغات في جامعتك تمت مراجعتها.'
      : 'All reports for your university have been reviewed.';
  String get draftsBannerTitle =>
      isArabic ? 'مسودات محفوظة دون إنترنت' : 'Offline Drafts Saved';
  String get publishDraft => isArabic ? 'نشر الآن' : 'Publish Now';
  String get saveAsDraft =>
      isArabic ? 'حفظ كمسودة محلية' : 'Save as Local Draft';
  String get publishPost => isArabic ? 'نشر المنشور' : 'Publish Post';
  String get postTitleLabel => isArabic ? 'عنوان المنشور' : 'Post Title';
  String get postBodyLabel => isArabic ? 'محتوى المنشور' : 'Write your post...';
  String get tagsLabel =>
      isArabic ? 'الوسوم (مفصولة بفاصلة)' : 'Tags (comma-separated)';
  String get offlineDraftNotice => isArabic
      ? 'أنت غير متصل — سيتم حفظ منشورك كمسودة محلية ونشره فور عودة الإنترنت.'
      : 'You are offline — your post will be saved locally as a draft ready to publish once online.';
  String get draftSavedToast => isArabic
      ? 'تم حفظ المسودة محلياً دون إنترنت.'
      : 'Draft saved locally for offline use.';
  String get commentHint => isArabic ? 'أضف تعليقاً...' : 'Write a comment...';
  String get commentsHeader => isArabic ? 'التعليقات' : 'Comments';
  String get reportContent => isArabic ? 'إبلاغ عن محتوى' : 'Report Content';
  String get reportReasonLabel => isArabic ? 'سبب البلاغ' : 'Reason';
  String get reportDetailsLabel =>
      isArabic ? 'تفاصيل إضافية (اختياري)' : 'Additional details (optional)';
  String get submitReport => isArabic ? 'إرسال البلاغ' : 'Submit Report';
  String get reportSentToast => isArabic
      ? 'تم إرسال البلاغ لفريق الإشراف.'
      : 'Report submitted to moderators.';
  String get cancel => isArabic ? 'إلغاء' : 'Cancel';
  String get officialBadge => isArabic ? 'رسمي' : 'Official';
  String get resolve => isArabic ? 'تم الحل' : 'Resolve';
  String get dismiss => isArabic ? 'رفض' : 'Dismiss';
  String get markReviewing => isArabic ? 'قيد المراجعة' : 'Reviewing';
  String get all => isArabic ? 'الكل' : 'All';
  String get moderatorOnlyMessage => isArabic
      ? 'هذه الشاشة مخصصة للمشرفين ومديري الجامعة فقط.'
      : 'This screen is restricted to university moderators and administrators.';

  List<String> get reportReasons => isArabic
      ? const <String>[
          'محتوى مسيء أو مضايقة',
          'معلومات أكاديمية مضللة',
          'إعلان مزعج (Spam)',
          'انتهاك الخصوصية أو حقوق النشر',
        ]
      : const <String>[
          'Harassment or abusive language',
          'Misleading academic information',
          'Spam or promotional content',
          'Privacy or copyright violation',
        ];
}
