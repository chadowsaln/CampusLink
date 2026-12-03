import 'package:flutter/widgets.dart';

/// Lightweight ar/en strings for the academic module.
///
/// The app shell owns the global localization setup; passing the current locale
/// through [AcademicStrings.of] keeps the package self-contained without a
/// second generated-l10n pipeline.
class AcademicStrings {
  const AcademicStrings(this.languageCode);

  final String languageCode;

  bool get isArabic => languageCode == 'ar';

  static AcademicStrings of(BuildContext context) =>
      AcademicStrings(Localizations.localeOf(context).languageCode);

  String _t(String arabic, String english) => isArabic ? arabic : english;

  // Navigation & screens.
  String get dashboard => _t('الرئيسية', 'Home');
  String get schedule => _t('الجدول الدراسي', 'Schedule');
  String get assignments => _t('الواجبات', 'Assignments');
  String get exams => _t('الاختبارات', 'Exams');
  String get courses => _t('المقررات', 'Courses');

  // Dashboard.
  String get nextClass => _t('المحاضرة القادمة', 'Next class');
  String get noUpcomingClass => _t('لا توجد محاضرات قادمة', 'No upcoming classes');
  String get todayAgenda => _t('جدول اليوم', 'Today\'s agenda');
  String get noClassesToday => _t('لا توجد محاضرات اليوم', 'No classes today');
  String get thisWeek => _t('هذا الأسبوع', 'This week');
  String get completionRate => _t('نسبة الإنجاز', 'Completion');
  String get tasksCompleted => _t('مكتملة', 'completed');
  String get tasksRemaining => _t('متبقية', 'remaining');
  String get viewAll => _t('عرض الكل', 'View all');
  String get goodMorning => _t('صباح الخير', 'Good morning');
  String get goodAfternoon => _t('مساء الخير', 'Good afternoon');
  String get offlineBanner =>
      _t('أنت غير متصل. كل التعديلات محفوظة وستُزامن تلقائياً.',
          'You are offline. Changes are saved and will sync automatically.');

  // Tasks.
  String get noAssignments =>
      _t('لا توجد واجبات بعد', 'No assignments yet');
  String get noExams => _t('لا توجد اختبارات قادمة', 'No exams scheduled');
  String get noCourses => _t('لم تسجّل أي مقرر بعد', 'You have not enrolled in any course yet');
  String get overdue => _t('متأخر', 'Overdue');
  String get completed => _t('مكتمل', 'Completed');
  String get inProgress => _t('قيد التنفيذ', 'In progress');
  String get todo => _t('غير مكتمل', 'To do');
  String get markComplete => _t('وضع علامة مكتمل', 'Mark completed');
  String get markIncomplete => _t('إلغاء الإكمال', 'Mark incomplete');
  String get progress => _t('التقدم', 'Progress');
  String get dueToday => _t('اليوم', 'Today');
  String get dueTomorrow => _t('غداً', 'Tomorrow');
  String get dueInDays => _t('بعد', 'In');
  String get days => _t('يوم', 'day(s)');
  String get dueDate => _t('تاريخ التسليم', 'Due date');
  String get priority => _t('الأولوية', 'Priority');
  String get weight => _t('الوزن النسبي', 'Weight %');
  String get estimatedMinutes => _t('الوقت المتوقع (دقيقة)', 'Estimated minutes');
  String get description => _t('الوصف', 'Description');
  String get title => _t('العنوان', 'Title');

  // Exams.
  String get examType => _t('نوع الاختبار', 'Exam type');
  String get quiz => _t('اختبار قصير', 'Quiz');
  String get midterm => _t('نصفي', 'Midterm');
  String get finalExam => _t('نهائي', 'Final');
  String get practical => _t('عملي', 'Practical');
  String get examDate => _t('موعد الاختبار', 'Exam date');
  String get duration => _t('المدة (دقيقة)', 'Duration (minutes)');
  String get seatNumber => _t('رقم الجلوس', 'Seat number');
  String get syllabusNotes => _t('ملاحظات المنهج', 'Syllabus notes');
  String get location => _t('المكان', 'Location');

  // Schedule.
  String get addSlot => _t('إضافة محاضرة', 'Add class');
  String get day => _t('اليوم', 'Day');
  String get startTime => _t('وقت البداية', 'Start time');
  String get endTime => _t('وقت النهاية', 'End time');
  String get sessionType => _t('نوع المحاضرة', 'Session type');
  String get lecture => _t('محاضرة', 'Lecture');
  String get lab => _t('معمل', 'Lab');
  String get section => _t('سكشن', 'Section');
  String get online => _t('أونلاين', 'Online');
  String get noSchedule => _t('جدولك فارغ. أضف أول محاضرة.',
      'Your schedule is empty. Add your first class.');
  String get weeklyView => _t('أسبوعي', 'Week');
  String get dailyView => _t('يومي', 'Day');
  String get conflictTitle => _t('تعارض في المواعيد', 'Schedule conflict');
  String conflictMessage(String withCourse) => _t(
        'يتعارض هذا الموعد مع: $withCourse',
        'This time overlaps with: $withCourse',
      );

  // Courses.
  String get addCourse => _t('تسجيل مقرر', 'Enroll in course');
  String get browseCatalogue => _t('استعراض مقررات الجامعة', 'Browse catalogue');
  String get customCourse => _t('مقرر غير مدرج', 'Custom course');
  String get courseName => _t('اسم المقرر', 'Course name');
  String get courseCode => _t('كود المقرر', 'Course code');
  String get creditHours => _t('الساعات المعتمدة', 'Credit hours');
  String get instructor => _t('أستاذ المادة', 'Instructor');
  String get archive => _t('أرشفة', 'Archive');
  String get unarchive => _t('استعادة', 'Restore');
  String get color => _t('اللون', 'Color');
  String get enroll => _t('تسجيل', 'Enroll');
  String get enrolled => _t('مسجّل', 'Enrolled');
  String get archivedCourses => _t('المقررات المؤرشفة', 'Archived courses');
  String get activeCourses => _t('المقررات الحالية', 'Current courses');
  String get searchCourses => _t('ابحث بالاسم أو الكود', 'Search by name or code');

  // Common.
  String get search => _t('بحث', 'Search');
  String get cancel => _t('إلغاء', 'Cancel');
  String get save => _t('حفظ', 'Save');
  String get delete => _t('حذف', 'Delete');
  String get edit => _t('تعديل', 'Edit');
  String get add => _t('إضافة', 'Add');
  String get retry => _t('إعادة المحاولة', 'Retry');
  String get somethingWentWrong =>
      _t('حدث خطأ. حاول مرة أخرى.', 'Something went wrong. Try again.');
  String get requiredField => _t('هذا الحقل مطلوب', 'This field is required');
  String get invalidTime => _t('وقت النهاية يجب أن يكون بعد البداية',
      'End time must be after start time');
  String get saved => _t('تم الحفظ', 'Saved');
  String get deleted => _t('تم الحذف', 'Deleted');
  String get selectCourse => _t('اختر المقرر', 'Select course');
  String get noCourse => _t('بدون مقرر', 'No course');

  String weekday(int weekday) {
    const arabic = <String>[
      'الاثنين',
      'الثلاثاء',
      'الأربعاء',
      'الخميس',
      'الجمعة',
      'السبت',
      'الأحد',
    ];
    const english = <String>[
      'Monday',
      'Tuesday',
      'Wednesday',
      'Thursday',
      'Friday',
      'Saturday',
      'Sunday',
    ];
    final index = (weekday - 1).clamp(0, 6);
    return isArabic ? arabic[index] : english[index];
  }

  String weekdayShort(int weekday) {
    const arabic = <String>['إث', 'ثل', 'أر', 'خم', 'جم', 'سب', 'أح'];
    const english = <String>['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    final index = (weekday - 1).clamp(0, 6);
    return isArabic ? arabic[index] : english[index];
  }
}
