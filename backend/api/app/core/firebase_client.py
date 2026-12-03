"""Async Firebase Admin client for Cloud Firestore, Vector Search (1536), Storage, and FCM."""

from __future__ import annotations

import asyncio
import json
import logging
import os
from datetime import UTC, datetime
from typing import Any
from uuid import uuid4

from app.core.config import Settings
from app.core.errors import ApiError

logger = logging.getLogger(__name__)


def _serialize_doc(doc_id: str, data: dict[str, Any] | None) -> dict[str, Any] | None:
    if data is None:
        return None
    out: dict[str, Any] = {"id": doc_id}
    for key, val in data.items():
        if hasattr(val, "isoformat"):
            out[key] = val.isoformat()
        else:
            out[key] = val
    return out


class FirebaseAdminClient:
    """Async wrapper over Firebase Admin SDK (Firestore, Vector Search 1536, Storage, FCM)."""

    def __init__(self, settings: Settings) -> None:
        self._settings = settings
        self._db: Any | None = None
        self._bucket: Any | None = None
        self._messaging: Any | None = None
        self._firestore_mod: Any | None = None

    def _ensure_initialized(self) -> None:
        if self._db is not None:
            return

        import firebase_admin
        from firebase_admin import credentials, firestore, messaging, storage

        if self._settings.firestore_emulator_host:
            os.environ.setdefault("FIRESTORE_EMULATOR_HOST", self._settings.firestore_emulator_host)
        if self._settings.firebase_auth_emulator_host:
            os.environ.setdefault(
                "FIREBASE_AUTH_EMULATOR_HOST", self._settings.firebase_auth_emulator_host
            )
        if self._settings.firebase_storage_emulator_host:
            os.environ.setdefault(
                "STORAGE_EMULATOR_HOST", self._settings.firebase_storage_emulator_host
            )

        app_name = f"campuslink-{self._settings.firebase_project_id}"
        try:
            fb_app = firebase_admin.get_app(app_name)
        except ValueError:
            options = {
                "projectId": self._settings.firebase_project_id,
                "storageBucket": self._settings.effective_storage_bucket,
            }
            if self._settings.firebase_credentials_json:
                cred_dict = json.loads(self._settings.firebase_credentials_json)
                cred = credentials.Certificate(cred_dict)
                fb_app = firebase_admin.initialize_app(cred, options=options, name=app_name)
            elif self._settings.firebase_credentials_path:
                cred = credentials.Certificate(self._settings.firebase_credentials_path)
                fb_app = firebase_admin.initialize_app(cred, options=options, name=app_name)
            else:
                fb_app = firebase_admin.initialize_app(options=options, name=app_name)

        self._firestore_mod = firestore
        self._db = firestore.client(app=fb_app)
        self._bucket = storage.bucket(
            name=self._settings.effective_storage_bucket,
            app=fb_app,
        )
        self._messaging = messaging

    async def aclose(self) -> None:
        if self._db is not None and hasattr(self._db, "close"):
            await asyncio.to_thread(self._db.close)

    def _normalize_storage_blob_path(self, storage_path: str) -> str:
        clean = storage_path.lstrip("/")
        prefix = self._settings.firebase_ai_documents_prefix.strip("/")
        if prefix and not clean.startswith(f"{prefix}/"):
            return f"{prefix}/{clean}"
        return clean

    # ------------------------------------------------------------------
    # Profiles & Quotas
    # ------------------------------------------------------------------

    async def get_profile(self, user_id: str) -> dict[str, Any] | None:
        self._ensure_initialized()

        def _fetch() -> dict[str, Any] | None:
            snap = self._db.collection("profiles").document(user_id).get()
            if not snap.exists:
                return None
            return _serialize_doc(snap.id, snap.to_dict())

        return await asyncio.to_thread(_fetch)

    async def get_daily_quota(self, user_id: str, quota_date_iso: str) -> dict[str, Any] | None:
        self._ensure_initialized()
        doc_id = f"{user_id}_{quota_date_iso}"

        def _fetch() -> dict[str, Any] | None:
            snap = self._db.collection("usage_quotas").document(doc_id).get()
            if not snap.exists:
                return None
            return _serialize_doc(snap.id, snap.to_dict())

        return await asyncio.to_thread(_fetch)

    async def get_daily_global_cost_usd(self, quota_date_iso: str) -> float:
        self._ensure_initialized()

        def _sum() -> float:
            docs = (
                self._db.collection("usage_quotas")
                .where("quota_date", "==", quota_date_iso)
                .stream()
            )
            return float(sum(float((d.to_dict() or {}).get("estimated_cost_usd") or 0.0) for d in docs))

        return await asyncio.to_thread(_sum)

    async def consume_ai_quota(
        self,
        *,
        user_id: str,
        requests: int = 0,
        tokens: int = 0,
        pdf_uploads: int = 0,
        quizzes: int = 0,
        cost_usd: float = 0.0,
    ) -> dict[str, Any]:
        """Atomically increment daily quota counters via a Firestore transaction."""
        self._ensure_initialized()
        if requests < 0 or tokens < 0 or pdf_uploads < 0 or quizzes < 0 or cost_usd < 0:
            raise ApiError(
                status_code=400,
                code="invalid_quota_delta",
                message="Quota deltas must be non-negative",
            )

        quota_date = datetime.now(UTC).date().isoformat()
        doc_id = f"{user_id}_{quota_date}"
        doc_ref = self._db.collection("usage_quotas").document(doc_id)

        def _run_tx() -> dict[str, Any]:
            tx = self._db.transaction()

            @self._firestore_mod.transactional
            def _apply(transaction: Any) -> dict[str, Any]:
                snap = doc_ref.get(transaction=transaction)
                current = snap.to_dict() if snap.exists else {}
                updated = {
                    "id": doc_id,
                    "user_id": user_id,
                    "quota_date": quota_date,
                    "ai_requests_count": int(current.get("ai_requests_count") or 0) + requests,
                    "ai_tokens_used": int(current.get("ai_tokens_used") or 0) + tokens,
                    "pdf_uploads_count": int(current.get("pdf_uploads_count") or 0) + pdf_uploads,
                    "quizzes_generated": int(current.get("quizzes_generated") or 0) + quizzes,
                    "estimated_cost_usd": round(
                        float(current.get("estimated_cost_usd") or 0.0) + cost_usd, 6
                    ),
                    "updated_at": datetime.now(UTC),
                }
                transaction.set(doc_ref, updated, merge=True)
                return _serialize_doc(doc_id, updated) or updated

            return _apply(tx)

        return await asyncio.to_thread(_run_tx)

    # ------------------------------------------------------------------
    # AI Documents & Firestore Vector Search (1536-dim COSINE)
    # ------------------------------------------------------------------

    async def get_ai_document(self, document_id: str) -> dict[str, Any] | None:
        self._ensure_initialized()

        def _fetch() -> dict[str, Any] | None:
            snap = self._db.collection("ai_documents").document(document_id).get()
            if not snap.exists:
                return None
            data = snap.to_dict() or {}
            if data.get("is_deleted") is True:
                return None
            return _serialize_doc(snap.id, data)

        return await asyncio.to_thread(_fetch)

    async def can_access_ai_document(self, document_id: str, user_id: str) -> bool:
        self._ensure_initialized()
        doc = await self.get_ai_document(document_id)
        if doc is None:
            return False
        if str(doc.get("user_id")) == user_id:
            return True

        visibility = str(doc.get("visibility") or "private")
        if visibility == "group" and doc.get("study_group_id"):
            group_id = str(doc["study_group_id"])

            def _check_group() -> bool:
                return (
                    self._db.collection("group_members")
                    .document(f"{group_id}_{user_id}")
                    .get()
                    .exists
                )

            return await asyncio.to_thread(_check_group)

        if visibility == "course" and doc.get("course_id"):
            course_id = str(doc["course_id"])

            def _check_course() -> bool:
                snap = (
                    self._db.collection("enrollments")
                    .document(f"{user_id}_{course_id}")
                    .get()
                )
                return snap.exists and not bool((snap.to_dict() or {}).get("is_deleted"))

            return await asyncio.to_thread(_check_course)

        return False

    async def update_ai_document(
        self, document_id: str, patch: dict[str, Any]
    ) -> dict[str, Any] | None:
        self._ensure_initialized()

        def _update() -> dict[str, Any] | None:
            ref = self._db.collection("ai_documents").document(document_id)
            snap = ref.get()
            if not snap.exists:
                return None
            updates = {**patch, "updated_at": datetime.now(UTC)}
            ref.update(updates)
            merged = {**(snap.to_dict() or {}), **updates}
            return _serialize_doc(document_id, merged)

        return await asyncio.to_thread(_update)

    async def delete_document_chunks(self, document_id: str) -> None:
        self._ensure_initialized()

        def _delete() -> None:
            docs = list(
                self._db.collection("ai_document_chunks")
                .where("document_id", "==", document_id)
                .stream()
            )
            # Firestore batch supports up to 500 writes per commit
            for start in range(0, len(docs), 450):
                batch = self._db.batch()
                for doc_snap in docs[start : start + 450]:
                    batch.delete(doc_snap.reference)
                batch.commit()

        await asyncio.to_thread(_delete)

    async def insert_document_chunks(self, chunks: list[dict[str, Any]]) -> None:
        if not chunks:
            return
        self._ensure_initialized()
        from google.cloud.firestore_v1.vector import Vector

        def _insert() -> None:
            now = datetime.now(UTC)
            for start in range(0, len(chunks), 450):
                batch = self._db.batch()
                for item in chunks[start : start + 450]:
                    chunk_id = str(item.get("id") or uuid4())
                    doc_data = {**item, "id": chunk_id, "created_at": now}
                    emb = doc_data.get("embedding")
                    if isinstance(emb, list):
                        doc_data["embedding"] = Vector(emb)
                    batch.set(self._db.collection("ai_document_chunks").document(chunk_id), doc_data)
                batch.commit()

        await asyncio.to_thread(_insert)

    async def count_document_chunks(self, document_id: str) -> int:
        self._ensure_initialized()

        def _count() -> int:
            agg = (
                self._db.collection("ai_document_chunks")
                .where("document_id", "==", document_id)
                .count()
                .get()
            )
            return int(agg[0][0].value)

        return await asyncio.to_thread(_count)

    async def get_document_chunks(
        self, document_id: str, *, limit: int = 40
    ) -> list[dict[str, Any]]:
        self._ensure_initialized()

        def _fetch() -> list[dict[str, Any]]:
            docs = (
                self._db.collection("ai_document_chunks")
                .where("document_id", "==", document_id)
                .order_by("chunk_index")
                .limit(limit)
                .stream()
            )
            results: list[dict[str, Any]] = []
            for snap in docs:
                data = snap.to_dict() or {}
                data.pop("embedding", None)
                serialized = _serialize_doc(snap.id, data)
                if serialized is not None:
                    results.append(serialized)
            return results

        return await asyncio.to_thread(_fetch)

    async def match_ai_document_chunks(
        self,
        *,
        query_embedding: list[float],
        target_document_ids: list[str],
        user_id: str,
        match_threshold: float = 0.30,
        match_count: int = 8,
    ) -> list[dict[str, Any]]:
        """Execute Firestore native Vector Search (1536-dim COSINE) with strict ownership check."""
        self._ensure_initialized()
        from google.cloud.firestore_v1.base_vector_query import DistanceMeasure
        from google.cloud.firestore_v1.vector import Vector

        authorized_ids: list[str] = []
        for doc_id in target_document_ids:
            doc = await self.get_ai_document(doc_id)
            if doc is not None and doc.get("status") == "ready":
                if await self.can_access_ai_document(doc_id, user_id):
                    authorized_ids.append(doc_id)

        if not authorized_ids:
            return []

        capped_limit = max(1, min(match_count, 50))

        def _search() -> list[dict[str, Any]]:
            collected: list[dict[str, Any]] = []
            # Query per authorized document using composite (document_id, embedding) vector index
            for doc_id in authorized_ids:
                vec_query = (
                    self._db.collection("ai_document_chunks")
                    .where("document_id", "==", doc_id)
                    .find_nearest(
                        vector_field="embedding",
                        query_vector=Vector(query_embedding),
                        distance_measure=DistanceMeasure.COSINE,
                        limit=capped_limit,
                        distance_result_field="vector_distance",
                    )
                )
                for snap in vec_query.get():
                    data = snap.to_dict() or {}
                    distance = float(data.pop("vector_distance", 1.0))
                    data.pop("embedding", None)
                    similarity = max(0.0, 1.0 - distance)
                    if similarity >= match_threshold:
                        row = _serialize_doc(snap.id, data)
                        if row is not None:
                            row["similarity"] = round(similarity, 6)
                            collected.append(row)

            collected.sort(key=lambda r: float(r.get("similarity") or 0.0), reverse=True)
            return collected[:capped_limit]

        return await asyncio.to_thread(_search)

    # ------------------------------------------------------------------
    # Firebase Cloud Storage (ai-documents/{user_id}/{document_id}/{file})
    # ------------------------------------------------------------------

    async def download_storage_bytes(
        self,
        *,
        storage_path: str,
        byte_range: tuple[int, int] | None = None,
    ) -> bytes:
        self._ensure_initialized()
        blob_path = self._normalize_storage_blob_path(storage_path)

        def _download() -> bytes:
            blob = self._bucket.blob(blob_path)
            if not blob.exists():
                raise ApiError(
                    status_code=404,
                    code="storage_object_not_found",
                    message=f"File '{blob_path}' was not found in Firebase Storage",
                )
            if byte_range is not None:
                start, end = byte_range
                return bytes(blob.download_as_bytes(start=start, end=end))
            return bytes(blob.download_as_bytes())

        return await asyncio.to_thread(_download)

    # ------------------------------------------------------------------
    # AI Sessions, Messages, Notifications & FCM Push
    # ------------------------------------------------------------------

    async def create_ai_session(self, payload: dict[str, Any]) -> dict[str, Any]:
        self._ensure_initialized()

        def _create() -> dict[str, Any]:
            session_id = str(payload.get("id") or uuid4())
            now = datetime.now(UTC)
            doc_data = {
                **payload,
                "id": session_id,
                "created_at": now,
                "updated_at": now,
                "is_deleted": False,
            }
            self._db.collection("ai_sessions").document(session_id).set(doc_data)
            return _serialize_doc(session_id, doc_data) or doc_data

        return await asyncio.to_thread(_create)

    async def get_ai_session(self, session_id: str) -> dict[str, Any] | None:
        self._ensure_initialized()

        def _fetch() -> dict[str, Any] | None:
            snap = self._db.collection("ai_sessions").document(session_id).get()
            if not snap.exists:
                return None
            data = snap.to_dict() or {}
            if data.get("is_deleted") is True:
                return None
            return _serialize_doc(snap.id, data)

        return await asyncio.to_thread(_fetch)

    async def get_session_messages(
        self, session_id: str, *, limit: int = 12
    ) -> list[dict[str, Any]]:
        self._ensure_initialized()

        def _fetch() -> list[dict[str, Any]]:
            docs = (
                self._db.collection("ai_messages")
                .where("session_id", "==", session_id)
                .order_by("created_at", direction=self._firestore_mod.Query.DESCENDING)
                .limit(limit)
                .stream()
            )
            rows = [_serialize_doc(s.id, s.to_dict()) for s in docs]
            valid = [r for r in rows if r is not None]
            valid.reverse()
            return valid

        return await asyncio.to_thread(_fetch)

    async def create_ai_message(self, payload: dict[str, Any]) -> dict[str, Any]:
        self._ensure_initialized()

        def _create() -> dict[str, Any]:
            message_id = str(payload.get("id") or uuid4())
            now = datetime.now(UTC)
            doc_data = {**payload, "id": message_id, "created_at": now}
            self._db.collection("ai_messages").document(message_id).set(doc_data)
            return _serialize_doc(message_id, doc_data) or doc_data

        return await asyncio.to_thread(_create)

    async def create_notification(
        self,
        payload: dict[str, Any],
        *,
        send_fcm: bool = True,
    ) -> dict[str, Any]:
        self._ensure_initialized()

        def _create() -> dict[str, Any]:
            notif_id = str(payload.get("id") or uuid4())
            now = datetime.now(UTC)
            doc_data = {
                **payload,
                "id": notif_id,
                "is_read": False,
                "read_at": None,
                "created_at": now,
            }
            self._db.collection("notifications").document(notif_id).set(doc_data)
            return _serialize_doc(notif_id, doc_data) or doc_data

        created = await asyncio.to_thread(_create)

        # Best-effort Firebase Cloud Messaging (FCM) push if user registered device tokens
        if send_fcm and payload.get("user_id") and not self._settings.firestore_emulator_host:
            try:
                profile = await self.get_profile(str(payload["user_id"]))
                tokens = [t for t in ((profile or {}).get("fcm_tokens") or []) if isinstance(t, str) and t]
                if tokens:
                    msg = self._messaging.MulticastMessage(
                        tokens=tokens[:500],
                        notification=self._messaging.Notification(
                            title=str(payload.get("title") or "CampusLink"),
                            body=str(payload.get("body") or ""),
                        ),
                        data={
                            k: str(v)
                            for k, v in (payload.get("data") or {}).items()
                        },
                    )
                    await asyncio.to_thread(self._messaging.send_each_for_multicast, msg)
            except Exception as exc:  # noqa: BLE001
                logger.warning("FCM push skipped/failed for user %s: %s", payload.get("user_id"), exc)

        return created
