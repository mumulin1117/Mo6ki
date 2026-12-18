"""为指定的本机开发账号一次性准备饭局、好友、私聊和金币。不会随服务启动执行。"""

import argparse
import asyncio
import base64
from dataclasses import dataclass
from datetime import date, datetime, timedelta
import json
from pathlib import Path

import asyncpg


ROOT = Path(__file__).resolve().parent
SOCKET = Path.home() / ".local/share/mo6ki/local-server"
PORTRAITS = ROOT / ".local/demo-portraits"
COVERS = ROOT.parent / "MuietCafeWorkCorner/assets/design"

# 使用保留域名，不生成登录身份、会话、验证码或外发通知。
PEOPLE = {
    "maya": ("Maya Brooks", 27, "Coffee, film cameras and slow weekends.", ["coffee", "photography"]),
    "leo": ("Leo Park", 29, "Always looking for another great bowl of ramen.", ["ramen", "travel"]),
    "ella": ("Ella Rivera", 26, "I love tiny tapas bars and live music.", ["food", "music"]),
    "noah": ("Noah Reed", 30, "Ask me about movies and the best pizza in town.", ["film", "food"]),
    "zoe": ("Zoe Miller", 28, "Sunday markets, art galleries and long lunches.", ["art", "coffee"]),
}


@dataclass(frozen=True)
class Dinner:
    title: str
    venue: str
    area: str
    street: str
    offset: timedelta
    status: str
    capacity: int
    # 第一位是发起人。数据库只在 plans.host_id 存放发起人身份。
    active: tuple[str, ...]
    private: bool = False
    invited: tuple[str, ...] = ()
    declined: tuple[str, ...] = ()
    waiting_for: tuple[str, ...] = ()
    feedback: str | None = None


DINNERS = [
    Dinner("Tapas & vinyl", "Café Vinilo", "Malasaña", "Calle del Pez 14",
           timedelta(minutes=-110), "in_progress", 3, ("ella", "me", "noah")),
    Dinner("Pasta night", "Casa Oliva", "Chamberí", "Calle de Ponzano 21",
           timedelta(minutes=-20), "in_progress", 3, ("me", "zoe", "leo")),
    Dinner("Ramen after work", "Nori House", "Chueca", "Calle de Gravina 9",
           timedelta(minutes=15), "confirmed", 3, ("leo", "me", "ella")),
    Dinner("Paella for four", "Arroz y Mar", "La Latina", "Cava Baja 17",
           timedelta(days=1), "confirmed", 4, ("noah", "ella", "me", "maya"), waiting_for=("me",)),
    Dinner("Dim sum club", "Bambú", "Chamberí", "Calle de Luchana 12",
           timedelta(days=2), "confirmed", 3, ("zoe", "me", "ella"), waiting_for=("ella",)),
    Dinner("Garden supper", "El Patio Verde", "Chueca", "Calle de Hortaleza 23",
           timedelta(days=3), "confirmed", 3, ("me", "leo", "zoe")),
    Dinner("Tacos & travel stories", "Maíz Azul", "Malasaña", "Calle del Espíritu Santo 6",
           timedelta(days=4), "open", 5, ("me", "maya")),
    Dinner("Coffee and photo walks", "Café Luz", "La Latina", "Plaza de la Paja 8",
           timedelta(days=5), "open", 4, ("maya", "me")),
    Dinner("Pizza on the terrace", "Forno Alto", "Chueca", "Calle de Pelayo 15",
           timedelta(days=6), "open", 4, ("ella", "me"), private=True),
    Dinner("Friends at sunset", "Mesa Rosa", "La Latina", "Cava Alta 11",
           timedelta(days=7), "open", 5, ("me", "ella"), private=True, invited=("noah",), declined=("zoe",)),
    Dinner("Dumpling workshop", "Wonton Club", "Chamberí", "Calle de Santa Engracia 31",
           timedelta(days=8), "open", 3, ("noah",), private=True, invited=("me",)),
    Dinner("Brunch & books", "Café Tinta", "Malasaña", "Calle de la Palma 5",
           timedelta(days=9), "open", 4, ("zoe",), private=True, declined=("me",)),
    Dinner("A table of six", "Casa Coral", "La Latina", "Calle de Segovia 18",
           timedelta(days=-1), "completed", 6, ("ella", "me", "leo", "maya", "noah", "zoe")),
    Dinner("Market lunch", "Mercado Sol", "Chueca", "Calle de Augusto Figueroa 3",
           timedelta(days=-3), "completed", 3, ("me", "noah", "zoe"),
           feedback="Loved the little shared plates and the conversation about weekend markets."),
    Dinner("Rainy day picnic", "Huerto Sur", "Chamberí", "Plaza de Olavide 4",
           timedelta(days=-5), "cancelled", 4, ("me", "ella")),
    Dinner("Noodles at noon", "Casa Soba", "Malasaña", "Calle de San Vicente Ferrer 24",
           timedelta(days=-7), "open", 4, ("noah", "me")),
]


def import_portraits(path: Path) -> None:
    # HTML 只作为静态素材包读取，不执行其中的脚本。头像作为本地资料长期使用。
    source = path.read_text(encoding="utf-8")
    marker = "window.__TABLEMATE_ASSETS__="
    assets, _ = json.JSONDecoder().raw_decode(source, source.index(marker) + len(marker))
    PORTRAITS.mkdir(mode=0o700, parents=True, exist_ok=True)
    for key in PEOPLE:
        encoded = assets[f"./assets/portrait-{key}.jpg"]
        data = base64.b64decode(encoded.removeprefix("data:image/jpeg;base64,"), validate=True)
        if not data.startswith(b"\xff\xd8") or len(data) > 5 * 1024 * 1024:
            raise ValueError("头像不是有效的 JPEG 素材")
        (PORTRAITS / f"{key}.jpg").write_bytes(data)


async def create_contacts(db, owner, now):
    ids = {"me": owner["id"]}
    for key, (name, age, bio, interests) in PEOPLE.items():
        email = f"dinner-{owner['business_id']}-{key}@example.invalid"
        uid = await db.fetchval(
            "INSERT INTO users (email, created_at) VALUES ($1, $2) RETURNING id",
            email, now - timedelta(days=45),
        )
        ids[key] = uid
        avatar = None
        if (PORTRAITS / f"{key}.jpg").is_file():
            avatar = f"http://127.0.0.1:8001/assets/demo-portraits/{key}.jpg"
        await db.execute(
            """INSERT INTO profiles (
                user_id, name, bio, birth_date, avatar_url, city_code, created_at,
                meal_price_preference_id, dietary_preference_id, social_preference_id
            ) VALUES (
                $1, $2, $3, $4, $5, 'MAD', $6,
                (SELECT id FROM meal_price_preferences WHERE code='usd_25_40'),
                (SELECT id FROM dietary_preferences WHERE code='no_preference'),
                (SELECT id FROM social_preferences WHERE code='balanced')
            )""",
            uid, name, bio, date(now.year - age, 1, 10), avatar, now - timedelta(days=45),
        )
        await db.execute(
            """INSERT INTO user_interests (user_id, interest_id)
               SELECT $1, id FROM interests WHERE code = ANY($2::text[])""", uid, interests,
        )
        await db.execute(
            """INSERT INTO user_languages (user_id, language_id)
               SELECT $1, id FROM languages WHERE code IN ('english', 'spanish')""", uid,
        )

    for key in ("ella", "noah", "zoe"):
        first, second = sorted((ids["me"], ids[key]))
        await db.execute(
            "INSERT INTO user_friendships (user_id, friend_user_id, created_at) VALUES ($1, $2, $3)",
            first, second, now - timedelta(days=18),
        )
    await db.executemany(
        """INSERT INTO user_friend_requests (requester_user_id, recipient_user_id, created_at)
           VALUES ($1, $2, $3)""",
        [(ids["me"], ids["maya"], now - timedelta(minutes=14)),
         (ids["leo"], ids["me"], now - timedelta(minutes=6))],
    )
    return ids

async def create_dinners(db, ids, now):
    covers = [(COVERS / f"dinner-group-{style}.jpg").read_bytes() for style in ("cozy", "bistro", "shared")]
    areas = await db.fetch("SELECT id, area_name FROM locations WHERE city_code='MAD' AND area_name IS NOT NULL")
    locations = {row["area_name"]: row["id"] for row in areas}
    created = []
    for index, dinner in enumerate(DINNERS):
        host = dinner.active[0]
        full = dinner.status in {"confirmed", "in_progress", "completed"}
        if full != (len(dinner.active) == dinner.capacity):
            raise ValueError(f"{dinner.title} 的成桌状态与人数不一致")
        if len(dinner.active) + len(dinner.invited) > dinner.capacity:
            raise ValueError(f"{dinner.title} 的邀请人数超额")
        start = now + dinner.offset
        created_at = min(now, start) - timedelta(days=2)
        booked_at = None
        if full and not dinner.waiting_for and host != "me":
            booked_at = created_at + timedelta(hours=8)
        venue_id = await db.fetchval(
            """INSERT INTO venues (provider, provider_place_id, name, location_id, created_at)
               VALUES ('moki_custom', $1, $2, $3, $4) RETURNING id""",
            f"demo:{ids['me']}:{index}", dinner.venue, locations[dinner.area], created_at,
        )
        plan = await db.fetchrow(
            """INSERT INTO plans (
                host_id, venue_id, kind, title, meeting_address, cover_jpeg,
                starts_at, ends_at, capacity, join_policy, status, restaurant_booked_at,
                estimated_price_min, estimated_price_max, currency_code, created_at
            ) VALUES ($1, $2, 'dinner', $3, $4, $5, $6, $7, $8, $9, $10, $11, 25, 40, 'USD', $12)
            RETURNING id, status, title""",
            ids[host], venue_id, dinner.title, dinner.street, covers[index % len(covers)],
            start, start + timedelta(hours=2), dinner.capacity,
            "invite_only" if dinner.private else "automatic", dinner.status, booked_at, created_at,
        )
        for key in dinner.active + dinner.invited + dinner.declined:
            invited_at = decided_at = activated_at = attendance = checked_in = None
            status = "active"
            if dinner.private and key != host:
                invited_at = created_at + timedelta(minutes=15)
                if key not in dinner.invited:
                    decided_at = created_at + timedelta(hours=1)
            if key in dinner.invited:
                status = "pending"
            elif key in dinner.declined:
                status = "rejected"
            elif key == host:
                activated_at = created_at
            else:
                activated_at = created_at + timedelta(hours=1)
                if full and key not in dinner.waiting_for:
                    attendance = created_at + timedelta(hours=3)
            if status == "active" and dinner.status in {"in_progress", "completed"}:
                checked_in = start - timedelta(minutes=4)
            feedback = dinner.feedback if key == "me" else None
            await db.execute(
                """INSERT INTO plan_memberships (
                    plan_id, user_id, status, invited_at, decided_at, activated_at,
                    attendance_confirmed_at, checked_in_at, feedback_topic, feedback_text, created_at
                ) VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10, $11)""",
                plan["id"], ids[key], status, invited_at, decided_at, activated_at,
                attendance, checked_in, "overall" if feedback else None, feedback, invited_at or activated_at,
            )
        created.append(plan)
    return created


async def create_chat(db, ids, peer, last_at, unread, lines):
    # 消息序号、会话最后一条消息和双方阅读位置必须一致。
    first_at = last_at - timedelta(minutes=3 * (len(lines) - 1))
    conversation_id = await db.fetchval(
        """INSERT INTO conversations (last_message_seq, created_at, updated_at)
           VALUES ($1, $2, $3) RETURNING id""", len(lines), first_at, last_at,
    )
    await db.executemany(
        """INSERT INTO conversation_members (conversation_id, user_id, last_read_seq, joined_at)
           VALUES ($1, $2, $3, $4)""",
        [(conversation_id, ids["me"], len(lines) - unread, first_at),
         (conversation_id, ids[peer], len(lines), first_at)],
    )
    for seq, (sender, message) in enumerate(lines, 1):
        await db.execute(
            """INSERT INTO chat_messages (conversation_id, sender_id, client_message_id, seq, body, created_at)
               VALUES ($1, $2, gen_random_uuid(), $3, $4, $5)""",
            conversation_id, ids[sender], seq, message, first_at + timedelta(minutes=3 * (seq - 1)),
        )
    return len(lines)


async def prepare_account(db, email, business_id, prototype):
    # 按邮箱和公开编号同时锁定账号。重复运行不恢复已处理申请，也不补回花掉的金币。
    owner = await db.fetchrow(
        """SELECT u.id, p.business_id, now() AS local_now
           FROM users u JOIN profiles p ON p.user_id = u.id
           WHERE u.email = $1 AND p.business_id = $2 AND u.status = 'active' AND u.deleted_at IS NULL
           FOR UPDATE OF u""", email, business_id,
    )
    if not owner:
        raise SystemExit("本机未找到同时匹配邮箱和编号的有效账号。")
    if await db.fetchval(
        "SELECT EXISTS (SELECT 1 FROM users WHERE email=$1)",
        f"dinner-{business_id}-maya@example.invalid",
    ):
        return "本地测试数据已经创建，未改动现有记录和余额。"

    if prototype:
        import_portraits(prototype)
    now = owner["local_now"]
    balance = await db.fetchval(
        """INSERT INTO user_coin_accounts (user_id, balance_coins) VALUES ($1, 500)
           ON CONFLICT (user_id) DO UPDATE SET balance_coins=500, updated_at=now()
           WHERE user_coin_accounts.balance_coins <= 500 RETURNING balance_coins""", owner["id"],
    )
    if balance is None:
        raise SystemExit("账号余额已超过 500，取消写入以保留原余额。")
    ids = await create_contacts(db, owner, now)
    dinners = await create_dinners(db, ids, now)
    count = await create_chat(db, ids, "ella", now - timedelta(minutes=2), 2, [
        ("ella", "I found a little terrace for our next pizza night."),
        ("me", "That sounds great. Is it near the metro?"),
        ("ella", "Just around the corner from Chueca."),
        ("ella", "I’ll save you a seat by the window!"),
    ])
    count += await create_chat(db, ids, "noah", now - timedelta(minutes=25), 1, [
        ("noah", "Want to make dumplings together next week?"),
        ("me", "Yes! I can bring the dipping sauce."),
        ("noah", "Perfect. I sent you the dinner invite."),
    ])
    count += await create_chat(db, ids, "zoe", now - timedelta(days=1, hours=3), 0, [
        ("me", "Do you still have the name of that café?"),
        ("zoe", "Café Tinta, on Calle de la Palma. Try the almond cake!"),
    ])
    return (f"本机账号 {business_id}，余额 {balance}，新增饭局 {len(dinners)} 场，"
            f"发出和收到申请各 1 条，好友私聊 3 组共 {count} 条消息。")


async def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--email", required=True)
    parser.add_argument("--business-id", type=int, required=True)
    parser.add_argument("--prototype", type=Path, help="从本地平铺 HTML 提取五位测试用户的头像")
    args = parser.parse_args()
    # 固定本机套接字，不读取部署环境中的连接配置。
    db = await asyncpg.connect(host=str(SOCKET), database="moki_dev", user="moki_local")
    try:
        async with db.transaction():
            result = await prepare_account(db, args.email.strip().lower(), args.business_id, args.prototype)
        print(result)
    finally:
        await db.close()


if __name__ == "__main__":
    asyncio.run(main())
