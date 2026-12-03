/**
 * CampusLink v2.0 — Firebase Cloud Functions
 *
 * Covers all server-side triggers and callable RPCs formerly implemented in PostgreSQL:
 *  1. Auth signup trigger: Open email signup + optional allowed_domains auto-verification + Custom Claims sync
 *  2. Profile update guard: Revokes domain_auto verification if user switches institutions + syncs Custom Claims
 *  3. Denormalized counters: resource ratings, post comments/likes, conversation last_message_at
 *  4. Study group bootstrap & group_members <-> conversation_participants mirror
 *  5. Callable RPCs: pullAcademicChanges, joinStudyGroupByInviteCode,
 *     incrementResourceDownloadCount, createDirectConversation
 */

import * as admin from "firebase-admin";
import { FieldValue, Timestamp } from "firebase-admin/firestore";
import * as functionsV1 from "firebase-functions/v1";
import {
  onDocumentCreated,
  onDocumentUpdated,
  onDocumentWritten,
} from "firebase-functions/v2/firestore";
import { HttpsError, onCall } from "firebase-functions/v2/https";

admin.initializeApp();
const db = admin.firestore();
const auth = admin.auth();

// ============================================================================
// Helpers
// ============================================================================

async function findMatchingUniversityByDomain(email: string): Promise<string | null> {
  const normalized = email.trim().toLowerCase();
  const atIndex = normalized.lastIndexOf("@");
  if (atIndex === -1) return null;
  const domain = normalized.slice(atIndex + 1).trim();
  if (!domain) return null;

  const snap = await db
    .collection("universities")
    .where("is_active", "==", true)
    .where("allowed_domains", "array-contains", domain)
    .limit(1)
    .get();

  if (snap.empty) return null;
  return snap.docs[0].id;
}

async function syncCustomClaims(
  uid: string,
  profile: Record<string, unknown>
): Promise<void> {
  await auth.setCustomUserClaims(uid, {
    role: typeof profile.role === "string" ? profile.role : "student",
    university_id:
      typeof profile.university_id === "string" ? profile.university_id : null,
    plan_tier: typeof profile.plan_tier === "string" ? profile.plan_tier : "free",
    is_university_verified: Boolean(profile.is_university_verified),
  });
}

function serializeFirestoreDoc(
  doc: admin.firestore.QueryDocumentSnapshot | admin.firestore.DocumentSnapshot
): Record<string, unknown> {
  const raw = doc.data() || {};
  const result: Record<string, unknown> = { id: doc.id };
  for (const [key, value] of Object.entries(raw)) {
    if (value instanceof Timestamp) {
      result[key] = value.toDate().toISOString();
    } else {
      result[key] = value;
    }
  }
  return result;
}

// ============================================================================
// 1. Open Email Signup + Optional Automatic University Domain Verification
// ============================================================================

export const onAuthUserCreated = functionsV1.auth.user().onCreate(async (user) => {
  const email = (user.email || "").trim().toLowerCase();
  const matchedUniversityId = email ? await findMatchingUniversityByDomain(email) : null;
  const isVerified = matchedUniversityId !== null;
  const verificationMethod = isVerified ? "domain_auto" : "none";

  const fullName =
    (user.displayName && user.displayName.trim()) ||
    (email.includes("@") ? email.split("@")[0] : "Student");

  const profileRef = db.collection("profiles").doc(user.uid);
  const existing = await profileRef.get();

  const profileData = {
    id: user.uid,
    university_id: matchedUniversityId,
    faculty_id: null,
    email,
    full_name: fullName,
    username: null,
    avatar_url: user.photoURL || null,
    academic_year: null,
    role: "student",
    plan_tier: "free",
    is_university_verified: isVerified,
    verification_method: verificationMethod,
    preferred_locale: "ar",
    fcm_tokens: [] as string[],
    created_at: FieldValue.serverTimestamp(),
    updated_at: FieldValue.serverTimestamp(),
    server_updated_at: FieldValue.serverTimestamp(),
    is_deleted: false,
  };

  if (!existing.exists) {
    await profileRef.set(profileData);
  }

  await syncCustomClaims(user.uid, profileData);
});

// ============================================================================
// 2. Profile Update Guard & Custom Claims Synchronization
// ============================================================================

export const onProfileUpdated = onDocumentUpdated("profiles/{profileId}", async (event) => {
  const before = event.data?.before.data();
  const after = event.data?.after.data();
  if (!before || !after) return;

  const uid = event.params.profileId;
  const uniChanged = before.university_id !== after.university_id;

  let effectiveAfter = { ...after };

  // Prevent carrying a verified badge across institutions when switching university_id
  if (uniChanged && before.is_university_verified === true && after.is_university_verified === true) {
    const email = typeof after.email === "string" ? after.email : "";
    const matchedUni = email ? await findMatchingUniversityByDomain(email) : null;
    if (!after.university_id || matchedUni !== after.university_id) {
      await event.data!.after.ref.update({
        is_university_verified: false,
        verification_method: "none",
        server_updated_at: FieldValue.serverTimestamp(),
      });
      effectiveAfter = {
        ...effectiveAfter,
        is_university_verified: false,
        verification_method: "none",
      };
    }
  }

  const claimsChanged =
    uniChanged ||
    before.role !== effectiveAfter.role ||
    before.plan_tier !== effectiveAfter.plan_tier ||
    before.is_university_verified !== effectiveAfter.is_university_verified;

  if (claimsChanged) {
    await syncCustomClaims(uid, effectiveAfter);
  }
});

// ============================================================================
// 3. Denormalized Counters (Resources, Posts, Conversations)
// ============================================================================

export const onResourceRatingWritten = onDocumentWritten(
  "resource_ratings/{ratingId}",
  async (event) => {
    const data = event.data?.after.data() || event.data?.before.data();
    const resourceId = data?.resource_id;
    if (typeof resourceId !== "string") return;

    const ratingsSnap = await db
      .collection("resource_ratings")
      .where("resource_id", "==", resourceId)
      .get();

    const count = ratingsSnap.size;
    const sum = ratingsSnap.docs.reduce((acc, d) => acc + Number(d.data().rating || 0), 0);
    const avg = count > 0 ? Math.round((sum / count) * 100) / 100 : 0;

    await db.collection("resources").doc(resourceId).update({
      avg_rating: avg,
      ratings_count: count,
      server_updated_at: FieldValue.serverTimestamp(),
    });
  }
);

export const onCommentWritten = onDocumentWritten("comments/{commentId}", async (event) => {
  const data = event.data?.after.data() || event.data?.before.data();
  const postId = data?.post_id;
  if (typeof postId !== "string") return;

  const snap = await db
    .collection("comments")
    .where("post_id", "==", postId)
    .where("is_deleted", "==", false)
    .count()
    .get();

  await db.collection("posts").doc(postId).update({
    comments_count: snap.data().count,
    server_updated_at: FieldValue.serverTimestamp(),
  });
});

export const onReactionWritten = onDocumentWritten("reactions/{reactionId}", async (event) => {
  const data = event.data?.after.data() || event.data?.before.data();
  if (data?.target_type !== "post" || typeof data?.target_id !== "string") return;

  const postId = data.target_id;
  const snap = await db
    .collection("reactions")
    .where("target_type", "==", "post")
    .where("target_id", "==", postId)
    .count()
    .get();

  await db.collection("posts").doc(postId).update({
    likes_count: snap.data().count,
    server_updated_at: FieldValue.serverTimestamp(),
  });
});

export const onMessageCreated = onDocumentCreated("messages/{messageId}", async (event) => {
  const data = event.data?.data();
  if (!data || typeof data.conversation_id !== "string") return;

  await db.collection("conversations").doc(data.conversation_id).update({
    last_message_at: data.created_at || FieldValue.serverTimestamp(),
  });
});

// ============================================================================
// 4. Study Group Bootstrap & Group Member <-> Conversation Participant Sync
// ============================================================================

export const onStudyGroupCreated = onDocumentCreated("study_groups/{groupId}", async (event) => {
  const data = event.data?.data();
  if (!data) return;

  const groupId = event.params.groupId;
  const creatorId = String(data.created_by);
  const universityId = String(data.university_id);
  const conversationId = `group_${groupId}`;

  const batch = db.batch();

  batch.set(
    db.collection("group_members").doc(`${groupId}_${creatorId}`),
    {
      id: `${groupId}_${creatorId}`,
      group_id: groupId,
      user_id: creatorId,
      role: "admin",
      joined_at: FieldValue.serverTimestamp(),
      muted_until: null,
    },
    { merge: true }
  );

  batch.set(
    db.collection("conversations").doc(conversationId),
    {
      id: conversationId,
      university_id: universityId,
      conversation_type: "group",
      study_group_id: groupId,
      created_at: FieldValue.serverTimestamp(),
      last_message_at: FieldValue.serverTimestamp(),
    },
    { merge: true }
  );

  batch.set(
    db.collection("conversation_participants").doc(`${conversationId}_${creatorId}`),
    {
      id: `${conversationId}_${creatorId}`,
      conversation_id: conversationId,
      user_id: creatorId,
      last_read_at: null,
      joined_at: FieldValue.serverTimestamp(),
    },
    { merge: true }
  );

  await batch.commit();
});

export const onGroupMemberWritten = onDocumentWritten("group_members/{memberId}", async (event) => {
  const before = event.data?.before.data();
  const after = event.data?.after.data();
  const groupId = String(after?.group_id || before?.group_id || "");
  const userId = String(after?.user_id || before?.user_id || "");
  if (!groupId || !userId) return;

  const conversationId = `group_${groupId}`;
  const participantRef = db
    .collection("conversation_participants")
    .doc(`${conversationId}_${userId}`);

  if (after && !before) {
    await participantRef.set(
      {
        id: `${conversationId}_${userId}`,
        conversation_id: conversationId,
        user_id: userId,
        last_read_at: null,
        joined_at: FieldValue.serverTimestamp(),
      },
      { merge: true }
    );
  } else if (!after && before) {
    await participantRef.delete();
  }
});

// ============================================================================
// 5. Callable RPCs (Offline Delta Sync, Private Group Invite, Downloads, Direct Chat)
// ============================================================================

export const pullAcademicChanges = onCall(async (request) => {
  if (!request.auth?.uid) {
    throw new HttpsError("unauthenticated", "Authentication required for pullAcademicChanges");
  }

  const uid = request.auth.uid;
  const sinceIso = typeof request.data?.since === "string" ? request.data.since : "1970-01-01T00:00:00Z";
  const sinceDate = new Date(sinceIso);
  if (Number.isNaN(sinceDate.getTime())) {
    throw new HttpsError("invalid-argument", "Invalid ISO-8601 timestamp in 'since'");
  }
  const sinceTs = Timestamp.fromDate(sinceDate);

  const profileSnap = await db.collection("profiles").doc(uid).get();
  const profileData = profileSnap.data();
  const universityId =
    typeof profileData?.university_id === "string" ? profileData.university_id : null;

  const [enrollmentsSnap, schedulesSnap, assignmentsSnap, examsSnap, taskStatusSnap, coursesSnap] =
    await Promise.all([
      db
        .collection("enrollments")
        .where("user_id", "==", uid)
        .where("server_updated_at", ">", sinceTs)
        .orderBy("server_updated_at", "asc")
        .get(),
      db
        .collection("schedules")
        .where("user_id", "==", uid)
        .where("server_updated_at", ">", sinceTs)
        .orderBy("server_updated_at", "asc")
        .get(),
      db
        .collection("assignments")
        .where("user_id", "==", uid)
        .where("server_updated_at", ">", sinceTs)
        .orderBy("server_updated_at", "asc")
        .get(),
      db
        .collection("exams")
        .where("user_id", "==", uid)
        .where("server_updated_at", ">", sinceTs)
        .orderBy("server_updated_at", "asc")
        .get(),
      db
        .collection("task_status")
        .where("user_id", "==", uid)
        .where("server_updated_at", ">", sinceTs)
        .orderBy("server_updated_at", "asc")
        .get(),
      universityId
        ? db
            .collection("courses")
            .where("university_id", "==", universityId)
            .where("server_updated_at", ">", sinceTs)
            .orderBy("server_updated_at", "asc")
            .get()
        : Promise.resolve(null),
    ]);

  const profiles: Record<string, unknown>[] = [];
  if (profileSnap.exists) {
    const profServerTs = profileData?.server_updated_at;
    if (profServerTs instanceof Timestamp && profServerTs.toMillis() > sinceTs.toMillis()) {
      profiles.push(serializeFirestoreDoc(profileSnap));
    }
  }

  const allDocs = [
    ...profiles,
    ...(coursesSnap ? coursesSnap.docs.map(serializeFirestoreDoc) : []),
    ...enrollmentsSnap.docs.map(serializeFirestoreDoc),
    ...schedulesSnap.docs.map(serializeFirestoreDoc),
    ...assignmentsSnap.docs.map(serializeFirestoreDoc),
    ...examsSnap.docs.map(serializeFirestoreDoc),
    ...taskStatusSnap.docs.map(serializeFirestoreDoc),
  ];

  let maxCursorMs = sinceDate.getTime();
  for (const item of allDocs) {
    if (typeof item.server_updated_at === "string") {
      const ms = Date.parse(item.server_updated_at);
      if (!Number.isNaN(ms) && ms > maxCursorMs) {
        maxCursorMs = ms;
      }
    }
  }

  return {
    server_cursor: new Date(maxCursorMs).toISOString(),
    profiles,
    courses: coursesSnap ? coursesSnap.docs.map(serializeFirestoreDoc) : [],
    enrollments: enrollmentsSnap.docs.map(serializeFirestoreDoc),
    schedules: schedulesSnap.docs.map(serializeFirestoreDoc),
    assignments: assignmentsSnap.docs.map(serializeFirestoreDoc),
    exams: examsSnap.docs.map(serializeFirestoreDoc),
    task_status: taskStatusSnap.docs.map(serializeFirestoreDoc),
  };
});

export const joinStudyGroupByInviteCode = onCall(async (request) => {
  if (!request.auth?.uid) {
    throw new HttpsError("unauthenticated", "Authentication required");
  }
  const uid = request.auth.uid;
  const inviteCode = String(request.data?.invite_code || "").trim();
  if (!inviteCode) {
    throw new HttpsError("invalid-argument", "invite_code is required");
  }

  const profileSnap = await db.collection("profiles").doc(uid).get();
  const myUni = profileSnap.data()?.university_id;
  if (!myUni) {
    throw new HttpsError("failed-precondition", "Select your university during onboarding first");
  }

  const groupSnap = await db
    .collection("study_groups")
    .where("invite_code", "==", inviteCode)
    .where("is_deleted", "==", false)
    .limit(1)
    .get();

  if (groupSnap.empty) {
    throw new HttpsError("not-found", "Invalid or expired invite code");
  }

  const groupDoc = groupSnap.docs[0];
  const groupData = groupDoc.data();
  if (groupData.university_id !== myUni) {
    throw new HttpsError("permission-denied", "Cannot join a study group outside your university");
  }

  const membersCount = (
    await db.collection("group_members").where("group_id", "==", groupDoc.id).count().get()
  ).data().count;

  if (membersCount >= Number(groupData.max_members || 100)) {
    throw new HttpsError("resource-exhausted", "Study group has reached maximum capacity");
  }

  await db
    .collection("group_members")
    .doc(`${groupDoc.id}_${uid}`)
    .set(
      {
        id: `${groupDoc.id}_${uid}`,
        group_id: groupDoc.id,
        user_id: uid,
        role: "member",
        joined_at: FieldValue.serverTimestamp(),
        muted_until: null,
      },
      { merge: true }
    );

  return { group_id: groupDoc.id };
});

export const incrementResourceDownloadCount = onCall(async (request) => {
  if (!request.auth?.uid) {
    throw new HttpsError("unauthenticated", "Authentication required");
  }
  const uid = request.auth.uid;
  const resourceId = String(request.data?.resource_id || "").trim();
  if (!resourceId) {
    throw new HttpsError("invalid-argument", "resource_id is required");
  }

  const [profileSnap, resourceSnap] = await Promise.all([
    db.collection("profiles").doc(uid).get(),
    db.collection("resources").doc(resourceId).get(),
  ]);

  if (!resourceSnap.exists) {
    throw new HttpsError("not-found", "Resource not found");
  }
  const resData = resourceSnap.data()!;
  const myUni = profileSnap.data()?.university_id;
  const isSuper = profileSnap.data()?.role === "super_admin";

  if (
    resData.is_deleted === true ||
    resData.moderation_status !== "approved" ||
    (!isSuper && resData.university_id !== myUni)
  ) {
    throw new HttpsError("permission-denied", "Resource is not accessible");
  }

  const updatedCount = await db.runTransaction(async (tx) => {
    const fresh = await tx.get(resourceSnap.ref);
    const nextCount = Number(fresh.data()?.download_count || 0) + 1;
    tx.update(resourceSnap.ref, {
      download_count: nextCount,
      server_updated_at: FieldValue.serverTimestamp(),
    });
    return nextCount;
  });

  return { download_count: updatedCount };
});

export const createDirectConversation = onCall(async (request) => {
  if (!request.auth?.uid) {
    throw new HttpsError("unauthenticated", "Authentication required");
  }
  const uid = request.auth.uid;
  const otherUserId = String(request.data?.other_user_id || "").trim();
  if (!otherUserId || otherUserId === uid) {
    throw new HttpsError("invalid-argument", "Invalid target user");
  }

  const [mySnap, otherSnap] = await Promise.all([
    db.collection("profiles").doc(uid).get(),
    db.collection("profiles").doc(otherUserId).get(),
  ]);

  const myUni = mySnap.data()?.university_id;
  const otherUni = otherSnap.data()?.university_id;
  if (!myUni || !otherUni || myUni !== otherUni || otherSnap.data()?.is_deleted === true) {
    throw new HttpsError(
      "permission-denied",
      "Direct conversations are restricted to peers within the same university"
    );
  }

  // Deterministic 1:1 conversation ID ensures idempotent reuse without race conditions
  const pair = [uid, otherUserId].sort();
  const conversationId = `dm_${pair[0]}_${pair[1]}`;
  const convRef = db.collection("conversations").doc(conversationId);

  const batch = db.batch();
  batch.set(
    convRef,
    {
      id: conversationId,
      university_id: myUni,
      conversation_type: "direct",
      study_group_id: null,
      created_at: FieldValue.serverTimestamp(),
      last_message_at: FieldValue.serverTimestamp(),
    },
    { merge: true }
  );

  for (const participantUid of pair) {
    batch.set(
      db.collection("conversation_participants").doc(`${conversationId}_${participantUid}`),
      {
        id: `${conversationId}_${participantUid}`,
        conversation_id: conversationId,
        user_id: participantUid,
        last_read_at: null,
        joined_at: FieldValue.serverTimestamp(),
      },
      { merge: true }
    );
  }

  await batch.commit();
  return { conversation_id: conversationId };
});
