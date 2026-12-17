import asyncio
from dataclasses import dataclass
from datetime import UTC, datetime, timedelta

from cryptography.fernet import Fernet, InvalidToken
import httpx
import jwt
from redis.asyncio import Redis

from app.core.config import settings
from app.schemas.auth import AppleSessionRequest, normalize_email


APPLE_AUDIENCE = "https://appleid.apple.com"
APPLE_TOKEN_URL = "https://appleid.apple.com/auth/token"
APPLE_REVOKE_URL = "https://appleid.apple.com/auth/revoke"
_apple_keys = jwt.PyJWKClient("https://appleid.apple.com/auth/keys", timeout=8)


class AppleOAuthUnavailableError(Exception):
    pass


class AppleOAuthRequestError(Exception):
    pass


@dataclass(frozen=True, slots=True)
class AppleTokenGrant:
    subject: str
    email: str | None
    refresh_token: str


def _configuration() -> tuple[str, str, str, str, Fernet]:
    values = (
        settings.apple_client_id,
        settings.apple_team_id,
        settings.apple_key_id,
        settings.apple_private_key,
        settings.apple_token_encryption_key,
    )
    if any(value is None or not value.strip() for value in values):
        raise AppleOAuthUnavailableError("Apple OAuth is not configured")
    client_id, team_id, key_id, private_key, encryption_key = values
    try:
        fernet = Fernet(encryption_key.encode())
    except (ValueError, TypeError) as error:
        raise AppleOAuthUnavailableError("Apple token encryption is not configured") from error
    return client_id, team_id, key_id, private_key.replace("\\n", "\n"), fernet


def _client_secret() -> tuple[str, str, Fernet]:
    client_id, team_id, key_id, private_key, fernet = _configuration()
    now = datetime.now(UTC)
    secret = jwt.encode(
        {
            "iss": team_id,
            "iat": int(now.timestamp()),
            "exp": int((now + timedelta(days=30)).timestamp()),
            "aud": APPLE_AUDIENCE,
            "sub": client_id,
        },
        private_key,
        algorithm="ES256",
        headers={"kid": key_id},
    )
    return client_id, secret, fernet


def apple_sign_in_configured() -> bool:
    # 密钥缺失时先返回服务不可用，避免用户授权后才得知配置错误。
    try:
        _configuration()
    except AppleOAuthUnavailableError:
        return False
    return True


def _verified_claims(token: str, client_id: str) -> dict:
    # 只从 Apple 的固定公钥地址取密钥，不采用客户端指定的验证算法或邮箱。
    try:
        key = _apple_keys.get_signing_key_from_jwt(token)
        return jwt.decode(
            token, key.key, algorithms=["RS256"], issuer=APPLE_AUDIENCE,
            audience=client_id, options={"require": ["iss", "aud", "exp", "iat", "sub"]},
        )
    except jwt.exceptions.PyJWKClientConnectionError:
        raise AppleOAuthUnavailableError from None
    except (jwt.exceptions.PyJWTError, ValueError, TypeError):
        raise AppleOAuthRequestError from None


async def exchange_authorization_code(redis: Redis, payload: AppleSessionRequest) -> AppleTokenGrant:
    try:
        client_id, secret, fernet = _client_secret()
    except (jwt.exceptions.PyJWTError, ValueError, TypeError):
        raise AppleOAuthUnavailableError from None
    challenge = "moki:apple:nonce:" + payload.nonce
    if not await redis.get(challenge):
        raise AppleOAuthRequestError
    claims = await asyncio.to_thread(_verified_claims, payload.identity_token, client_id)
    if claims.get("nonce") != payload.nonce or not await redis.getdel(challenge):
        raise AppleOAuthRequestError
    try:
        async with httpx.AsyncClient(timeout=10) as client:
            response = await client.post(
                APPLE_TOKEN_URL,
                data={
                    "client_id": client_id,
                    "client_secret": secret,
                    "code": payload.authorization_code,
                    "grant_type": "authorization_code",
                },
            )
        grant = response.json()
    except (httpx.HTTPError, ValueError):
        raise AppleOAuthUnavailableError from None
    if not isinstance(grant, dict) or response.status_code >= 500 or grant.get("error") == "invalid_client":
        raise AppleOAuthUnavailableError
    if response.status_code != 200:
        raise AppleOAuthRequestError("Apple authorization code validation failed")
    refresh_token = grant.get("refresh_token")
    identity_token = grant.get("id_token")
    if not isinstance(refresh_token, str) or not refresh_token or not isinstance(identity_token, str):
        raise AppleOAuthRequestError
    # 授权码和设备身份令牌必须属于同一个 Apple 用户。
    exchanged = await asyncio.to_thread(_verified_claims, identity_token, client_id)
    subject = claims["sub"]
    if not isinstance(subject, str) or not subject.strip() or exchanged["sub"] != subject:
        raise AppleOAuthRequestError
    email = None
    for source in (claims, exchanged):
        if source.get("email_verified") not in (True, "true") or not source.get("email"):
            continue
        try:
            verified = normalize_email(source["email"])
        except (ValueError, AttributeError):
            raise AppleOAuthRequestError from None
        if email and email != verified:
            raise AppleOAuthRequestError
        email = verified
    return AppleTokenGrant(subject, email, fernet.encrypt(refresh_token.encode()).decode())


async def revoke_refresh_token(encrypted_refresh_token: str) -> None:
    client_id, secret, fernet = _client_secret()
    try:
        refresh_token = fernet.decrypt(encrypted_refresh_token.encode()).decode()
    except (InvalidToken, UnicodeDecodeError) as error:
        raise AppleOAuthRequestError("Stored Apple token cannot be decrypted") from error
    async with httpx.AsyncClient(timeout=10) as client:
        response = await client.post(
            APPLE_REVOKE_URL,
            data={
                "client_id": client_id,
                "client_secret": secret,
                "token": refresh_token,
                "token_type_hint": "refresh_token",
            },
        )
    if response.status_code != 200:
        raise AppleOAuthRequestError("Apple token revocation failed")
