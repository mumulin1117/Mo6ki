import asyncio
from collections.abc import Callable
from email.message import EmailMessage
from email.utils import formataddr, parseaddr
import hashlib
import secrets
import smtplib
import ssl

from redis.asyncio import Redis

from app.core.config import settings
from app.core.security import constant_time_equal, generate_email_code


class EmailDeliveryError(Exception):
    pass


class EmailCooldown(Exception):
    def __init__(self, seconds: int, expires: int):
        self.seconds = seconds
        self.expires = expires


def _deliver(email: str, code: str, *, locale: str) -> None:
    # 未配置邮件服务时明确失败，不能向用户显示已发送或把验证码写入日志。
    if not settings.smtp_host or not settings.smtp_from:
        raise EmailDeliveryError
    message = EmailMessage()
    # 仅更新收件人看到的名称，继续使用已验证的发信地址。
    sender_address = parseaddr(settings.smtp_from)[1]
    message["From"] = formataddr(("Mivya", sender_address))
    message["To"] = email
    seconds = settings.email_code_ttl_seconds
    if locale == "zh-Hans":
        message["Subject"] = "你的 Mivya 验证码"
        duration = f"{seconds} 秒" if seconds % 60 else f"{seconds // 60} 分钟"
        message.set_content(
            f"你的 Mivya 验证码是 {code}，{duration}内有效。\n\n"
            "请勿将验证码告诉他人。如果不是你本人操作，请忽略此邮件。"
        )
    elif locale == "es":
        message["Subject"] = "Tu código de verificación de Mivya"
        duration = f"{seconds} segundos" if seconds % 60 else f"{seconds // 60} minutos"
        if seconds == 60:
            duration = "1 minuto"
        message.set_content(
            f"Tu código de verificación de Mivya es {code}.\n\n"
            f"Es válido durante {duration}. No lo compartas con nadie. "
            "Si no solicitaste este código, puedes ignorar este correo."
        )
    else:
        message["Subject"] = "Your Mivya verification code"
        duration = f"{seconds} seconds" if seconds % 60 else f"{seconds // 60} minutes"
        if seconds == 60:
            duration = "1 minute"
        message.set_content(
            f"Your Mivya verification code is {code}.\n\n"
            f"It expires in {duration}. Don't share it with anyone. "
            "If you didn't request this code, you can ignore this email."
        )
    context = ssl.create_default_context()
    if settings.smtp_starttls:
        smtp = smtplib.SMTP(settings.smtp_host, settings.smtp_port, timeout=12)
    else:
        smtp = smtplib.SMTP_SSL(settings.smtp_host, settings.smtp_port, context=context, timeout=12)
    with smtp:
        if settings.smtp_starttls:
            smtp.starttls(context=context)
        if settings.smtp_username:
            smtp.login(settings.smtp_username, settings.smtp_password or "")
        smtp.send_message(message, from_addr=sender_address, to_addrs=[email])


def _key(email: str, review: bool) -> str:
    # 关闭审核配置后，待验证的审核请求也不能用于普通邮箱登录。
    prefix = "moki:review:" if review else "moki:login:"
    return prefix + hashlib.sha256(email.encode()).hexdigest()


async def send_email_code(
    redis: Redis, email: str, *, locale: str = "en", deliver: Callable | None = None,
    registration_only: bool = False,
) -> None:
    review_code = settings.review_code_for(email)
    registration_code = settings.registration_code_for(email)
    review = review_code is not None
    key = _key(email, review)
    cooldown = key + ":cooldown"
    delivery = secrets.token_hex(16)
    seconds = settings.email_code_retry_after_seconds
    if not await redis.set(cooldown, delivery, ex=seconds, nx=True):
        raise EmailCooldown(max(1, await redis.ttl(cooldown)), max(0, await redis.ttl(key)))

    # 固定码仅在服务端比对。双码模式下，邮件只发送与固定码不同的随机码。
    code = "review"
    try:
        if registration_only and registration_code is not None:
            # 标记只允许换取新账号的注册凭证，不存储固定码，也不发送邮件。
            code = "registration"
        elif not review or settings.app_review_send_email:
            code = generate_email_code()
            excluded_code = review_code or registration_code
            if excluded_code is not None:
                while constant_time_equal(code, excluded_code.get_secret_value()):
                    code = generate_email_code()
            await asyncio.to_thread(deliver or _deliver, email, code, locale=locale)
    except (EmailDeliveryError, OSError, ValueError, smtplib.SMTPException):
        # 只释放本次发送占用的时间窗，失败时旧验证码仍可使用。
        await redis.eval(
            "if redis.call('get', KEYS[1]) == ARGV[1] then return redis.call('del', KEYS[1]) end",
            1, cooldown, delivery,
        )
        raise EmailDeliveryError from None

    # 迟到的邮件投递结果不能覆盖已经重发的新验证码。
    saved = await redis.eval(
        """
        if redis.call('get', KEYS[1]) ~= ARGV[1] then return 0 end
        redis.call('hset', KEYS[2], 'review', ARGV[2], 'code', ARGV[3], 'remaining', 5)
        redis.call('expire', KEYS[2], ARGV[4])
        return 1
        """,
        2, cooldown, key, delivery, "1" if review else "0", code, settings.email_code_ttl_seconds,
    )
    if not saved:
        raise EmailDeliveryError


async def verify_email_code(redis: Redis, email: str, submitted_code: str) -> str:
    review_code = settings.review_code_for(email)
    registration_code = settings.registration_code_for(email)
    key = _key(email, review_code is not None)
    # 外部输入不能直接作为 Redis 中的用途标记。
    candidate = submitted_code if submitted_code.isdigit() else "invalid"
    matched_review_code = False
    if review_code is not None:
        matched_review_code = constant_time_equal(submitted_code, review_code.get_secret_value())
        if matched_review_code:
            candidate = "review"
        elif not settings.app_review_send_email or not submitted_code.isdigit():
            candidate = "invalid"
    elif registration_code is not None and constant_time_equal(
        submitted_code, registration_code.get_secret_value()
    ):
        candidate = "registration"

    # 两种码共用一次请求、错误次数和过期时间，任一码成功都会原子消费整个请求。
    result = await redis.eval(
        """
        local code = redis.call('hget', KEYS[1], 'code')
        if not code then return 'code_expired' end
        local review_match = ARGV[1] == 'review' and redis.call('hget', KEYS[1], 'review') == '1'
        if review_match or code == ARGV[1] then
            redis.call('del', KEYS[1])
            return 'verified'
        end
        if redis.call('hincrby', KEYS[1], 'remaining', -1) <= 0 then
            redis.call('del', KEYS[1])
            return 'code_attempts_exceeded'
        end
        return 'code_invalid'
        """,
        1, key, candidate,
    )
    # 只有固定码走受限审核会话，真实邮箱验证码保留普通登录语义。
    if matched_review_code and result == "verified":
        return "review_verified"
    if candidate == "registration" and result == "verified":
        return "registration_verified"
    return result
