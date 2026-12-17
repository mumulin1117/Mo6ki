"""仅在开发机运行的入口。数据、验证码及连接密钥与线上环境隔离。"""

import asyncio
import fcntl
import ipaddress
import os
from pathlib import Path
import plistlib
import secrets
import shutil
import socket
import subprocess
import sys
import tempfile
import threading
import time

import asyncpg
import uvicorn
from fastapi import Request
from fastapi.responses import JSONResponse
from fastapi.staticfiles import StaticFiles


ROOT = Path(__file__).resolve().parent
LOCAL = ROOT / ".local"
TOOLS = Path.home() / ".local/share/mo6ki/local-server"
INBOX = LOCAL / "最新验证码.txt"
EMPTY_INBOX = "在 App 中点发送验证码后，重新打开此文件查看最新的六位验证码。\n"
INBOX_LOCK = threading.Lock()
RESTART = LOCAL / "restart"
PORT = 8001


def tool(folder: str, name: str) -> str:
    path = TOOLS / folder / "bin" / name
    if path.is_file():
        return str(path)
    installed = shutil.which(name)
    if installed:
        return installed
    raise SystemExit(f"本机缺少 {name}，请安装 PostgreSQL 17 和 Redis。")


def start_databases() -> None:
    # 两个数据库只接受当前用户私有目录内的 Unix 套接字连接。
    data = TOOLS / "data"
    pg_ctl = tool("pgsql", "pg_ctl")
    if not (data / "PG_VERSION").is_file():
        subprocess.run([
            tool("pgsql", "initdb"), "-D", data, "-U", "moki_local",
            "--locale=C", "--encoding=UTF8", "--auth-local=trust", "--auth-host=reject",
        ], check=True)
    if subprocess.run([pg_ctl, "-D", data, "status"], stdout=subprocess.DEVNULL).returncode:
        subprocess.run([
            pg_ctl, "-D", data, "-l", TOOLS / "postgres.log",
            "-o", f"-k {TOOLS} -c listen_addresses='' -c unix_socket_permissions=0700", "-w", "start",
        ], check=True)
    if not (TOOLS / "database-created").exists():
        subprocess.run([
            tool("pgsql", "createdb"), "-h", TOOLS, "-U", "moki_local", "moki_dev",
        ], check=True)
        (TOOLS / "database-created").touch()
    os.environ["MOKI_DATABASE_URL"] = f"postgresql+asyncpg://moki_local@/moki_dev?host={TOOLS}"

    redis_socket = TOOLS / "redis.sock"
    # 异常退出可能留下套接字文件，必须确认是否仍有进程监听。
    with socket.socket(socket.AF_UNIX, socket.SOCK_STREAM) as client:
        running = client.connect_ex(str(redis_socket)) == 0
    if not running:
        subprocess.run([
            tool("redis", "redis-server"), "--bind", "127.0.0.1", "--port", "0",
            "--unixsocket", redis_socket, "--unixsocketperm", "700",
            "--dir", TOOLS, "--pidfile", TOOLS / "redis.pid", "--logfile", TOOLS / "redis.log",
            "--daemonize", "yes", "--save", "", "--appendonly", "no",
        ], check=True)
    os.environ["MOKI_REDIS_URL"] = f"unix://{redis_socket}?db=0"
    subprocess.run([sys.executable, "-m", "alembic", "upgrade", "head"], cwd=ROOT, check=True)


async def configure_sandbox_products() -> None:
    # 只连接本机开发库。迁移仍维护正式目录，沙盒沿用原套餐的金币数、价格和排序。
    products = (
        ("thvrndnyludgziji", "zww_1"),
        ("ategnbwftghjiekk", "zww_2"),
    )
    db = await asyncpg.connect(host=str(TOOLS), database="moki_dev", user="moki_local")
    try:
        async with db.transaction():
            for original_id, sandbox_id in products:
                product = await db.fetchrow(
                    """INSERT INTO coin_purchase_products
                           (product_id, title, amount_coins, price_display, sort_order, is_visible)
                       SELECT $2, title, amount_coins, price_display, sort_order, true
                       FROM coin_purchase_products WHERE product_id = $1
                       ON CONFLICT (product_id) DO UPDATE SET
                           title = EXCLUDED.title,
                           amount_coins = EXCLUDED.amount_coins,
                           price_display = EXCLUDED.price_display,
                           sort_order = EXCLUDED.sort_order,
                           is_visible = true,
                           updated_at = now()
                       RETURNING product_id, price_display, amount_coins""",
                    original_id, sandbox_id,
                )
                if product is None:
                    raise RuntimeError(f"本地金币目录缺少原商品 {original_id}，已取消本次切换。")
                # 历史订单仍引用原商品，不能改写主键或删除原记录。
                await db.execute(
                    """UPDATE coin_purchase_products SET is_visible = false, updated_at = now()
                       WHERE product_id = $1 AND is_visible""",
                    original_id,
                )
                print(f"本地沙盒商品 {product['product_id']}  {product['price_display']}  {product['amount_coins']} 金币")
    finally:
        await db.close()


def local_address() -> str:
    # 只绑定 Mac 的一个内网地址，不将开发接口监听到公网或 VPN。
    for device in ("en0", "en1", "en2"):
        result = subprocess.run(["/usr/sbin/ipconfig", "getifaddr", device], capture_output=True, text=True)
        if not result.stdout.strip():
            continue
        address = ipaddress.ip_address(result.stdout.strip())
        if address.is_private and not address.is_loopback and not address.is_link_local:
            return str(address)
    return "127.0.0.1"


def prepare_client(address: str) -> str:
    key_path = LOCAL / "access"
    if not key_path.exists():
        key_path.write_text(secrets.token_hex(32))
    key = key_path.read_text().strip()
    info = plistlib.loads((ROOT.parent / "MoKi/Info.plist").read_bytes())
    info["MoKiLocalHost"] = address
    info["MoKiLocalAccess"] = key
    info["NSLocalNetworkUsageDescription"] = "Connect to the Mo6ki development server on your Mac."
    info["NSAppTransportSecurity"] = {
        "NSAllowsLocalNetworking": True,
        "NSExceptionDomains": {
            host: {"NSExceptionAllowsInsecureHTTPLoads": True}
            for host in ("127.0.0.1", address)
        },
    }
    (LOCAL / "Info.plist").write_bytes(plistlib.dumps(info))
    (LOCAL / "Client.xcconfig").write_text(
        "INFOPLIST_FILE = server/.local/Info.plist\n"
        # 沿用 Fastlane 的默认开发团队，只给本机 Debug 真机包启用自动签名。
        "CODE_SIGN_STYLE[sdk=iphoneos*] = Automatic\n"
        "DEVELOPMENT_TEAM[sdk=iphoneos*] = CR9QKFJ3L9\n"
        "SWIFT_ACTIVE_COMPILATION_CONDITIONS = $(inherited) MOKI_LOCAL\n"
    )
    return key


def local_delivery(email: str, code: str, *, locale: str) -> None:
    # 不在接口、日志或网页中暴露验证码。重发只替换上一封本机邮件。
    from app.core.config import settings
    expires = time.localtime(time.time() + settings.email_code_ttl_seconds)
    with tempfile.NamedTemporaryFile(mode="w", encoding="utf-8", dir=LOCAL, delete=False) as item:
        item.write(f"Mo6ki 本地开发收件箱\n收件人　{email}\n验证码　{code}\n有效期至　{time.strftime('%H:%M:%S', expires)}\n")
    with INBOX_LOCK:
        os.replace(item.name, INBOX)


async def maintain_local_server(server: uvicorn.Server) -> None:
    from app.core.config import settings
    while True:
        await asyncio.sleep(2)
        if RESTART.exists():
            server.should_exit = True
            return
        with INBOX_LOCK:
            if INBOX.exists() and time.time() - INBOX.stat().st_mtime >= settings.email_code_ttl_seconds:
                INBOX.write_text(EMPTY_INBOX)


async def serve(address: str, key: str) -> None:
    await configure_sandbox_products()
    from app.main import app

    app.state.local_delivery = local_delivery
    # 只公开本地测试用户的头像目录，验证码和开发密钥仍留在私有目录。
    portraits = LOCAL / "demo-portraits"
    if portraits.is_dir():
        app.mount("/assets/demo-portraits", StaticFiles(directory=portraits), name="demo_portraits")

    @app.middleware("http")
    async def local_access(request: Request, call_next):
        # 管理、日志和文档只留在 Mac。本地调试包使用独立开发密钥。
        path = request.url.path
        if not request.client or request.client.host != "127.0.0.1":
            if not path.startswith(("/api/v1/", "/assets/")) or path.startswith(("/api/v1/admin", "/api/v1/moderation/admin")):
                return JSONResponse({"detail": "Not found"}, status_code=404)
            if not path.startswith(("/assets/", "/api/v1/health/")):
                supplied = request.headers.get("x-moki-development", "")
                if not secrets.compare_digest(supplied.encode(), key.encode()):
                    return JSONResponse({"detail": "local_client_mismatch"}, status_code=403)
        return await call_next(request)

    # 真机上的包内文档使用回环来源以支持媒体采集。实际请求仍校验开发密钥。
    from starlette.middleware.cors import CORSMiddleware
    app.add_middleware(
        CORSMiddleware, allow_origins=["http://127.0.0.1:8001"],
        allow_methods=["GET", "POST", "PATCH", "PUT", "DELETE"],
        allow_headers=["Authorization", "Content-Type", "Accept-Language", "X-MoKi-Development"],
    )

    sockets = []
    for host in dict.fromkeys(("127.0.0.1", address)):
        sock = socket.create_server((host, PORT))
        sockets.append(sock)
        print(f"本地 API  http://{host}:{PORT}", flush=True)
    config = uvicorn.Config(app, proxy_headers=False, access_log=False, log_level="info")
    server = uvicorn.Server(config)
    cleanup = asyncio.create_task(maintain_local_server(server))
    try:
        await server.serve(sockets=sockets)
    finally:
        cleanup.cancel()
        for sock in sockets:
            sock.close()


if __name__ == "__main__":
    os.umask(0o077)
    LOCAL.mkdir(mode=0o700, exist_ok=True)
    TOOLS.mkdir(mode=0o700, parents=True, exist_ok=True)
    os.chdir(LOCAL)
    with (LOCAL / "server.pid").open("a+") as lock:
        try:
            fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
        except BlockingIOError:
            if "--restart" not in sys.argv:
                raise SystemExit("本地服务已经启动。")
            # 让旧进程自行关闭监听，避免按可能过期的进程号结束无关程序。
            RESTART.touch()
            fcntl.flock(lock, fcntl.LOCK_EX)
        RESTART.unlink(missing_ok=True)
        lock.seek(0)
        lock.truncate()
        lock.write(str(os.getpid()))
        lock.flush()
        for name in list(os.environ):
            if name.startswith("MOKI_"):
                del os.environ[name]
        start_databases()
        address = local_address()
        key = prepare_client(address)
        from app.core.config import settings
        if not INBOX.exists() or time.time() - INBOX.stat().st_mtime >= settings.email_code_ttl_seconds:
            INBOX.write_text(EMPTY_INBOX)
        try:
            asyncio.run(serve(address, key))
        finally:
            if not RESTART.exists():
                INBOX.write_text(EMPTY_INBOX)
            lock.truncate(0)
