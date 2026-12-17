from dataclasses import dataclass
from datetime import UTC, datetime
from uuid import UUID

from sqlalchemy import and_, exists, func, or_, select
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy.orm import aliased

from app.models.chat import ChatMessage, Conversation, ConversationMember
from app.models.gift import Gift, GiftSend, UserCoinAccount
from app.models.identity import Profile, user_blocks, user_friendships
from app.schemas.chat import SendGiftPayload, SendMessagePayload


@dataclass(frozen=True, slots=True)
class ConversationRecord:
    id: UUID
    business_id: int
    name: str
    avatar_url: str | None
    last_message: str
    last_message_type: str
    last_message_seq: int
    peer_read_seq: int
    unread_count: int
    is_friend: bool
    updated_at: datetime


@dataclass(frozen=True, slots=True)
class MessageRecord:
    id: UUID
    client_message_id: UUID
    conversation_id: UUID
    sender_user_id: int
    sender_business_id: int
    sender_name: str
    sender_avatar_url: str | None
    sequence: int
    type: str
    body: str
    gift: "GiftMessageRecord | None"
    created_at: datetime


@dataclass(frozen=True, slots=True)
class GiftMessageRecord:
    id: int
    code: str
    name: str
    price_coins: int
    image_path: str


class ChatActionError(Exception):
    def __init__(self, code: str) -> None:
        super().__init__(code)
        self.code = code


def _is_friend(current_user_id: int, other_user_id_column):
    return exists().where(
        or_(
            and_(
                user_friendships.c.user_id == current_user_id,
                user_friendships.c.friend_user_id == other_user_id_column,
            ),
            and_(
                user_friendships.c.friend_user_id == current_user_id,
                user_friendships.c.user_id == other_user_id_column,
            ),
        )
    )


async def list_conversations(
    db: AsyncSession,
    current_user_id: int,
) -> list[ConversationRecord]:
    current_member = aliased(ConversationMember)
    other_member = aliased(ConversationMember)
    last_message = aliased(ChatMessage)
    unread_count = (
        select(func.count(ChatMessage.id))
        .where(
            ChatMessage.conversation_id == Conversation.id,
            ChatMessage.seq > current_member.last_read_seq,
            ChatMessage.sender_id != current_user_id,
            ChatMessage.deleted_at.is_(None),
        )
        .correlate(Conversation, current_member)
        .scalar_subquery()
    )
    rows = (
        await db.execute(
            select(
                Conversation.id,
                Profile.business_id,
                Profile.name,
                Profile.avatar_url,
                last_message.body.label("last_message"),
                last_message.type.label("last_message_type"),
                Conversation.last_message_seq,
                other_member.last_read_seq.label("peer_read_seq"),
                unread_count.label("unread_count"),
                _is_friend(current_user_id, other_member.user_id).label("is_friend"),
                Conversation.updated_at,
            )
            .join(
                current_member,
                and_(
                    current_member.conversation_id == Conversation.id,
                    current_member.user_id == current_user_id,
                ),
            )
            .join(
                other_member,
                and_(
                    other_member.conversation_id == Conversation.id,
                    other_member.user_id != current_user_id,
                ),
            )
            .join(Profile, Profile.user_id == other_member.user_id)
            .join(
                last_message,
                and_(
                    last_message.conversation_id == Conversation.id,
                    last_message.seq == Conversation.last_message_seq,
                ),
            )
            .where(
                Conversation.kind == "direct",
                Profile.name.is_not(None),
            )
            .order_by(Conversation.updated_at.desc(), Conversation.id)
        )
    ).all()
    return [
        ConversationRecord(
            id=row.id,
            business_id=row.business_id,
            name=row.name,
            avatar_url=row.avatar_url,
            last_message=row.last_message,
            last_message_type=row.last_message_type,
            last_message_seq=row.last_message_seq,
            peer_read_seq=row.peer_read_seq,
            unread_count=max(0, row.unread_count),
            is_friend=row.is_friend,
            updated_at=row.updated_at,
        )
        for row in rows
    ]


async def mark_conversation_read(
    db: AsyncSession,
    current_user_id: int,
    conversation_id: UUID,
    through: int | None = None,
) -> tuple[int, int | None]:
    member = await db.scalar(
        select(ConversationMember)
        .join(Conversation, Conversation.id == ConversationMember.conversation_id)
        .where(
            ConversationMember.conversation_id == conversation_id,
            ConversationMember.user_id == current_user_id,
        )
        .with_for_update()
    )
    if member is None:
        raise ChatActionError("CONVERSATION_NOT_FOUND")
    conversation = await db.get(Conversation, conversation_id)
    if conversation is None:
        raise ChatActionError("CONVERSATION_NOT_FOUND")
    # 只确认实际展示过的序号，避免并发到达的新消息被提前标为已读。
    sequence = conversation.last_message_seq
    if through is not None:
        sequence = min(sequence, through)
    member.last_read_seq = max(member.last_read_seq, sequence)
    peer_id = await db.scalar(
        select(ConversationMember.user_id).where(
            ConversationMember.conversation_id == conversation_id,
            ConversationMember.user_id != current_user_id,
        )
    )
    await db.commit()
    return member.last_read_seq, peer_id


async def _check_recipient(db: AsyncSession, sender: int, recipient: int) -> None:
    # 删除好友后历史会话仍在，屏蔽必须同时阻止旧会话和新会话发消息、扣款。
    blocked = await db.scalar(select(exists().where(or_(
        and_(user_blocks.c.blocker_user_id == sender, user_blocks.c.blocked_user_id == recipient),
        and_(user_blocks.c.blocker_user_id == recipient, user_blocks.c.blocked_user_id == sender),
    ))))
    if blocked:
        raise ChatActionError("RECIPIENT_NOT_FOUND")


async def _resolve_direct_conversation(
    db: AsyncSession,
    current_user_id: int,
    conversation_id: UUID | None,
    recipient_business_id: int | None,
) -> tuple[Conversation, int]:
    if conversation_id is not None:
        conversation = await db.scalar(
            select(Conversation)
            .join(
                ConversationMember,
                ConversationMember.conversation_id == Conversation.id,
            )
            .where(
                Conversation.id == conversation_id,
                ConversationMember.user_id == current_user_id,
            )
            .with_for_update()
        )
        if conversation is None:
            raise ChatActionError("CONVERSATION_NOT_FOUND")
        target_user_id = await db.scalar(
            select(ConversationMember.user_id).where(
                ConversationMember.conversation_id == conversation.id,
                ConversationMember.user_id != current_user_id,
            )
        )
        if target_user_id is None:
            raise ChatActionError("RECIPIENT_NOT_FOUND")
        await _check_recipient(db, current_user_id, target_user_id)
        return conversation, target_user_id

    target_user_id = await db.scalar(
        select(Profile.user_id).where(
            Profile.business_id == recipient_business_id,
            Profile.user_id != current_user_id,
            Profile.name.is_not(None),
        )
    )
    if target_user_id is None:
        raise ChatActionError("RECIPIENT_NOT_FOUND")
    await _check_recipient(db, current_user_id, target_user_id)
    lower_user_id, upper_user_id = sorted((current_user_id, target_user_id))
    await db.scalar(
        select(
            func.pg_advisory_xact_lock(
                func.hashtext(f"direct-chat:{lower_user_id}:{upper_user_id}")
            )
        )
    )
    first_member = aliased(ConversationMember)
    second_member = aliased(ConversationMember)
    conversation = await db.scalar(
        select(Conversation)
        .join(
            first_member,
            and_(
                first_member.conversation_id == Conversation.id,
                first_member.user_id == current_user_id,
            ),
        )
        .join(
            second_member,
            and_(
                second_member.conversation_id == Conversation.id,
                second_member.user_id == target_user_id,
            ),
        )
        .where(Conversation.kind == "direct")
        .with_for_update()
    )
    if conversation is None:
        conversation = Conversation(kind="direct")
        db.add(conversation)
        await db.flush()
        db.add_all(
            (
                ConversationMember(
                    conversation_id=conversation.id,
                    user_id=current_user_id,
                ),
                ConversationMember(
                    conversation_id=conversation.id,
                    user_id=target_user_id,
                ),
            )
        )
        await db.flush()
    return conversation, target_user_id


async def list_messages(
    db: AsyncSession,
    current_user_id: int,
    conversation_id: UUID,
    before_sequence: int | None,
    after_sequence: int | None,
    limit: int,
) -> list[MessageRecord]:
    membership_exists = await db.scalar(
        select(
            exists().where(
                ConversationMember.conversation_id == conversation_id,
                ConversationMember.user_id == current_user_id,
            )
        )
    )
    if not membership_exists:
        raise ChatActionError("CONVERSATION_NOT_FOUND")

    query = (
        select(ChatMessage, Profile, GiftSend, Gift)
        .join(Profile, Profile.user_id == ChatMessage.sender_id)
        .outerjoin(GiftSend, GiftSend.chat_message_id == ChatMessage.id)
        .outerjoin(Gift, Gift.id == GiftSend.gift_id)
        .where(
            ChatMessage.conversation_id == conversation_id,
            ChatMessage.deleted_at.is_(None),
        )
    )
    if before_sequence is not None:
        query = query.where(ChatMessage.seq < before_sequence)
    if after_sequence is not None:
        query = query.where(ChatMessage.seq > after_sequence)
    rows = (await db.execute(query.order_by(ChatMessage.seq.desc()).limit(limit))).all()
    return [
        _message_record(message, profile, gift_send, gift)
        for message, profile, gift_send, gift in reversed(rows)
    ]


async def send_message(
    db: AsyncSession,
    current_user_id: int,
    payload: SendMessagePayload,
    *,
    image: bytes | None = None,
) -> tuple[MessageRecord, list[int]]:
    normalized_body = payload.body.strip()
    if not normalized_body or len(normalized_body) > 2000:
        raise ChatActionError("INVALID_MESSAGE_BODY")

    existing_message = await db.scalar(
        select(ChatMessage).where(
            ChatMessage.sender_id == current_user_id,
            ChatMessage.client_message_id == payload.client_message_id,
        )
    )
    if existing_message is not None:
        if (image is not None) != (existing_message.type == "image"):
            raise ChatActionError("INVALID_MESSAGE_BODY")
        profile = await db.get(Profile, existing_message.sender_id)
        if profile is None or profile.name is None:
            raise ChatActionError("PROFILE_NOT_FOUND")
        member_ids = list(
            (
                await db.scalars(
                    select(ConversationMember.user_id).where(
                        ConversationMember.conversation_id
                        == existing_message.conversation_id
                    )
                )
            ).all()
        )
        return _message_record(existing_message, profile), member_ids

    conversation, recipient_id = await _resolve_direct_conversation(
        db,
        current_user_id,
        payload.conversation_id,
        payload.recipient_business_id,
    )
    if image is not None and not await db.scalar(select(_is_friend(current_user_id, recipient_id))):
        raise ChatActionError("RECIPIENT_NOT_FOUND")

    conversation.last_message_seq += 1
    conversation.updated_at = datetime.now(UTC)
    message = ChatMessage(
        conversation_id=conversation.id,
        sender_id=current_user_id,
        client_message_id=payload.client_message_id,
        seq=conversation.last_message_seq,
        type="image" if image is not None else "text",
        body=normalized_body,
        image_jpeg=image,
    )
    db.add(message)
    await db.flush()
    profile = await db.get(Profile, current_user_id)
    if profile is None or profile.name is None:
        raise ChatActionError("PROFILE_NOT_FOUND")
    member_ids = list(
        (
            await db.scalars(
                select(ConversationMember.user_id).where(
                    ConversationMember.conversation_id == conversation.id
                )
            )
        ).all()
    )
    await db.commit()
    return _message_record(message, profile), member_ids


async def send_gift(
    db: AsyncSession,
    current_user_id: int,
    payload: SendGiftPayload,
) -> tuple[MessageRecord, list[int]]:
    existing_row = (
        await db.execute(
            select(ChatMessage, GiftSend, Gift)
            .join(GiftSend, GiftSend.chat_message_id == ChatMessage.id)
            .join(Gift, Gift.id == GiftSend.gift_id)
            .where(
                ChatMessage.sender_id == current_user_id,
                ChatMessage.client_message_id == payload.client_message_id,
            )
        )
    ).one_or_none()
    if existing_row is not None:
        message, gift_send, gift = existing_row
        profile = await db.get(Profile, current_user_id)
        if profile is None or profile.name is None:
            raise ChatActionError("PROFILE_NOT_FOUND")
        member_ids = list(
            (
                await db.scalars(
                    select(ConversationMember.user_id).where(
                        ConversationMember.conversation_id == message.conversation_id
                    )
                )
            ).all()
        )
        return _message_record(message, profile, gift_send, gift), member_ids

    gift = await db.scalar(
        select(Gift).where(Gift.id == payload.gift_id, Gift.is_active.is_(True))
    )
    if gift is None:
        raise ChatActionError("GIFT_NOT_FOUND")

    conversation, recipient_user_id = await _resolve_direct_conversation(
        db,
        current_user_id,
        payload.conversation_id,
        payload.recipient_business_id,
    )
    account = await db.scalar(
        select(UserCoinAccount)
        .where(UserCoinAccount.user_id == current_user_id)
        .with_for_update()
    )
    if account is None:
        raise ChatActionError("COIN_ACCOUNT_NOT_FOUND")
    if account.balance_coins < gift.price_coins:
        raise ChatActionError("INSUFFICIENT_COINS")

    account.balance_coins -= gift.price_coins
    account.updated_at = datetime.now(UTC)
    conversation.last_message_seq += 1
    conversation.updated_at = datetime.now(UTC)
    message = ChatMessage(
        conversation_id=conversation.id,
        sender_id=current_user_id,
        client_message_id=payload.client_message_id,
        seq=conversation.last_message_seq,
        type="gift",
        body=gift.name,
    )
    db.add(message)
    await db.flush()
    gift_send = GiftSend(
        sender_id=current_user_id,
        recipient_id=recipient_user_id,
        gift_id=gift.id,
        chat_message_id=message.id,
        cost_coins=gift.price_coins,
        balance_after=account.balance_coins,
    )
    db.add(gift_send)
    await db.flush()

    profile = await db.get(Profile, current_user_id)
    if profile is None or profile.name is None:
        raise ChatActionError("PROFILE_NOT_FOUND")
    member_ids = list(
        (
            await db.scalars(
                select(ConversationMember.user_id).where(
                    ConversationMember.conversation_id == conversation.id
                )
            )
        ).all()
    )
    await db.commit()
    return _message_record(message, profile, gift_send, gift), member_ids


def _message_record(
    message: ChatMessage,
    profile: Profile,
    gift_send: GiftSend | None = None,
    gift: Gift | None = None,
) -> MessageRecord:
    if profile.name is None:
        raise ChatActionError("PROFILE_NOT_FOUND")
    return MessageRecord(
        id=message.id,
        client_message_id=message.client_message_id,
        conversation_id=message.conversation_id,
        sender_user_id=message.sender_id,
        sender_business_id=profile.business_id,
        sender_name=profile.name,
        sender_avatar_url=profile.avatar_url,
        sequence=message.seq,
        type=message.type,
        body=message.body,
        gift=(
            GiftMessageRecord(
                id=gift.id,
                code=gift.code,
                name=gift.name,
                price_coins=gift_send.cost_coins,
                image_path=gift.image_path,
            )
            if gift_send is not None and gift is not None
            else None
        ),
        created_at=message.created_at,
    )
