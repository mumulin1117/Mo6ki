import asyncio
import json
from collections import defaultdict
from dataclasses import asdict
from typing import Annotated
from uuid import UUID, uuid4

from fastapi import (
    APIRouter, Depends, Form, HTTPException, Query, Request, Response, UploadFile,
    WebSocket, WebSocketDisconnect, status,
)
from sqlalchemy import select
from app.models.chat import ChatMessage
from pydantic import ValidationError
from sqlalchemy.ext.asyncio import AsyncSession
from starlette.websockets import WebSocketState

from app.api.dependencies import get_authenticated_session
from app.core.asset_urls import gift_image_url
from app.db.session import get_db
from app.schemas.chat import (
    ChatConversationResponse,
    ChatGiftResponse,
    ChatMessageResponse,
    ChatSocketCommand,
    ChatSocketEvent,
    SendGiftPayload,
    SendMessagePayload,
)
from app.services.auth import AuthenticatedSession, find_authenticated_session
from app.services.calls import calls
from app.services.chat_photos import cached_preview, make_preview
from app.services.chat import (
    ChatActionError,
    MessageRecord,
    list_conversations,
    list_messages,
    mark_conversation_read,
    send_gift,
    send_message,
    visible_conversation,
)


router = APIRouter()


def _message_response(record: MessageRecord, asset_base_url: str) -> ChatMessageResponse:
    return ChatMessageResponse(
        id=record.id,
        client_message_id=record.client_message_id,
        conversation_id=record.conversation_id,
        sender_business_id=record.sender_business_id,
        sender_name=record.sender_name,
        sender_avatar_url=record.sender_avatar_url,
        sequence=record.sequence,
        type=record.type,
        body=record.body,
        gift=(
            ChatGiftResponse(
                id=record.gift.id,
                code=record.gift.code,
                name=record.gift.name,
                price_coins=record.gift.price_coins,
                image_url=gift_image_url(record.gift.image_path, asset_base_url),
            )
            if record.gift is not None
            else None
        ),
        created_at=record.created_at,
    )


@router.get("", response_model=list[ChatConversationResponse], summary="获取会话列表")
async def get_conversations(
    authenticated: Annotated[AuthenticatedSession, Depends(get_authenticated_session)],
    db: Annotated[AsyncSession, Depends(get_db)],
) -> list[ChatConversationResponse]:
    records = await list_conversations(db, authenticated.user.id)
    return [ChatConversationResponse(**asdict(record)) for record in records]


@router.get(
    "/{conversation_id}/messages",
    response_model=list[ChatMessageResponse],
    summary="获取会话消息",
)
async def get_messages(
    request: Request,
    conversation_id: str,
    authenticated: Annotated[AuthenticatedSession, Depends(get_authenticated_session)],
    db: Annotated[AsyncSession, Depends(get_db)],
    before_sequence: Annotated[int | None, Query(alias="beforeSeq", ge=1)] = None,
    after_sequence: Annotated[int | None, Query(alias="afterSeq", ge=0)] = None,
    limit: Annotated[int, Query(ge=1, le=100)] = 30,
) -> list[ChatMessageResponse]:
    try:
        resolved_id = UUID(conversation_id)
        records = await list_messages(
            db,
            authenticated.user.id,
            resolved_id,
            before_sequence,
            after_sequence,
            limit,
        )
    except (ValueError, ChatActionError):
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="CONVERSATION_NOT_FOUND",
        ) from None
    return [
        _message_response(record, str(request.base_url))
        for record in records
    ]


@router.put(
    "/{conversation_id}/read",
    status_code=status.HTTP_204_NO_CONTENT,
    summary="标记会话已读",
)
async def read_conversation(
    conversation_id: str,
    authenticated: Annotated[AuthenticatedSession, Depends(get_authenticated_session)],
    db: Annotated[AsyncSession, Depends(get_db)],
    through: Annotated[int | None, Query(ge=0)] = None,
) -> None:
    try:
        sequence, peer = await mark_conversation_read(
            db, authenticated.user.id, UUID(conversation_id), through,
        )
        if peer is not None:
            await manager.send_to_users([peer], {
                "type": "conversation.read", "conversationId": str(UUID(conversation_id)),
                "sequence": sequence,
            })
    except (ValueError, ChatActionError):
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="CONVERSATION_NOT_FOUND",
        ) from None


class ChatConnectionManager:
    def __init__(self) -> None:
        self._connections: dict[int, set[WebSocket]] = defaultdict(set)

    def is_connected(self, user_id: int) -> bool:
        return bool(self._connections.get(user_id))

    async def connect(self, user_id: int, websocket: WebSocket) -> None:
        if websocket.application_state == WebSocketState.CONNECTING:
            await websocket.accept()
        self._connections[user_id].add(websocket)

    def disconnect(self, user_id: int, websocket: WebSocket) -> None:
        connections = self._connections.get(user_id)
        if connections is None:
            return
        connections.discard(websocket)
        if not connections:
            self._connections.pop(user_id, None)

    async def send_to_users(self, user_ids: list[int], event: ChatSocketEvent | dict) -> None:
        payload = event if isinstance(event, dict) else event.model_dump(mode="json", by_alias=True)
        for user_id in user_ids:
            for connection in list(self._connections.get(user_id, set())):
                try:
                    await connection.send_json(payload)
                except (RuntimeError, WebSocketDisconnect, OSError):
                    self.disconnect(user_id, connection)


manager = ChatConnectionManager()


@router.post("/images", response_model=ChatMessageResponse, summary="发送私聊图片")
async def post_photo(
    request: Request,
    file: UploadFile,
    client_message_id: Annotated[UUID, Form(alias="clientMessageId")],
    authenticated: Annotated[AuthenticatedSession, Depends(get_authenticated_session)],
    db: Annotated[AsyncSession, Depends(get_db)],
    conversation_id: Annotated[UUID | None, Form(alias="conversationId")] = None,
    recipient_id: Annotated[int | None, Form(alias="recipientBusinessId", gt=0)] = None,
) -> ChatMessageResponse:
    if (conversation_id is None) == (recipient_id is None):
        raise HTTPException(422, detail="INVALID_DESTINATION")
    limit = 5 * 1024 * 1024
    data = await file.read(limit + 1)
    if len(data) > limit:
        raise HTTPException(413, detail="IMAGE_TOO_LARGE")
    if file.content_type != "image/jpeg" or not data.startswith(b"\xff\xd8\xff") or not data.endswith(b"\xff\xd9"):
        raise HTTPException(422, detail="INVALID_IMAGE")
    payload = SendMessagePayload(
        client_message_id=client_message_id, conversation_id=conversation_id,
        recipient_business_id=recipient_id, body="[Photo]",
    )
    try:
        message, members = await send_message(db, authenticated.user.id, payload, image=data)
    except ChatActionError as error:
        raise HTTPException(403, detail=error.code) from None
    result = _message_response(message, str(request.base_url))
    await manager.send_to_users(members, ChatSocketEvent(
        event_id=uuid4(), type="message.created", conversation_id=message.conversation_id,
        sequence=message.sequence, payload=result,
    ))
    return result


@router.get("/images/{message_id}", summary="读取当前会话成员可见的图片")
async def get_photo(
    message_id: UUID,
    authenticated: Annotated[AuthenticatedSession, Depends(get_authenticated_session)],
    db: Annotated[AsyncSession, Depends(get_db)],
    thumbnail: bool = False,
) -> Response:
    preview = cached_preview(message_id) if thumbnail else None
    # 缓存命中仍校验会话成员、删除状态和双向黑名单，只省去读取原图的开销。
    column = ChatMessage.id if preview is not None else ChatMessage.image_jpeg
    data = await db.scalar(
        select(column)
        .where(
            ChatMessage.id == message_id,
            ChatMessage.type == "image",
            ChatMessage.deleted_at.is_(None),
            visible_conversation(authenticated.user.id, ChatMessage.conversation_id),
        )
    )
    if data is None:
        raise HTTPException(404, detail="IMAGE_NOT_FOUND")
    if preview is not None:
        data = preview
    elif thumbnail:
        await db.commit()
        data = await make_preview(message_id, data)
    return Response(data, media_type="image/jpeg", headers={
        "Cache-Control": "private, no-store", "X-Content-Type-Options": "nosniff",
    })


@router.websocket("/ws")
async def chat_websocket(
    websocket: WebSocket,
    db: Annotated[AsyncSession, Depends(get_db)],
) -> None:
    authorization = websocket.headers.get("authorization", "")
    scheme, _, token = authorization.partition(" ")
    # 浏览器无法自定义握手请求头。首帧只做鉴权，令牌不进入网址和访问日志。
    web_client = not authorization and "moki.auth.v1" in websocket.scope.get("subprotocols", [])
    if web_client:
        await websocket.accept(subprotocol="moki.auth.v1")
        try:
            frame = await asyncio.wait_for(websocket.receive(), timeout=5)
            if frame["type"] == "websocket.disconnect":
                return
            text = frame.get("text")
            if not text or len(text) > 8192:
                raise ValueError
            credentials = json.loads(text)
            if not isinstance(credentials, dict) or credentials.get("type") != "auth":
                raise ValueError
            token = credentials.get("token")
            if not isinstance(token, str) or not token:
                raise ValueError
        except (ValueError, asyncio.TimeoutError, RecursionError):
            await websocket.close(code=4401)
            return
    elif scheme.lower() != "bearer" or not token:
        await websocket.close(code=4401)
        return
    authenticated = await find_authenticated_session(db, token)
    if authenticated is None or authenticated.user.status not in {"active", "restricted"}:
        await websocket.close(code=4401)
        return

    user_id = authenticated.user.id
    # 长连接空闲期间释放数据库连接，避免在线用户耗尽连接池。
    await db.commit()
    http_scheme = "https" if websocket.url.scheme == "wss" else "http"
    asset_base_url = f"{http_scheme}://{websocket.url.netloc}"
    await manager.connect(user_id, websocket)
    try:
        if web_client:
            await websocket.send_json({"type": "auth.ready"})
        while True:
            raw_command = await websocket.receive_text()
            try:
                if len(raw_command) > 73728:
                    raise ValueError
                data = json.loads(raw_command)
                if not isinstance(data, dict):
                    raise ValueError
                if str(data.get("type", "")).startswith("call."):
                    if data["type"] in {"call.invite", "call.accept"}:
                        current = await find_authenticated_session(db, token)
                        if not current or current.user.id != user_id or current.user.status != "active":
                            await websocket.close(code=4401)
                            return
                        await db.commit()
                    await calls.signal(db, user_id, websocket, data, manager._connections)
                    continue
                command = ChatSocketCommand.model_validate(data)
                if (
                    command.type == "message.send"
                    and isinstance(command.payload, SendMessagePayload)
                ):
                    message, member_ids = await send_message(
                        db,
                        user_id,
                        command.payload,
                    )
                elif (
                    command.type == "gift.send"
                    and isinstance(command.payload, SendGiftPayload)
                ):
                    message, member_ids = await send_gift(
                        db,
                        user_id,
                        command.payload,
                    )
                else:
                    await websocket.send_json(
                        {"type": "error", "code": "UNSUPPORTED_COMMAND"}
                    )
                    continue
                event = ChatSocketEvent(
                    event_id=uuid4(),
                    type="message.created",
                    conversation_id=message.conversation_id,
                    sequence=message.sequence,
                    payload=_message_response(message, asset_base_url),
                )
                await manager.send_to_users(member_ids, event)
            except (ValidationError, ValueError, RecursionError):
                await db.rollback()
                await websocket.send_json({"type": "error", "code": "INVALID_PAYLOAD"})
            except ChatActionError as error:
                await db.rollback()
                payload = {
                    "type": "error",
                    "code": error.code,
                }
                if command.payload is not None:
                    payload["clientMessageId"] = str(
                        command.payload.client_message_id
                    )
                await websocket.send_json(payload)
    except WebSocketDisconnect:
        pass
    finally:
        manager.disconnect(user_id, websocket)
        call = calls.active.get(user_id)
        if call and websocket in (call.origin, call.destination):
            await calls.end(call, "unavailable")
