import hashlib
import hmac
import secrets


def generate_email_code() -> str:
    """Generate a zero-padded six digit email verification code."""
    return f"{secrets.randbelow(1_000_000):06d}"


def generate_auth_token() -> str:
    """Return an opaque bearer token with enough entropy for permanent sessions."""
    return f"moki_{secrets.token_urlsafe(32)}"


def hash_auth_token(token: str) -> str:
    return hashlib.sha256(token.encode("utf-8")).hexdigest()


def constant_time_equal(left: str, right: str) -> bool:
    return hmac.compare_digest(left.encode("utf-8"), right.encode("utf-8"))
