from urllib.parse import quote

from app.core.config import settings


def gift_image_url(image_path: str, request_base_url: str) -> str:
    configured_base_url = settings.gift_asset_base_url
    if configured_base_url:
        return f"{configured_base_url.rstrip('/')}/{quote(image_path, safe='')}"

    return (
        f"{request_base_url.rstrip('/')}/assets/gifts/"
        f"{quote(image_path, safe='')}"
    )
