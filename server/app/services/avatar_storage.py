from dataclasses import dataclass
from urllib.parse import quote, unquote, urlparse
from uuid import uuid4

import oss2
from starlette.concurrency import run_in_threadpool


class InvalidAvatarImageError(Exception):
    pass


class AvatarStorageUnavailableError(Exception):
    pass


@dataclass(frozen=True, slots=True)
class StoredAvatar:
    object_key: str
    public_url: str


def avatar_extension(data: bytes) -> str:
    if data.startswith(b"\xff\xd8\xff"):
        return "jpg"
    if data.startswith(b"\x89PNG\r\n\x1a\n"):
        return "png"
    if len(data) >= 12 and data.startswith(b"RIFF") and data[8:12] == b"WEBP":
        return "webp"
    raise InvalidAvatarImageError


def _bucket(
    endpoint: str,
    bucket_name: str,
    access_key_id: str | None,
    access_key_secret: str | None,
) -> oss2.Bucket:
    if not access_key_id or not access_key_secret:
        raise AvatarStorageUnavailableError
    return oss2.Bucket(
        oss2.Auth(access_key_id, access_key_secret),
        endpoint,
        bucket_name,
    )


def _public_base_url(
    endpoint: str,
    bucket_name: str,
    configured_base_url: str | None,
) -> str:
    if configured_base_url:
        return configured_base_url.rstrip("/")
    parsed_endpoint = urlparse(endpoint)
    scheme = parsed_endpoint.scheme or "https"
    hostname = parsed_endpoint.netloc or parsed_endpoint.path
    return f"{scheme}://{bucket_name}.{hostname}".rstrip("/")


async def upload_avatar(
    *,
    endpoint: str,
    bucket_name: str,
    access_key_id: str | None,
    access_key_secret: str | None,
    avatar_prefix: str,
    public_base_url: str | None,
    user_id: int,
    extension: str,
    data: bytes,
) -> StoredAvatar:
    normalized_prefix = avatar_prefix.strip("/")
    object_key = f"{normalized_prefix}/{user_id}/{uuid4().hex}.{extension}"
    content_type = {
        "jpg": "image/jpeg",
        "png": "image/png",
        "webp": "image/webp",
    }[extension]
    bucket = _bucket(
        endpoint,
        bucket_name,
        access_key_id,
        access_key_secret,
    )
    await run_in_threadpool(
        bucket.put_object,
        object_key,
        data,
        {"Content-Type": content_type},
    )
    base_url = _public_base_url(endpoint, bucket_name, public_base_url)
    return StoredAvatar(
        object_key=object_key,
        public_url=f"{base_url}/{quote(object_key, safe='/')}",
    )


async def delete_avatar(
    *,
    endpoint: str,
    bucket_name: str,
    access_key_id: str | None,
    access_key_secret: str | None,
    object_key: str,
) -> None:
    bucket = _bucket(
        endpoint,
        bucket_name,
        access_key_id,
        access_key_secret,
    )
    await run_in_threadpool(bucket.delete_object, object_key)


def owned_avatar_object_key(
    avatar_url: str | None,
    avatar_prefix: str,
    user_id: int,
) -> str | None:
    if not avatar_url:
        return None
    object_key = unquote(urlparse(avatar_url).path.lstrip("/"))
    expected_prefix = f"{avatar_prefix.strip('/')}/{user_id}/"
    return object_key if object_key.startswith(expected_prefix) else None
