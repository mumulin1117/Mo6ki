from dataclasses import dataclass
from datetime import UTC, datetime
from uuid import UUID

from sqlalchemy import and_, case, exists, func, or_, select
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy.orm import aliased

from app.models.chat import ChatMessage, Conversation, ConversationMember
from app.models.gift import Gift, GiftSend, UserCoinAccount
from app.models.identity import Profile, user_friendships
from app.schemas.chat import SendGiftPayload, SendMessagePayload
from app.services.relationships import blocked_between, lock_relationship


@dataclass(frozen=True, slots=True)
class ConversationRecord:
    id: UUID
    business_id: int
    name: str
    avatar_url: str | None
    last_message: str
    last_message_type: str
    last_image_id: UUID | None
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


def visible_conversation(current_user_id: int, conversation_id):
    # 消息和图片在同一次查询中判断成员资格与双向黑名单，旧链接不能绕过权限。
    member = aliased(ConversationMember)
    peer = aliased(ConversationMember)
    return (
        select(1)
        .select_from(member)
        .join(peer, peer.conversation_id == member.conversation_id)
        .where(
            member.conversation_id == conversation_id,
            member.user_id == current_user_id,
            peer.user_id != current_user_id,
            ~blocked_between(current_user_id, peer.user_id),
        )
        .correlate_except(member, peer)
        .exists()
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
                case((
                    and_(last_message.type == "image", last_message.deleted_at.is_(None)),
                    last_message.id,
                )).label("last_image_id"),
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
                ~blocked_between(current_user_id, other_member.user_id),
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
            last_image_id=row.last_image_id,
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
    peer_id = await _locked_peer(db, current_user_id, conversation_id)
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
    await db.commit()
    return member.last_read_seq, peer_id


async def _check_recipient(db: AsyncSession, sender: int, recipient: int) -> None:
    await lock_relationship(db, sender, recipient)
    if await db.scalar(select(blocked_between(sender, recipient))):
        raise ChatActionError("RECIPIENT_NOT_FOUND")


async def _locked_peer(db: AsyncSession, user_id: int, conversation_id: UUID) -> int:
    # 旧会话的发送、重试和已读都先锁双方关系，再锁会话，保持加锁顺序一致。
    peer = aliased(ConversationMember)
    peer_id = await db.scalar(
        select(peer.user_id)
        .select_from(ConversationMember)
        .join(peer, peer.conversation_id == ConversationMember.conversation_id)
        .where(
            ConversationMember.conversation_id == conversation_id,
            ConversationMember.user_id == user_id,
            peer.user_id != user_id,
        )
    )
    if peer_id is None:
        raise ChatActionError("CONVERSATION_NOT_FOUND")
    await _check_recipient(db, user_id, peer_id)
    return peer_id


async def _resolve_direct_conversation(
    db: AsyncSession,
    current_user_id: int,
    conversation_id: UUID | None,
    recipient_business_id: int | None,
) -> tuple[Conversation, int]:
    if conversation_id is not None:
        target_user_id = await _locked_peer(db, current_user_id, conversation_id)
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
    visible = visible_conversation(current_user_id, conversation_id)
    query = (
        select(ChatMessage, Profile, GiftSend, Gift)
        .join(Profile, Profile.user_id == ChatMessage.sender_id)
        .outerjoin(GiftSend, GiftSend.chat_message_id == ChatMessage.id)
        .outerjoin(Gift, Gift.id == GiftSend.gift_id)
        .where(
            ChatMessage.conversation_id == conversation_id,
            ChatMessage.deleted_at.is_(None),
            visible,
        )
    )
    if before_sequence is not None:
        query = query.where(ChatMessage.seq < before_sequence)
    if after_sequence is not None:
        query = query.where(ChatMessage.seq > after_sequence)
    rows = (await db.execute(query.order_by(ChatMessage.seq.desc()).limit(limit))).all()
    if not rows and not await db.scalar(select(visible)):
        raise ChatActionError("CONVERSATION_NOT_FOUND")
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
        peer_id = await _locked_peer(db, current_user_id, existing_message.conversation_id)
        if (image is not None) != (existing_message.type == "image"):
            raise ChatActionError("INVALID_MESSAGE_BODY")
        profile = await db.get(Profile, existing_message.sender_id)
        if profile is None or profile.name is None:
            raise ChatActionError("PROFILE_NOT_FOUND")
        await db.commit()
        return _message_record(existing_message, profile), [current_user_id, peer_id]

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
        peer_id = await _locked_peer(db, current_user_id, message.conversation_id)
        profile = await db.get(Profile, current_user_id)
        if profile is None or profile.name is None:
            raise ChatActionError("PROFILE_NOT_FOUND")
        await db.commit()
        return _message_record(message, profile, gift_send, gift), [current_user_id, peer_id]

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
