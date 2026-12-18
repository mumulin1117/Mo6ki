import asyncio
from collections import OrderedDict
from io import BytesIO
from time import monotonic
from uuid import UUID

from PIL import Image, ImageOps


# 只缓存短时预览，最多 128 张、每张 128 KiB。原图仍只保存在消息表。
_previews: OrderedDict[UUID, tuple[float, bytes]] = OrderedDict()
_preview_workers = asyncio.Semaphore(2)


def cached_preview(message_id: UUID) -> bytes | None:
    now = monotonic()
    while _previews:
        expires, _ = next(iter(_previews.values()))
        if expires > now:
            break
        _previews.popitem(last=False)
    entry = _previews.get(message_id)
    if entry is None:
        return None
    return entry[1]


def _resize_jpeg(original: bytes) -> bytes:
    try:
        with Image.open(BytesIO(original), formats=("JPEG",)) as photo:
            if photo.width * photo.height > 64_000_000 or max(photo.size) > 16384:
                return original
            # 先让 JPEG 解码器缩小图像，再处理方向，避免展开整张手机原图。
            photo.thumbnail((640, 640), Image.Resampling.LANCZOS)
            preview = ImageOps.exif_transpose(photo)
            if preview.mode != "RGB":
                preview = preview.convert("RGB")
            output = BytesIO()
            preview.save(output, format="JPEG", quality=76, subsampling=2)
            if output.tell() < len(original):
                return output.getvalue()
    except (OSError, ValueError, SyntaxError, Image.DecompressionBombError):
        # 老版本已接收的特殊 JPEG 仍走原有显示路径。
        return original
    return original


async def make_preview(message_id: UUID, original: bytes) -> bytes:
    async with _preview_workers:
        cached = cached_preview(message_id)
        if cached is not None:
            return cached
        preview = await asyncio.to_thread(_resize_jpeg, original)
        if preview is not original and len(preview) <= 128 * 1024:
            _previews[message_id] = (monotonic() + 300, preview)
            _previews.move_to_end(message_id)
            if len(_previews) > 128:
                _previews.popitem(last=False)
        return preview
