"""把维护目录的 H5 生成 iOS 工程内配套的 PNG 和密钥。"""

import base64
import fcntl
import hashlib
import html as html_text
import json
import os
import plistlib
import re
import subprocess
from pathlib import Path
from tempfile import TemporaryDirectory


ROOT = Path(__file__).resolve().parents[1]


def resource(source: Path, filename: str) -> Path:
    path = source / filename
    if path.resolve() != path or source not in path.parents:
        raise ValueError(f"资源路径必须位于 H5 目录内，且不能是符号链接：{filename}")
    return path


def embed_design_asset(match: re.Match, source: Path) -> str:
    # 只内联项目中明确引用的设计资源，不处理远程图片或任意文件路径。
    filename = match.group(1)
    asset = resource(source, "assets/design/" + filename)
    types = {
        ".woff2": "font/woff2",
        ".ttf": "font/ttf",
        ".png": "image/png",
        ".jpg": "image/jpeg",
        ".jpeg": "image/jpeg",
        ".svg": "image/svg+xml",
    }
    encoded = base64.b64encode(asset.read_bytes()).decode("ascii")
    return f'url("data:{types[asset.suffix]};base64,{encoded}")'


def bundle(source: Path, scale: str) -> bytes:
    html = resource(source, "index.html").read_text(encoding="utf-8")
    css = resource(source, "app.css").read_text(encoding="utf-8")
    css = re.sub(r"""url\(\s*["']?assets/design/([\w./-]+)["']?\s*\)""",
                 lambda m: embed_design_asset(m, source), css)
    notices = resource(source, "assets/design/NOTICES.txt").read_text(encoding="utf-8")
    # 协议正文跟随 App 发布，点击时只实例化当前语言的模板。
    privacy = resource(source, "privacy.html").read_text(encoding="utf-8")
    terms = resource(source, "terms.html").read_text(encoding="utf-8")
    notices_template = f'<template id="asset-notices">{html_text.escape(notices)}</template>'
    html = html.replace("</body>", privacy + terms + notices_template + "</body>")
    html = html.replace('<link rel="stylesheet" href="app.css">', f"<style>{css}</style>")
    script_tag = re.compile(r"""<script\s+defer\s+src=["']([\w./-]+\.js)["']\s*>\s*</script>""")
    scripts = []
    hashes = []

    for filename in script_tag.findall(html):
        code = resource(source, filename).read_text(encoding="utf-8")
        if filename == "images.js":
            start = code.index("{", code.index("const imageFiles ="))
            files, length = json.JSONDecoder().raw_decode(code[start:])
            for name, variants in files.items():
                image = variants.get(scale) or variants.get("3") or variants.get("2") or variants["1"]
                data = resource(source, f"assets/{name}/{image}").read_bytes()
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
    return html.encode("utf-8")



def sync() -> None:
    source = ROOT.parent / "MuietCafeWorkCorner"
    tools = ROOT / "Tools"
    archive = ROOT / "MoKi/MuietCafeWorkCorner.png"
    keys = ROOT / "MoKi/AllergySymbolKey.swift"
    stamp = tools / "H5.sha256"
    sources = [tools / "pack_h5.swift", ROOT / "MoKi/ShortFictionAnthology.swift"]

    # Debug、Release 和导出共用一对文件，防止并行打包交叉替换。
    with (tools / "pack_h5.swift").open("rb") as lock:
        fcntl.flock(lock, fcntl.LOCK_EX)
        page2x = bundle(source, "2")
        page3x = bundle(source, "3")
        pages = {"2x": page2x}
        if page3x != page2x:
            pages["3x"] = page3x
        payload = plistlib.dumps(pages, fmt=plistlib.FMT_BINARY)
        digest = hashlib.sha256(payload)
        for path in sources + [Path(__file__)]:
            digest.update(path.read_bytes())

        # 同一份页面和工具沿用原来的密钥。PNG 或密钥被单独替换时会成对重建。
        if stamp.is_file() and archive.is_file() and keys.is_file():
            previous = digest.copy()
            previous.update(archive.read_bytes())
            previous.update(keys.read_bytes())
            if stamp.read_text(encoding="ascii").strip() == previous.hexdigest():
                return

        env = os.environ.copy()
        for name in ("SDKROOT", "IPHONEOS_DEPLOYMENT_TARGET", "MACOSX_DEPLOYMENT_TARGET", "SWIFT_EXEC"):
            env.pop(name, None)

        # 两个文件都生成成功后才替换，避免打包失败覆盖可交付的版本。
        with TemporaryDirectory(prefix=".build-h5-", dir=tools) as temporary:
            work = Path(temporary)
            packer = work / "PackH5"
            compiler = ["/usr/bin/xcrun", "--sdk", "macosx", "swiftc", "-o", str(packer)]
            subprocess.run(compiler + [str(path) for path in sources], env=env, check=True)
            subprocess.run([str(packer), str(work)], input=payload, env=env, check=True)
            png = work / archive.name
            swift = work / keys.name
            digest.update(png.read_bytes())
            digest.update(swift.read_bytes())
            (work / stamp.name).write_text(digest.hexdigest() + "\n", encoding="ascii")
            png.replace(archive)
            swift.replace(keys)
            (work / stamp.name).replace(stamp)


if __name__ == "__main__":
    sync()
