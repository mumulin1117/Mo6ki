from sqlalchemy import and_, exists, func, or_, select
from sqlalchemy.ext.asyncio import AsyncSession

from app.models.identity import user_blocks


def blocked_between(first, second):
    # 任意一方仍在拉黑时，双方都不能使用这段关系。
    blocks = user_blocks.c
    return exists().where(or_(
        and_(blocks.blocker_user_id == first, blocks.blocked_user_id == second),
        and_(blocks.blocker_user_id == second, blocks.blocked_user_id == first),
    )).correlate_except(user_blocks)


async def lock_relationship(db: AsyncSession, first_id: int, second_id: int) -> None:
    # 同一对用户的拉黑、解除和消息写入按事务串行，避免检查通过后再被拉黑。
    low, high = sorted((first_id, second_id))
    await db.scalar(select(func.pg_advisory_xact_lock(func.hashtext(f"{low}:{high}"))))
