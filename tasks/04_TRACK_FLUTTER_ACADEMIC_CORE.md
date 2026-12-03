# Track 04 — مهندس الوحدة الأكاديمية والتطبيق الموحد (`academic` + `campuslink_app`)

- **المرحلة التنافسية**: الموجة 2 (بعد جاهزية عقود Track 03، أو بالتوازي مع بناء واجهات Mock محلية)
- **المجلدات المملوكة حصرياً (Write Access)**:
  - `packages/academic/**` (`campuslink_academic`)
  - `apps/campuslink_app/**` (`campuslink_app` — الغلاف الرئيسي، المصادقة، التوجيه `GoRouter`, والإشعارات)
- **المجلدات المحظورة (Read-Only / ممنوع التعديل)**:
  - `supabase/**`, `backend/**`, `packages/core/**`, `packages/design_system/**`, `packages/local_storage/**`, `packages/ai_tutor/**`, `packages/resources/**`, `packages/community/**`

---

## 1. الهدف الهندسي للمسار

بناء التطبيق الموحد **`apps/campuslink_app`** (Android + Web Responsive) وحزمة النواة الأكاديمية **`packages/academic`** وفق معمارية **Clean Architecture (Presentation → Domain → Data)** وباعتماد كامل على **Offline-First (Drift Single Source of Truth)**:
1. نظام المصادقة عبر Supabase Auth (**التسجيل بأي بريد إلكتروني عادي** + إعداد الملف الشخصي Onboarding + عرض شارة التوثيق الجامعي التلقائي إن وُجدت).
2. إدارة المقررات الدراسية والتسجيل فيها (`courses` & `enrollments`).
3. الجدول الدراسي الأسبوعي واليومي التفاعلي مع كشف تعارض الأوقات محلياً (`schedules`).
4. إدارة الواجبات والمشاريع والاختبارات وتتبع نسبة الإنجاز (`assignments`, `exams`, `task_status`).
5. نظام التنبيهات الذكية المجدولة محلياً (تعمل دون إنترنت) + ربط إشعارات **Firebase Cloud Messaging (FCM)**.
6. الهيكل الرئيسي للتوجيه (`GoRouter`) الذي يربط بين جميع الميزات مع دعم الروابط العميقة (`Deep Linking`) والويب.

---

## 2. هيكل الحزمة والتطبيق المطلوب

```text
packages/academic/
├── pubspec.yaml
├── lib/
│   ├── campuslink_academic.dart     # يصدر المسارات والشاشات ومزودات Riverpod فقط
│   └── src/
│       ├── domain/                  # Entities, Repository Interfaces, UseCases (كشف تعارض الجدول، حساب الإنجاز)
│       ├── data/                    # Drift + Supabase Repositories (تقرأ من Drift وتكتب عبر OutboxSyncEngine)
│       └── presentation/            # Riverpod Notifiers + Screens (Dashboard, Schedule, Assignments, Exams, Courses)
└── test/

apps/campuslink_app/
├── pubspec.yaml
├── lib/
│   ├── main.dart
│   ├── app.dart                     # MaterialApp.router + CampusTheme + Localization (ar/en RTL/LTR)
│   ├── routing/                     # GoRouter + Auth Guards + ShellRoute (ResponsiveScaffold)
│   ├── auth/                        # Login, SignUp (أي بريد عادي), Email Verification, Onboarding (اختيار الجامعة/المدرسة والكلية)
│   └── notifications/               # LocalNotificationsScheduler + FcmService
└── test/
```

---

## 3. المتطلبات الوظيفية الدقيقة

1. **سياسة التسجيل والـ Onboarding**:
   - لا تمنع أي بريد إلكتروني (Gmail, Yahoo, Outlook, إلخ) في نموذج التسجيل.
   - بعد تسجيل الدخول لأول مرة، إذا كان `profile.universityId == null`، وجّه المستخدم إلى شاشة Onboarding لاختيار نوع المؤسسة (جامعة / معهد / مدرسة ثانوية)، ثم المؤسسة والكلية والسنة الدراسية.
   - اعرض شارة موثّقة خضراء (`Verified Student`) إذا كان `profile.isUniversityVerified == true`.
2. **قراءة وكتابة Offline-First صارمة**:
   - تُمنع شاشات الواجهة من استدعاء Supabase مباشرة للقراءة! تقرأ جميع المزودات من `Streams` قاعدة **Drift** في `campuslink_local_storage`، وتتم الكتابة عبر `OutboxSyncEngine.enqueueMutation(...)`.
3. **التكامل النظيف مع المسارات `05` و `06`**:
   - صمّم `routing/app_router.dart` بحيث يدمج مسارات `campuslink_ai_tutor`, `campuslink_resources`, و `campuslink_community` بشكل معياري (Modular Routes) داخل `ResponsiveScaffold` (5 تبويبات رئيسية: الرئيسية/الأكاديمي، المساعد الذكي، الموارد، المجتمع، الملف الشخصي).

---

## 4. المهام المطلوبة بالترتيب (Checklist)

- [ ] بناء طبقة `domain` في `packages/academic` (الكيانات، واجهات المستودعات، وحالات الاستخدام شاملة كشف تعارض مواعيد المحاضرات)
- [ ] بناء طبقة `data` في `packages/academic` مرتبطة بجداول Drift وطابور `OutboxSyncEngine`
- [ ] بناء شاشات `presentation` المتجاوبة (لوحة اليوم الدراسي، الجدول الأسبوعي الشبكي واليومي، قائمة الواجبات والاختبارات وشريط الإنجاز، إدارة المقررات)
- [ ] بناء `apps/campuslink_app/lib/auth/` (التسجيل بأي بريد، الدخول، استعادة كلمة المرور، وشاشة Onboarding)
- [ ] بناء خدمة التنبيهات المحلية المجدولة قبل المحاضرات والتسليمات + تهيئة FCM
- [ ] إعداد `GoRouter` ودعم اللغتين العربية (`RTL`) والإنجليزية (`LTR`)
- [ ] كتابة اختبارات الوحدة والـ Widget للحالات الأكاديمية وتدفق التسجيل دون إنترنت

---

## 5. Prompt جاهز للنسخ والتشغيل لهذا النموذج

```text
أنت مهندس الوحدة الأكاديمية والتطبيق الموحد المسؤول عن المسار Track 04 في مشروع CampusLink v2.0.
اقرأ أولاً الملفات التالية بعناية:
1. PLAN.md
2. tasks/00_MASTER_ORCHESTRATION.md
3. tasks/03_TRACK_FLUTTER_FOUNDATION_OFFLINE.md (لمعرفة الحزم التأسيسية التي ستستوردها)
4. tasks/04_TRACK_FLUTTER_ACADEMIC_CORE.md

مهمتك: بناء حزمة packages/academic والتطبيق الرئيسي apps/campuslink_app وفق Clean Architecture و Offline-First.
التزم بصرامة بملكية الملفات المخصصة لك فقط (packages/academic/** و apps/campuslink_app/**).
تأكد أن التسجيل متاح لأي بريد إلكتروني عادي مع دعم التوثيق الجامعي التلقائي الاختياري، وأن جميع القراءات والكتابات الأكاديمية تمر عبر Drift و OutboxSyncEngine لتعمل 100% دون إنترنت.
```
