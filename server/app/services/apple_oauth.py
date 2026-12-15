from dataclasses import dataclass
from datetime import UTC, datetime, timedelta

from cryptography.fernet import Fernet, InvalidToken
import httpx
import jwt

from app.core.config import settings


APPLE_AUDIENCE = "https://appleid.apple.com"
APPLE_TOKEN_URL = "https://appleid.apple.com/auth/token"
APPLE_REVOKE_URL = "https://appleid.apple.com/auth/revoke"


class AppleOAuthUnavailableError(Exception):
    pass


class AppleOAuthRequestError(Exception):
    pass


@dataclass(frozen=True, slots=True)
class AppleTokenGrant:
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


async def exchange_authorization_code(authorization_code: str) -> str:
    client_id, secret, fernet = _client_secret()
    async with httpx.AsyncClient(timeout=10) as client:
        response = await client.post(
            APPLE_TOKEN_URL,
            data={
                "client_id": client_id,
                "client_secret": secret,
                "code": authorization_code,
                "grant_type": "authorization_code",
            },
        )
    if response.status_code != 200:
        raise AppleOAuthRequestError("Apple authorization code validation failed")
    refresh_token = response.json().get("refresh_token")
    if not isinstance(refresh_token, str) or not refresh_token:
        raise AppleOAuthRequestError("Apple did not return a refresh token")
    return fernet.encrypt(refresh_token.encode()).decode()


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
