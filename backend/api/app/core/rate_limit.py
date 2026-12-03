"""Redis-backed sliding-window rate limiter (per-user and per-IP)."""

from __future__ import annotations

import time
from collections import defaultdict, deque
from typing import Any

from fastapi import Depends, Request

from app.core.config import Settings, get_settings
from app.core.errors import RateLimitError
from app.core.security import AuthenticatedUser, get_current_user


class RateLimiter:
    """Sliding-window rate limiter backed by Redis ZSET with atomic pipeline."""

    def __init__(self, redis_client: Any | None, settings: Settings) -> None:
        self._redis = redis_client
        self._settings = settings
        # Used only in local unit tests when redis_client is explicitly None
        self._memory_windows: dict[str, deque[float]] = defaultdict(deque)

    async def _check_window(self, key: str, limit: int, window_seconds: int = 60) -> tuple[bool, int]:
        now = time.time()
        window_start = now - window_seconds

        if self._redis is not None:
            member = f"{now:.6f}:{time.perf_counter_ns()}"
            pipe = self._redis.pipeline()
            pipe.zremrangebyscore(key, 0, window_start)
            pipe.zadd(key, {member: now})
            pipe.zcard(key)
            pipe.expire(key, window_seconds + 5)
            results = await pipe.execute()
            count = int(results[2])
            if count > limit:
                oldest = await self._redis.zrange(key, 0, 0, withscores=True)
                retry_after = (
                    max(1, int(window_seconds - (now - float(oldest[0][1]))))
                    if oldest
                    else window_seconds
                )
                return False, retry_after
            return True, 0

        # In-memory fallback (test harness without Redis)
        dq = self._memory_windows[key]
        while dq and dq[0] <= window_start:
            dq.popleft()
        dq.append(now)
        if len(dq) > limit:
            retry_after = max(1, int(window_seconds - (now - dq[0])))
            return False, retry_after
        return True, 0

    async def enforce(self, *, user_id: str, client_ip: str) -> None:
        ok_ip, retry_ip = await self._check_window(
            f"rl:ip:{client_ip}",
            self._settings.rate_limit_ip_per_minute,
        )
        if not ok_ip:
            raise RateLimitError(retry_after_seconds=retry_ip, scope="ip")

        ok_user, retry_user = await self._check_window(
            f"rl:user:{user_id}",
            self._settings.rate_limit_user_per_minute,
        )
        if not ok_user:
            raise RateLimitError(retry_after_seconds=retry_user, scope="user")


def get_rate_limiter(request: Request) -> RateLimiter:
    limiter: RateLimiter | None = getattr(request.app.state, "rate_limiter", None)
    if limiter is None:
        redis_client = getattr(request.app.state, "redis", None)
        settings = getattr(request.app.state, "settings", None) or get_settings()
        limiter = RateLimiter(redis_client=redis_client, settings=settings)
        request.app.state.rate_limiter = limiter
    return limiter


async def enforce_rate_limit(
    request: Request,
    user: AuthenticatedUser = Depends(get_current_user),
    limiter: RateLimiter = Depends(get_rate_limiter),
) -> AuthenticatedUser:
    forwarded_for = request.headers.get("x-forwarded-for")
    if forwarded_for:
        client_ip = forwarded_for.split(",")[0].strip()
    elif request.client is not None:
        client_ip = request.client.host
    else:
        client_ip = "unknown"

    await limiter.enforce(user_id=str(user.user_id), client_ip=client_ip)
    return user
