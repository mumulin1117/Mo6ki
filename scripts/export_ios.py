"""导出可独立编译的 iOS 工程，默认只附带预打包的 H5 资源。"""

import argparse
import re
import shutil
import sys
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
IOS = ROOT / "iOS"
H5 = ROOT / "MuietCafeWorkCorner"
SCHEME = "MoKi.xcodeproj/xcshareddata/xcschemes/MoKi.xcscheme"
FILES = (
    "MoKi.xcodeproj/project.pbxproj",
    "MoKi.xcodeproj/project.xcworkspace/contents.xcworkspacedata",
    SCHEME,
    "MoKi/Info.plist",
    "MoKi/MoKi.entitlements",
    "MoKi/MuietCafeWorkCorner.png",
    "MoKi/AllergySymbolKey.swift",
)


def client_files(editable: bool):
    yield ROOT / "IOS_HANDOFF.md"
    for name in FILES:
        yield IOS / name

    # 只复制应用源码和原生资源，不遍历其他工程配置或 Xcode 用户目录。
    for pattern in ("MoKi/**/*.swift", "MoKi/*.lproj/*.strings", "MoKi/*.lproj/*.storyboard"):
        for path in IOS.glob(pattern):
            if path != IOS / "MoKi/AllergySymbolKey.swift":
                yield path
    for asset in (IOS / "MoKi/Assets.xcassets").rglob("*"):
        if asset.name == "Contents.json" or asset.suffix.lower() in {".png", ".jpg", ".jpeg", ".pdf", ".svg"}:
            yield asset

    if not editable:
        return

    yield IOS / "Tools/bundle_h5.py"
    yield IOS / "Tools/pack_h5.swift"
    yield IOS / "Tools/H5.sha256"
    yield H5 / "index.html"
    yield H5 / "privacy.html"
    yield H5 / "terms.html"
    yield H5 / "assets/design/NOTICES.txt"
    for pattern in ("**/*.js", "**/*.css"):
        yield from H5.glob(pattern)
    for asset in (H5 / "assets").rglob("*"):
        if asset.suffix.lower() in {".png", ".jpg", ".jpeg", ".svg", ".woff2", ".ttf"}:
            yield asset


def remove_sync_action(scheme: Path) -> None:
    # 独立版直接使用已生成的 PNG 和密钥，接收方无需持有维护工具。
    text = scheme.read_text(encoding="utf-8")
    actions = list(re.finditer(r"^[ \t]*<PreActions>.*?</PreActions>[ \t]*\n?", text, re.MULTILINE | re.DOTALL))
    if len(actions) != 1:
        raise ValueError("共享方案中的构建前操作已变化，无法定位 H5 同步步骤。")
    action = actions[0]
    if len(re.findall(r"<ExecutionAction\b", action.group())) != 1 or 'title = "Sync H5 PNG"' not in action.group():
        raise ValueError("共享方案包含其他构建操作，无法只移除 H5 同步步骤。")
    scheme.write_text(text[:action.start()] + text[action.end():], encoding="utf-8")


def export(destination: Path, editable: bool = False) -> None:
    destination = destination.expanduser()
    if destination.is_symlink() or destination.exists():
        raise FileExistsError(f"目标已存在，请选择新的目录：{destination}")
    destination = destination.resolve()
    if any(parent.exists() and parent.samefile(ROOT) for parent in destination.parents):
        raise ValueError("请将导出目录放在工程之外。")

    # 先同步维护工程，确保交付的 PNG 和密钥与本机使用的是同一对文件。
    sys.path.insert(0, str(IOS / "Tools"))
    from bundle_h5 import sync

    sync()
    destination.mkdir(mode=0o700, parents=True)
    try:
        for source in client_files(editable):
            relative = source.relative_to(ROOT)
            if any(part.startswith(".") for part in relative.parts):
                continue
            # 同时拒绝文件和父目录中的符号链接，避免复制工程外的文件。
            if source.resolve() != source or not source.is_file():
                raise ValueError(f"缺少普通源文件或路径包含符号链接：{relative}")
            if not editable and relative.parts[0] == "iOS":
                relative = source.relative_to(IOS)
            target = destination / relative
            target.parent.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(source, target)

        if not editable:
            remove_sync_action(destination / SCHEME)
    except BaseException:
        # 仅清理本次新建的目录，避免把不完整的工程误作交付件。
        shutil.rmtree(destination)
        raise


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("destination", type=Path, help="工程外尚不存在的目标目录")
    parser.add_argument("--editable", action="store_true", help="附带可编辑的 H5 源码及打包脚本")
    args = parser.parse_args()
    try:
        export(args.destination, args.editable)
    except (OSError, ValueError) as error:
        parser.error(str(error))
