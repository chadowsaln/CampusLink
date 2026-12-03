"""Local Firebase Auth ID Token verification (Google JWKS RS256, Emulator, and Test HS256)."""

from __future__ import annotations

from dataclasses import dataclass
from typing import Any

import jwt
from fastapi import Depends, Request
from fastapi.security import HTTPAuthorizationCredentials, HTTPBearer
from jwt import PyJWKClient

from app.core.config import Settings, get_settings
from app.core.errors import AuthError

bearer_scheme = HTTPBearer(auto_error=False)


@dataclass(frozen=True, slots=True)
class AuthenticatedUser:
    user_id: str
    email: str | None
    email_verified: bool
    role: str
    university_id: str | None
    raw_claims: dict[str, Any]


class FirebaseJwtVerifier:
    """Stateless local verifier for Firebase Auth ID tokens with JWKS key caching."""

    def __init__(self, settings: Settings) -> None:
        self._settings = settings
        self._jwk_client: PyJWKClient | None = None

    def _get_jwk_client(self) -> PyJWKClient:
        if self._jwk_client is None:
            self._jwk_client = PyJWKClient(
                self._settings.firebase_jwt_jwks_url,
                cache_keys=True,
                lifespan=3600,
            )
        return self._jwk_client

    def verify_token(self, token: str) -> AuthenticatedUser:
        if not token or token.count(".") != 2:
            raise AuthError("Malformed bearer token")

        try:
            header = jwt.get_unverified_header(token)
        except jwt.PyJWTError as exc:
            raise AuthError("Invalid JWT header") from exc

        alg = str(header.get("alg") or "")
        expected_aud = self._settings.firebase_project_id
        expected_iss = self._settings.firebase_jwt_issuer

        if alg == "RS256":
            try:
                signing_key = self._get_jwk_client().get_signing_key_from_jwt(token)
                claims = jwt.decode(
                    token,
                    key=signing_key.key,
                    algorithms=["RS256"],
                    audience=expected_aud,
                    issuer=expected_iss,
                    options={"require": ["exp", "iat", "sub", "aud", "iss"]},
                )
            except jwt.ExpiredSignatureError as exc:
                raise AuthError("Firebase ID token has expired") from exc
            except jwt.InvalidAudienceError as exc:
                raise AuthError("Firebase ID token has an invalid audience") from exc
            except jwt.InvalidIssuerError as exc:
                raise AuthError("Firebase ID token has an invalid issuer") from exc
            except Exception as exc:  # noqa: BLE001
                raise AuthError("Invalid Firebase ID token") from exc

        elif alg == "HS256" and self._settings.app_env == "test":
            if not self._settings.firebase_test_jwt_secret:
                raise AuthError("Test JWT secret is not configured")
            try:
                claims = jwt.decode(
                    token,
                    key=self._settings.firebase_test_jwt_secret,
                    algorithms=["HS256"],
                    audience=expected_aud,
                    issuer=expected_iss,
                    options={"require": ["exp", "sub", "aud", "iss"]},
                )
            except jwt.ExpiredSignatureError as exc:
                raise AuthError("Firebase ID token has expired") from exc
            except jwt.InvalidAudienceError as exc:
                raise AuthError("Firebase ID token has an invalid audience") from exc
            except jwt.InvalidIssuerError as exc:
                raise AuthError("Firebase ID token has an invalid issuer") from exc
            except jwt.PyJWTError as exc:
                raise AuthError("Invalid Firebase ID token") from exc

        elif (
            alg.lower() == "none"
            and self._settings.app_env in {"development", "test"}
            and bool(self._settings.firebase_auth_emulator_host)
        ):
            # Firebase Auth Emulator issues unsigned alg=none ID tokens locally
            try:
                claims = jwt.decode(
                    token,
                    options={
                        "verify_signature": False,
                        "verify_exp": True,
                        "verify_aud": True,
                        "verify_iss": True,
                        "require": ["exp", "sub", "aud", "iss"],
                    },
                    audience=expected_aud,
                    issuer=expected_iss,
                )
            except jwt.PyJWTError as exc:
                raise AuthError("Invalid Firebase Auth Emulator token") from exc
        else:
            raise AuthError(f"Unsupported Firebase JWT algorithm '{alg}'")

        sub = str(claims.get("sub") or "").strip()
        if not sub or len(sub) > 128:
            raise AuthError("Firebase ID token 'sub' claim is missing or invalid")

        email = claims.get("email")
        university_id = claims.get("university_id")

        return AuthenticatedUser(
            user_id=sub,
            email=str(email) if email is not None else None,
            email_verified=bool(claims.get("email_verified", False)),
            role=str(claims.get("role") or "student"),
            university_id=str(university_id) if university_id else None,
            raw_claims=claims,
        )


def get_jwt_verifier(request: Request) -> FirebaseJwtVerifier:
    verifier: FirebaseJwtVerifier | None = getattr(request.app.state, "jwt_verifier", None)
    if verifier is None:
        settings = getattr(request.app.state, "settings", None) or get_settings()
        verifier = FirebaseJwtVerifier(settings)
        request.app.state.jwt_verifier = verifier
    return verifier


async def get_current_user(
    request: Request,
    credentials: HTTPAuthorizationCredentials | None = Depends(bearer_scheme),
    verifier: FirebaseJwtVerifier = Depends(get_jwt_verifier),
) -> AuthenticatedUser:
    if credentials is None or credentials.scheme.lower() != "bearer":
        raise AuthError("Missing Authorization: Bearer <FIREBASE_ID_TOKEN> header")
    user = verifier.verify_token(credentials.credentials)
    request.state.user_id = user.user_id
    return user
