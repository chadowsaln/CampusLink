# Track 07 — مهندس الجودة والأمان والأتمتة (`CI/CD`, `Security Audit`, `FinOps` & `PRD`)

- **المرحلة التنافسية**: الموجة 1 (إعداد الأنابيب والوثائق وأدوات الفحص) + الموجة 3 (التدقيق الأمني النهائي والتحقق من جاهزية الإطلاق)
- **المجلدات المملوكة حصرياً (Write Access)**:
  - `.github/workflows/**`
  - `scripts/**`
  - `docs/PRD.md`
  - `docs/MVP_READINESS.md`
  - `.gitignore`
- **المجلدات المحظورة (Read-Only / ممنوع التعديل إلا عند تنسيق إصلاح تكاملي معتمد في الموجة 3)**:
  - `supabase/**`, `backend/**`, `apps/**`, `packages/**`

---

## 1. الهدف الهندسي للمسار

ضمان تكامل عمل النماذج الستة الأخرى دون أخطاء، وحماية المنصة أمنياً ومالياً قبل الإطلاق التجريبي (**MVP Beta Launch**):
1. كتابة وثيقة متطلبات المنتج التفصيلية **`docs/PRD.md`** (قصص المستخدمين، رحلة الطالب من التسجيل ببريد عادي حتى التخرج، وحدود خطط `Free / Student Plus / University Enterprise`).
2. بناء خطوط أنابيب **GitHub Actions CI/CD** تفحص تلقائياً كل مسار على حدة عند أي تعديل (`Database RLS CI`, `FastAPI Pytest & Ruff CI`, `Flutter Analyze & Test & Web Build CI`).
3. بناء سكربتات التحقق من العقود المشتركة (`scripts/verify_contracts.py` و `scripts/verify_rls_coverage.py`) للتأكد من عدم نسيان أي جدول بدون `RLS` أو أي مسار API غير متطابق.
4. إعداد دليل المراقبة وضبط تكاليف الذكاء الاصطناعي (**Observability & FinOps**) وقائمة فحص جاهزية الإطلاق **`docs/MVP_READINESS.md`**.

---

## 2. هيكل الملفات المطلوب

```text
.gitignore
.github/
└── workflows/
    ├── ci-database-rls.yml       # يشغّل PostgreSQL 16 + pgvector ويختبر migrations + seed + rls_verification_tests.sql
    ├── ci-backend-fastapi.yml    # يشغّل ruff + mypy + pytest لـ backend/api مع Redis service
    ├── ci-flutter-monorepo.yml   # يشغّل flutter analyze + flutter test لكل الحزم + flutter build web
    └── secret-and-security.yml   # يفحص عدم تسريب أي مفاتيح API داخل المستودع أو حزم Flutter
scripts/
├── verify_rls_coverage.py        # يتأكد برمجياً أن كل CREATE TABLE في supabase/migrations يملك ENABLE ROW LEVEL SECURITY
└── verify_contracts.py           # يتحقق من تطابق مسارات API وأسماء الجداول بين الخلفية وحزم Flutter
docs/
├── PRD.md
└── MVP_READINESS.md
```

---

## 3. المتطلبات الصارمة لفحوصات الأمان والجودة

1. **فحص تسريب الأسرار (`Zero Client Secrets`)**:
   - يجب أن يفشل الـ CI فوراً إذا وُجد أي مفتاح خاص بـ `OpenRouter` أو `OpenAI` أو `SUPABASE_SERVICE_ROLE_KEY` داخل مجلدي `apps/` أو `packages/`.
2. **فحص تغطية `RLS` بنسبة 100% (`scripts/verify_rls_coverage.py`)**:
   - يقرأ السكربت جميع ملفات `supabase/migrations/*.sql`، يستخرج أسماء الجداول الـ 31، ويتحقق من وجود:
     - `ALTER TABLE ... ENABLE ROW LEVEL SECURITY;`
     - سياسة `CREATE POLICY` واحدة على الأقل لكل جدول (باستثناء الجداول المقصورة على `service_role` فقط فتوثق بوضوح).
3. **حوكمة تكاليف الذكاء الاصطناعي (`FinOps` في `docs/MVP_READINESS.md`)**:
   - استعلامات SQL جاهزة لمدير النظام لحساب:
     - إجمالي التكلفة اليومية والشهرية بالدولار (`SUM(estimated_cost_usd)`).
     - أعلى 20 مستخدماً استهلاكاً للـ Tokens لكشف أي إساءة استخدام.
     - متوسط تكلفة الطالب النشط يومياً مقارنة بسعر اشتراك `Student Plus`.

---

## 4. المهام المطلوبة بالترتيب (Checklist)

- [ ] إنشاء `.gitignore` شامل لـ Flutter و Dart و Python و Supabase وملفات البيئة `.env`
- [ ] كتابة `docs/PRD.md` شامل لجميع الوحدات الست ونموذج العمل التجاري ومعايير القبول
- [ ] كتابة `scripts/verify_rls_coverage.py` و `scripts/verify_contracts.py` بلغة Python قياسية (دون مكتبات خارجية معقدة)
- [ ] بناء ملفات `.github/workflows/*.yml` الأربعة مع استخدام Caching لتسريع البناء
- [ ] كتابة `docs/MVP_READINESS.md` متضمناً قائمة التدقيق الأمني واستعلامات مراقبة التكاليف (`FinOps`) وخطوات الإطلاق التجريبي المغلق

---

## 5. Prompt جاهز للنسخ والتشغيل لهذا النموذج

```text
أنت مهندس الجودة والأمان والـ CI/CD المسؤول عن المسار Track 07 في مشروع CampusLink v2.0.
اقرأ أولاً الملفات التالية بعناية:
1. PLAN.md
2. tasks/00_MASTER_ORCHESTRATION.md
3. tasks/07_TRACK_QA_SECURITY_DEVOPS.md

مهمتك: إنشاء .gitignore وملفات .github/workflows/** وسكربتات الفحص الآلي في scripts/** وتوثيق docs/PRD.md و docs/MVP_READINESS.md.
التزم بصرامة بملكية الملفات المخصصة لك فقط ولا تعدّل كود المسارات الأخرى.
تأكد أن سكربتات التحقق وخطوط CI تكتشف تلقائياً أي جدول بدون RLS أو أي مفتاح سري مسرب داخل كود العميل.
```
