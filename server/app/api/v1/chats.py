from collections import defaultdict
from dataclasses import asdict
from typing import Annotated
from uuid import uuid4

from fastapi import APIRouter, Depends, HTTPException, Query, Request, WebSocket, WebSocketDisconnect, status
from pydantic import ValidationError
from sqlalchemy.ext.asyncio import AsyncSession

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
from app.services.chat import (
    ChatActionError,
    MessageRecord,
    list_conversations,
    list_messages,
    mark_conversation_read,
    send_gift,
    send_message,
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
    from uuid import UUID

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
) -> None:
    from uuid import UUID

    try:
        await mark_conversation_read(db, authenticated.user.id, UUID(conversation_id))
    except (ValueError, ChatActionError):
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="CONVERSATION_NOT_FOUND",
        ) from None


class ChatConnectionManager:
    def __init__(self) -> None:
        self._connections: dict[int, set[WebSocket]] = defaultdict(set)

    async def connect(self, user_id: int, websocket: WebSocket) -> None:
        await websocket.accept()
        self._connections[user_id].add(websocket)

    def disconnect(self, user_id: int, websocket: WebSocket) -> None:
        connections = self._connections.get(user_id)
        if connections is None:
            return
        connections.discard(websocket)
        if not connections:
            self._connections.pop(user_id, None)

    async def send_to_users(self, user_ids: list[int], event: ChatSocketEvent) -> None:
        payload = event.model_dump(mode="json", by_alias=True)
        for user_id in user_ids:
            for connection in list(self._connections.get(user_id, set())):
                try:
                    await connection.send_json(payload)
                except RuntimeError:
                    self.disconnect(user_id, connection)


manager = ChatConnectionManager()


@router.websocket("/ws")
async def chat_websocket(
    websocket: WebSocket,
    db: Annotated[AsyncSession, Depends(get_db)],
) -> None:
    authorization = websocket.headers.get("authorization", "")
    scheme, _, token = authorization.partition(" ")
    if scheme.lower() != "bearer" or not token:
        await websocket.close(code=4401)
        return
    authenticated = await find_authenticated_session(db, token)
    if authenticated is None or authenticated.user.status not in {"active", "restricted"}:
        await websocket.close(code=4401)
        return

    user_id = authenticated.user.id
    http_scheme = "https" if websocket.url.scheme == "wss" else "http"
    asset_base_url = f"{http_scheme}://{websocket.url.netloc}"
    await manager.connect(user_id, websocket)
    try:
        while True:
            raw_command = await websocket.receive_text()
            try:
                command = ChatSocketCommand.model_validate_json(raw_command)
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
            except ValidationError:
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
        manager.disconnect(user_id, websocket)
