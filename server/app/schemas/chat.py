from datetime import datetime
from uuid import UUID

from pydantic import BaseModel, ConfigDict, Field, model_validator


def _to_camel(value: str) -> str:
    parts = value.split("_")
    return parts[0] + "".join(part.title() for part in parts[1:])


class ChatSchema(BaseModel):
    model_config = ConfigDict(alias_generator=_to_camel, populate_by_name=True)


class ChatConversationResponse(ChatSchema):
    id: UUID
    business_id: int
    name: str
    avatar_url: str | None
    last_message: str
    last_message_type: str
    last_image_id: UUID | None = None
    last_message_seq: int
    peer_read_seq: int = 0
    unread_count: int
    is_friend: bool
    updated_at: datetime


class ChatGiftResponse(ChatSchema):
    id: int
    code: str
    name: str
    price_coins: int
    image_url: str


class ChatMessageResponse(ChatSchema):
    id: UUID
    client_message_id: UUID
    conversation_id: UUID
    sender_business_id: int
    sender_name: str
    sender_avatar_url: str | None
    sequence: int
    type: str
    body: str
    gift: ChatGiftResponse | None = None
    created_at: datetime


class SendMessagePayload(ChatSchema):
    client_message_id: UUID
    conversation_id: UUID | None = None
    recipient_business_id: int | None = None
    body: str = Field(min_length=1, max_length=2000)

    @model_validator(mode="after")
    def validate_destination(self) -> "SendMessagePayload":
        if self.conversation_id is None and self.recipient_business_id is None:
            raise ValueError("conversationId or recipientBusinessId is required")
        return self


class SendGiftPayload(ChatSchema):
    client_message_id: UUID
    conversation_id: UUID | None = None
    recipient_business_id: int | None = None
    gift_id: int = Field(gt=0)

    @model_validator(mode="after")
    def validate_destination(self) -> "SendGiftPayload":
        if self.conversation_id is None and self.recipient_business_id is None:
            raise ValueError("conversationId or recipientBusinessId is required")
        return self


class ChatSocketCommand(ChatSchema):
    type: str
    payload: SendMessagePayload | SendGiftPayload | None = None


class ChatSocketEvent(ChatSchema):
    event_id: UUID
    type: str
    conversation_id: UUID
    sequence: int
    payload: ChatMessageResponse
