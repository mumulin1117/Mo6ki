#!/bin/sh
set -eu

cd "$(dirname "$0")/.."
destination="$HOME/Downloads/Mivya-Xcode-$(date +%Y%m%d-%H%M%S)"
if [ -e "$destination.zip" ] || [ -L "$destination.zip" ]; then
    echo "同名压缩包已经存在，请稍后重试。"
    exit 1
fi
/usr/bin/python3 -B scripts/export_ios.py "$destination"
/usr/bin/ditto -c -k --norsrc --noextattr --keepParent "$destination" "$destination.zip"
echo "已生成独立工程和可直接发送的压缩包。"
echo "$destination.zip"
