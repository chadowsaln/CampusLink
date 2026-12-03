# Track 06 — مهندس مكتبة الموارد والمجموعات والمجتمع (`resources` + `community`)

- **المرحلة التنافسية**: الموجة 2 (يعمل بالتوازي الكامل مع المسارين `04` و `05`)
- **المجلدات المملوكة حصرياً (Write Access)**:
  - `packages/resources/**` (`campuslink_resources`)
  - `packages/community/**` (`campuslink_community`)
- **المجلدات المحظورة (Read-Only / ممنوع التعديل)**:
  - جميع المجلدات الأخرى خارج `packages/resources/**` و `packages/community/**`

---

## 1. الهدف الهندسي للمسار

بناء الوحدات التعاونية والاجتماعية الثلاث لمنصة **CampusLink v2.0** في حزمتين معياريتين مستقلتين مع التزام صارم بعزل الجامعات (`university_id`) وسياسة العمل دون إنترنت:
1. **`packages/resources` (Resource Hub — مكتبة الموارد والملخصات)**:
   - استعراض، بحث متقدم، ورفع الملخصات والكتب والامتحانات السابقة مصنّفة حسب الجامعة، الكلية، المقرر، والفئة (`resource_categories`).
   - الوصول الآمن عبر **روابط موقّعة (`Signed URLs`)** من Bucket `resources`، مع ميزة **التحميل للقراءة دون إنترنت** (`LocalDownloadedResources` في Drift).
   - نظام التقييم (`1-5 نجوم` + مراجعة نصية) والإبلاغ عن الملفات المخالفة.
2. **`packages/community` (Study Groups + Campus Community)**:
   - **مجموعات الدراسة (`Study Groups`)**: إنشاء مجموعات للمقررات (عامة أو خاصة برمز دعوة `invite_code`)، إدارة صلاحيات المشرفين والأعضاء (`admin`, `moderator`, `member`)، والمحادثات الفورية عبر **Supabase Realtime** مع أرشفة الرسائل السابقة محلياً للقراءة أوفلاين.
   - **ساحة الحرم الجامعي (`Campus Community`)**: الإعلانات الرسمية الموثقة (`announcements`)، دليل الأنشطة والفعاليات (`events`)، منشورات الطلاب والتعليقات والتفاعلات (`posts`, `comments`, `reactions`)، دعم **المسودات المحلية دون إنترنت (`LocalPostDrafts`)**، ونظام البلاغات والإشراف (`reports`).

---

## 2. هيكل الحزمتين المطلوب

```text
packages/resources/
├── pubspec.yaml
├── lib/
│   ├── campuslink_resources.dart    # يصدر resourcesRoutes + الشاشات والمزودات العامة
│   └── src/
│       ├── domain/                  # ResourceItem, ResourceCategory, ResourceRating, Repositories
│       ├── data/                    # Supabase Storage (Signed URLs) + Offline File Cache + Drift
│       └── presentation/            # ResourceHubScreen, ResourceDetailScreen, UploadResourceSheet, OfflineLibraryScreen
└── test/

packages/community/
├── pubspec.yaml
├── lib/
│   ├── campuslink_community.dart    # يصدر communityRoutes + الشاشات والمزودات العامة
│   └── src/
│       ├── domain/                  # StudyGroup, ChatMessage, Post, Comment, CampusEvent, Announcement, Report
│       ├── data/                    # Supabase Realtime Chat + Posts/Events Repo + LocalPostDrafts & CachedMessages
│       └── presentation/
│           ├── groups/              # StudyGroupsListScreen, GroupChatScreen, GroupMembersSheet
│           ├── feed/                # CampusFeedScreen, PostDetailScreen, CreatePostScreen (يدعم الحفظ كمسودة Offline)
│           ├── events/              # AnnouncementsBanner, CampusEventsScreen
│           └── moderation/          # ReportContentDialog, ModeratorQueueScreen
└── test/
```

---

## 3. سياسات الأمان والعمل دون إنترنت الملزمة

1. **عزل المؤسسة التعليمية (`university_id`)**:
   - تفترض الواجهة دائماً فلترة الموارد والمجموعات والمنشورات والفعاليات حسب `university_id` الخاص بالطالب (إلى جانب الحماية الإجبارية عبر سياسات `RLS` في قاعدة البيانات).
2. **سلوك عدم الاتصال بالإنترنت (Offline Policy — راجع القسم 7 في `PLAN.md`)**:
   - **الملخصات المنزّلة**: تُحفظ محلياً (على نظام ملفات Android أو IndexedDB/Cache على الويب) ويُسجّل مسارها في جدول `LocalDownloadedResources` بقاعدة Drift لتفتح فوراً دون إنترنت.
   - **المحادثات السابقة**: تُعرض الرسائل المخزنة مؤقتاً في `LocalCachedMessages` للقراءة، بينما يتطلب إرسال رسالة جديدة اتصالاً فعلياً مع إظهار مؤشر حالة واضح.
   - **منشورات المجتمع**: إذا انقطع الاتصال أثناء كتابة منشور، يُحفظ في `LocalPostDrafts` وتظهر شارة لإرساله فور عودة الإنترنت.
3. **نظام البلاغات والإشراف**:
   - توفير زر إبلاغ موحّد (`ReportContentDialog`) على كل منشور، تعليق، ملف ملخص، أو رسالة مجموعة، يُرسل إلى جدول `reports`.
   - إذا كان دور المستخدم `moderator` أو `university_admin`، تظهر له شاشة مراجعة البلاغات (`ModeratorQueueScreen`).

---

## 4. المهام المطلوبة بالترتيب (Checklist)

- [ ] بناء حزمة `packages/resources` كاملة (Domain, Data مع Signed URLs والتحميل المحلي Offline, Presentation متجاوبة، واختبارات الوحدة)
- [ ] بناء وحدة `Study Groups & Realtime Chat` داخل `packages/community` مع إدارة الأدوار ورمز الدعوة وأرشفة الرسائل محلياً
- [ ] بناء وحدة `Campus Community` داخل `packages/community` (الإعلانات، الفعاليات، ساحة المنشورات والتعليقات والتفاعلات، ومسودات المنشورات أوفلاين)
- [ ] بناء نافذة البلاغات الموحدة ولوحة المشرفين المبسطة
- [ ] التحقق من عمل كافة الشاشات باللغتين العربية (`RTL`) والإنجليزية (`LTR`) وعلى الجوال والويب مع اختبارات شاملة

---

## 5. Prompt جاهز للنسخ والتشغيل لهذا النموذج

```text
أنت مهندس مكتبة الموارد والمجموعات والمجتمع المسؤول عن المسار Track 06 في مشروع CampusLink v2.0.
اقرأ أولاً الملفات التالية بعناية:
1. PLAN.md
2. tasks/00_MASTER_ORCHESTRATION.md
3. tasks/01_TRACK_DATABASE_SUPABASE.md (لمعرفة جداول الموارد والمجموعات والمجتمع)
4. tasks/03_TRACK_FLUTTER_FOUNDATION_OFFLINE.md (لمعرفة الحزم التأسيسية المشتركة)
5. tasks/06_TRACK_FLUTTER_COMMUNITY_RESOURCES.md

مهمتك: بناء حزمتي packages/resources و packages/community بالكامل وفق Clean Architecture مع دعم Android و Web والاتجاهين RTL/LTR.
التزم بصرامة بملكية الملفات المخصصة لك فقط (packages/resources/** و packages/community/**) ولا تستورد حزمتي academic أو ai_tutor مباشرة.
تأكد من دعم قراءة الملخصات المحمّلة دون إنترنت، وعرض سجل المحادثات السابق، وحفظ مسودات المنشورات محلياً عند انقطاع الإنترنت، مع كتابة اختبارات الحزمتين.
```
