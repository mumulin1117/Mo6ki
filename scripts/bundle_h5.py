"""将包内页面按 iPhone 屏幕倍率编译成独立 HTML，不依赖在线脚本或本地服务器。"""

import base64
import hashlib
import html as html_text
import json
import re
import sys
from pathlib import Path


def embed_design_asset(match: re.Match, source: Path) -> str:
    # 只内联项目中明确引用的设计资源，不处理远程图片或任意文件路径。
    filename = match.group(1)
    asset = source / "assets" / "design" / filename
    types = {
        ".woff2": "font/woff2",
        ".ttf": "font/ttf",
        ".png": "image/png",
        ".jpg": "image/jpeg",
        ".svg": "image/svg+xml",
    }
    encoded = base64.b64encode(asset.read_bytes()).decode("ascii")
    return f'url("data:{types[asset.suffix]};base64,{encoded}")'


def bundle(source: Path, target: Path, scale: str) -> None:
    html = (source / "index.html").read_text(encoding="utf-8")
    css = (source / "app.css").read_text(encoding="utf-8")
    css = re.sub(r'url\("assets/design/([\w.-]+)"\)', lambda m: embed_design_asset(m, source), css)
    notices = (source / "assets/design/NOTICES.txt").read_text(encoding="utf-8")
    html = html.replace("</body>", f"<template id=\"asset-notices\">{html_text.escape(notices)}</template></body>")
    html = html.replace('<link rel="stylesheet" href="app.css">', f"<style>{css}</style>")
    script_tag = re.compile(r'  <script defer src="([\w-]+\.js)"></script>\n')
    scripts = []
    hashes = []

    for filename in script_tag.findall(html):
        code = (source / filename).read_text(encoding="utf-8")
        if filename == "images.js":
            start = code.index("{", code.index("const imageFiles ="))
            files, length = json.JSONDecoder().raw_decode(code[start:])
            for name, variants in files.items():
                image = variants.get(scale) or variants.get("3") or variants.get("2") or variants["1"]
                data = (source / "assets" / name / image).read_bytes()
                files[name] = {scale: "data:image/png;base64," + base64.b64encode(data).decode("ascii")}
            code = code[:start] + json.dumps(files, ensure_ascii=False) + code[start + length:]

        # 只授权当前构建内的脚本，保持执行顺序，不开启任意内联脚本。
        code = re.sub(r"</script", r"<\/script", code, flags=re.IGNORECASE)
        digest = hashlib.sha256(code.encode("utf-8")).digest()
        hashes.append("'sha256-" + base64.b64encode(digest).decode("ascii") + "'")
        scripts.append("<script>" + code + "</script>")

    html = script_tag.sub("", html)
    html = html.replace("script-src 'self'", "script-src " + " ".join(hashes))
    html = html.replace("style-src 'self' 'unsafe-inline'", "style-src 'unsafe-inline'")
    html = html.replace("</body>", "\n".join(scripts) + "\n</body>")
    target.write_text(html, encoding="utf-8")


if __name__ == "__main__":
    bundle(Path(sys.argv[1]), Path(sys.argv[2]), "2")
    bundle(Path(sys.argv[1]), Path(sys.argv[3]), "3")
