"""视频信令只在两名已登录好友之间转发，不存储或记录音视频和连接描述。"""

import asyncio
import base64
import hashlib
import hmac
import time
from dataclasses import dataclass
from uuid import UUID

from fastapi import WebSocket, WebSocketDisconnect
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.config import settings
from app.models.identity import Profile, user_friendships
from app.services.relationships import blocked_between, lock_relationship


async def _can_call(db: AsyncSession, caller: int, recipient: int) -> bool:
    await lock_relationship(db, caller, recipient)
    low, high = sorted((caller, recipient))
    friend = await db.scalar(
        select(user_friendships.c.user_id).where(
            user_friendships.c.user_id == low,
            user_friendships.c.friend_user_id == high,
            ~blocked_between(caller, recipient),
        )
    )
    return friend is not None


def ice_servers(user_id: int) -> list[dict]:
    servers = []
    if settings.rtc_stun_url:
        servers.append({"urls": settings.rtc_stun_url})
    secret = settings.rtc_turn_secret.get_secret_value()
    if settings.rtc_turn_url and secret:
        username = f"{int(time.time()) + 3600}:{user_id}"
        key = hmac.new(secret.encode(), username.encode(), hashlib.sha1).digest()
        servers.append({
            "urls": settings.rtc_turn_url, "username": username,
            "credential": base64.b64encode(key).decode(),
        })
    return servers


@dataclass
class VideoCall:
    id: str
    caller: int
    recipient: int
    origin: WebSocket
    destination: WebSocket
    stage: str = "ringing"
    timeout: asyncio.TimerHandle | None = None


class CallRouter:
    def __init__(self) -> None:
        self.active: dict[int, VideoCall] = {}

    async def end(self, call: VideoCall, reason: str) -> None:
        if self.active.get(call.caller) is not call:
            return
        if call.timeout:
            call.timeout.cancel()
        self.active.pop(call.caller, None)
        self.active.pop(call.recipient, None)
        for peer in (call.origin, call.destination):
            try:
                await peer.send_json({"type": "call.end", "callId": call.id, "reason": reason})
            except (RuntimeError, WebSocketDisconnect, OSError):
                continue

    def set_timeout(self, call: VideoCall, seconds: int) -> None:
        if call.timeout:
            call.timeout.cancel()
        loop = asyncio.get_running_loop()
        call.timeout = loop.call_later(seconds, lambda: asyncio.create_task(self.end(call, "timeout")))

    async def signal(
        self, db: AsyncSession, sender: int, socket: WebSocket, message: dict,
        connections: dict[int, set[WebSocket]],
    ) -> None:
        kind = message.get("type")
        call_id = str(UUID(str(message.get("callId"))))
        if kind == "call.invite":
            business_id = message.get("recipientBusinessId")
            if type(business_id) is not int or not 0 < business_id < 2**63:
                raise ValueError
            profile = await db.get(Profile, sender)
            target = await db.scalar(select(Profile.user_id).where(Profile.business_id == business_id))
            allowed = False
            if target and target != sender:
                allowed = await _can_call(db, sender, target)
            destination = next(iter(connections.get(target, ())), None)
            if not allowed or not destination or not profile or sender in self.active or target in self.active:
                await db.commit()
                await socket.send_json({"type": "call.end", "callId": call_id, "reason": "unavailable"})
                return
            # 先登记呼叫再释放关系锁，确保随后发生的拉黑可以结束这次呼叫。
            call = VideoCall(call_id, sender, target, socket, destination)
            self.active[sender] = self.active[target] = call
            self.set_timeout(call, 45)
            await db.commit()
            if self.active.get(sender) is not call:
                return
            try:
                await destination.send_json({
                    "type": "call.invite", "callId": call_id,
                    "user": {"businessId": profile.business_id, "name": profile.name, "avatarUrl": profile.avatar_url},
                    "iceServers": ice_servers(target),
                })
                await socket.send_json({"type": "call.ringing", "callId": call_id, "iceServers": ice_servers(sender)})
            except (RuntimeError, WebSocketDisconnect, OSError):
                await self.end(call, "unavailable")
            return

        call = self.active.get(sender)
        if not call or call.id != call_id or socket not in (call.origin, call.destination):
            return
        caller = socket is call.origin
        other = call.destination if caller else call.origin
        event = {"type": kind, "callId": call.id}
        if kind in {"call.end", "call.decline"}:
            await self.end(call, "declined" if kind == "call.decline" else "ended")
            return
        if kind == "call.accept" and not caller and call.stage == "ringing":
            allowed = await _can_call(db, call.caller, call.recipient)
            await db.commit()
            if self.active.get(sender) is not call:
                return
            if not allowed:
                await self.end(call, "unavailable")
                return
            call.stage = "accepted"
            self.set_timeout(call, 60)
            event["iceServers"] = ice_servers(call.caller)
        elif kind in {"call.offer", "call.answer"}:
            offer = kind == "call.offer"
            if caller != offer or call.stage != ("accepted" if offer else "offered"):
                return
            sdp = message.get("sdp")
            if not isinstance(sdp, str) or not 1 <= len(sdp) <= 65536:
                raise ValueError
            event["sdp"] = sdp
            call.stage = "offered" if offer else "answered"
            if not offer:
                self.set_timeout(call, 4 * 3600)
        elif kind == "call.ice" and call.stage != "ringing":
            candidate = message.get("candidate")
            if not isinstance(candidate, dict) or not isinstance(candidate.get("candidate"), str):
                raise ValueError
            if len(candidate["candidate"]) > 4096:
                raise ValueError
            event["candidate"] = candidate
        elif kind == "call.camera" and call.stage == "answered":
            event["enabled"] = message.get("enabled") is True
        else:
            return
        try:
            await other.send_json(event)
        except (RuntimeError, WebSocketDisconnect, OSError):
            await self.end(call, "unavailable")


calls = CallRouter()
