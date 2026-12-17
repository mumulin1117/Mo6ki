#!/bin/zsh
set -eu
cd "$(dirname "$0")"
if [[ ! -f .local/最新验证码.txt ]]; then
    echo "请先启动本地服务。"
    exit 1
fi
open -t "$PWD/.local/最新验证码.txt"
