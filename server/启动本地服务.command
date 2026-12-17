#!/bin/zsh
set -eu
cd "$(dirname "$0")"
echo "本窗口提供 Mo6ki 本地服务。保持窗口打开，按 Ctrl+C 可停止服务。"
exec .venv/bin/python -B -u local_dev.py --restart
