/**
 * CampusLink v2.0 — Automated Firestore & Storage Security Rules Verification Suite
 *
 * Run via:
 *   cd firebase/tests && npm install && npm test
 */

import { readFileSync } from "node:fs";
import { after, before, beforeEach, describe, it } from "node:test";
import {
  assertFails,
  assertSucceeds,
  initializeTestEnvironment,
} from "@firebase/rules-unit-testing";
import { doc, getDoc, serverTimestamp, setDoc, updateDoc, deleteDoc } from "firebase/firestore";
import { ref, uploadBytes, getBytes } from "firebase/storage";

const PROJECT_ID = "campuslink-rules-test";
const UNI_1 = "11111111-1111-4111-8111-111111111101";
const UNI_2 = "11111111-1111-4111-8111-111111111102";

const USER_A = "uid_student_gmail_uni1";
const USER_B = "uid_student_verified_uni1";
const USER_C = "uid_student_verified_uni2";
const MOD_U1 = "uid_moderator_uni1";

let testEnv;

before(async () => {
  testEnv = await initializeTestEnvironment({
    projectId: PROJECT_ID,
    firestore: {
      rules: readFileSync(new URL("../firestore.rules", import.meta.url), "utf8"),
      host: "127.0.0.1",
      port: 8080,
    },
    storage: {
      rules: readFileSync(new URL("../storage.rules", import.meta.url), "utf8"),
      host: "127.0.0.1",
      port: 9199,
    },
  });
});

after(async () => {
  if (testEnv) await testEnv.cleanup();
});

beforeEach(async () => {
  await testEnv.clearFirestore();
  await testEnv.clearStorage();

  await testEnv.withSecurityRulesDisabled(async (ctx) => {
    const db = ctx.firestore();
    await setDoc(doc(db, "universities", UNI_1), {
      id: UNI_1,
      name: "Cairo University",
      is_active: true,
      allowed_domains: ["cu.edu.eg", "fci.cu.edu.eg"],
    });
    await setDoc(doc(db, "universities", UNI_2), {
      id: UNI_2,
      name: "King Saud University",
      is_active: true,
      allowed_domains: ["ksu.edu.sa"],
    });
    await setDoc(doc(db, "profiles", USER_A), {
      id: USER_A,
      university_id: UNI_1,
      email: "ahmed@gmail.com",
      full_name: "Ahmed Gmail",
      role: "student",
      plan_tier: "free",
      is_university_verified: false,
      verification_method: "none",
      is_deleted: false,
    });
    await setDoc(doc(db, "profiles", USER_B), {
      id: USER_B,
      university_id: UNI_1,
      email: "sara@fci.cu.edu.eg",
      full_name: "Sara CU",
      role: "student",
      plan_tier: "student_plus",
      is_university_verified: true,
      verification_method: "domain_auto",
      is_deleted: false,
    });
    await setDoc(doc(db, "profiles", USER_C), {
      id: USER_C,
      university_id: UNI_2,
      email: "omar@ksu.edu.sa",
      full_name: "Omar KSU",
      role: "student",
      plan_tier: "free",
      is_university_verified: true,
      verification_method: "domain_auto",
      is_deleted: false,
    });
    await setDoc(doc(db, "profiles", MOD_U1), {
      id: MOD_U1,
      university_id: UNI_1,
      email: "mod@cu.edu.eg",
      full_name: "Uni1 Moderator",
      role: "moderator",
      plan_tier: "free",
      is_university_verified: true,
      verification_method: "domain_auto",
      is_deleted: false,
    });
  });
});

describe("CampusLink v2.0 Firestore & Storage Security Rules", () => {
  it("protects privileged profile fields and blocks server_updated_at spoofing", async () => {
    const dbA = testEnv.authenticatedContext(USER_A, { role: "student", university_id: UNI_1 }).firestore();

    // Legitimate onboarding/profile update with serverTimestamp succeeds
    await assertSucceeds(
      updateDoc(doc(dbA, "profiles", USER_A), {
        full_name: "Ahmed Updated",
        academic_year: 3,
        server_updated_at: serverTimestamp(),
      })
    );

    // Self-escalating role / plan_tier / verification MUST fail
    await assertFails(
      updateDoc(doc(dbA, "profiles", USER_A), {
        role: "super_admin",
        server_updated_at: serverTimestamp(),
      })
    );
    await assertFails(
      updateDoc(doc(dbA, "profiles", USER_A), {
        plan_tier: "student_plus",
        server_updated_at: serverTimestamp(),
      })
    );
    await assertFails(
      updateDoc(doc(dbA, "profiles", USER_A), {
        is_university_verified: true,
        server_updated_at: serverTimestamp(),
      })
    );

    // Spoofing server_updated_at with a forged client Date MUST fail
    await assertFails(
      updateDoc(doc(dbA, "profiles", USER_A), {
        full_name: "Spoof Attempt",
        server_updated_at: new Date("2099-01-01T00:00:00Z"),
      })
    );
  });

  it("enforces multi-tenant university isolation and personal academic privacy", async () => {
    const dbA = testEnv.authenticatedContext(USER_A, { role: "student", university_id: UNI_1 }).firestore();
    const dbB = testEnv.authenticatedContext(USER_B, { role: "student", university_id: UNI_1 }).firestore();
    const dbC = testEnv.authenticatedContext(USER_C, { role: "student", university_id: UNI_2 }).firestore();

    await assertSucceeds(
      setDoc(doc(dbA, "assignments", "assign_1"), {
        id: "assign_1",
        user_id: USER_A,
        university_id: UNI_1,
        title: "Raft Lab",
        is_deleted: false,
        server_updated_at: serverTimestamp(),
      })
    );

    await assertSucceeds(
      setDoc(doc(dbA, "posts", "post_1"), {
        id: "post_1",
        author_id: USER_A,
        university_id: UNI_1,
        title: "Study Tips",
        content: "Review lecture 4!",
        moderation_status: "approved",
        is_pinned: false,
        is_deleted: false,
        server_updated_at: serverTimestamp(),
      })
    );

    // Same-university peer sees post, CANNOT read User A private assignment
    await assertSucceeds(getDoc(doc(dbB, "posts", "post_1")));
    await assertFails(getDoc(doc(dbB, "assignments", "assign_1")));

    // Cross-university student (Uni2) CANNOT read Uni1 profiles or posts
    await assertFails(getDoc(doc(dbC, "profiles", USER_A)));
    await assertFails(getDoc(doc(dbC, "posts", "post_1")));
  });

  it("isolates private AI documents, chunks, quotas, notifications, and audit logs", async () => {
    await testEnv.withSecurityRulesDisabled(async (ctx) => {
      const db = ctx.firestore();
      await setDoc(doc(db, "ai_documents", "doc_1"), {
        id: "doc_1",
        user_id: USER_A,
        university_id: UNI_1,
        visibility: "private",
        status: "ready",
        is_deleted: false,
      });
      await setDoc(doc(db, "ai_document_chunks", "chunk_1"), {
        id: "chunk_1",
        document_id: "doc_1",
        user_id: USER_A,
        content: "Confidential lecture notes",
      });
      await setDoc(doc(db, "usage_quotas", `${USER_A}_2026-12-02`), {
        user_id: USER_A,
        quota_date: "2026-12-02",
        ai_requests_count: 5,
      });
      await setDoc(doc(db, "audit_logs", "log_1"), {
        university_id: UNI_1,
        action: "report.resolved",
      });
    });

    const dbA = testEnv.authenticatedContext(USER_A, { role: "student", university_id: UNI_1 }).firestore();
    const dbB = testEnv.authenticatedContext(USER_B, { role: "student", university_id: UNI_1 }).firestore();
    const dbMod = testEnv.authenticatedContext(MOD_U1, { role: "moderator", university_id: UNI_1 }).firestore();

    // Owner reads own chunks & quota; cannot write chunks, quotas, notifications, or audit_logs
    await assertSucceeds(getDoc(doc(dbA, "ai_document_chunks", "chunk_1")));
    await assertSucceeds(getDoc(doc(dbA, "usage_quotas", `${USER_A}_2026-12-02`)));
    await assertFails(setDoc(doc(dbA, "ai_document_chunks", "tamper"), { document_id: "doc_1" }));
    await assertFails(updateDoc(doc(dbA, "usage_quotas", `${USER_A}_2026-12-02`), { ai_requests_count: 0 }));
    await assertFails(setDoc(doc(dbA, "notifications", "fake_notif"), { user_id: USER_B, title: "Spoof" }));
    await assertFails(deleteDoc(doc(dbA, "audit_logs", "log_1")));

    // Peer cannot read User A's private chunks or quota
    await assertFails(getDoc(doc(dbB, "ai_document_chunks", "chunk_1")));
    await assertFails(getDoc(doc(dbB, "usage_quotas", `${USER_A}_2026-12-02`)));

    // Announcements restricted to moderators/admins
    await assertFails(
      setDoc(doc(dbA, "announcements", "ann_1"), {
        university_id: UNI_1,
        author_id: USER_A,
        title: "Fake Notice",
        body: "Denied",
        is_deleted: false,
      })
    );
    await assertSucceeds(
      setDoc(doc(dbMod, "announcements", "ann_1"), {
        university_id: UNI_1,
        author_id: MOD_U1,
        title: "Official Schedule",
        body: "Published",
        is_deleted: false,
      })
    );
  });

  it("enforces Firebase Storage rules for ai-documents and university-scoped resources", async () => {
    const storageA = testEnv.authenticatedContext(USER_A, { role: "student", university_id: UNI_1 }).storage();
    const storageB = testEnv.authenticatedContext(USER_B, { role: "student", university_id: UNI_1 }).storage();
    const storageC = testEnv.authenticatedContext(USER_C, { role: "student", university_id: UNI_2 }).storage();

    const pdfBytes = new Uint8Array(Buffer.from("%PDF-1.4\nhello"));

    // Owner uploads PDF to own ai-documents folder -> succeeds
    await assertSucceeds(
      uploadBytes(ref(storageA, `ai-documents/${USER_A}/doc_1/notes.pdf`), pdfBytes, {
        contentType: "application/pdf",
      })
    );

    // Same-uni peer CANNOT read or write User A's private ai-documents
    await assertFails(getBytes(ref(storageB, `ai-documents/${USER_A}/doc_1/notes.pdf`)));

    // Resource Hub upload in Uni1 -> Uni1 peer can read, Uni2 peer CANNOT read
    await assertSucceeds(
      uploadBytes(ref(storageA, `resources/${UNI_1}/${USER_A}/res_1/summary.pdf`), pdfBytes, {
        contentType: "application/pdf",
      })
    );
    await assertSucceeds(getBytes(ref(storageB, `resources/${UNI_1}/${USER_A}/res_1/summary.pdf`)));
    await assertFails(getBytes(ref(storageC, `resources/${UNI_1}/${USER_A}/res_1/summary.pdf`)));
  });
});
