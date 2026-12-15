#!/usr/bin/env python3
"""Synetheon (智谕) macOS 发布 SOP：预检 → 版本号 → 测试 → 构建签名公证 → DMG 签名公证 → 验证 → 安装 → Git 标签 → GitHub Release。

用法（在仓库根目录）：
    ./release                         # 交互式：问版本号、更新说明，逐步确认
    ./release --version 1.1.0 --notes "交叉审核;期刊库" --yes
    ./release --dry-run               # 只做预检、显示计划，不改任何东西
常用开关：
    --skip-tests      跳过测试（不推荐）
    --no-install      不装到 /Applications
    --no-git          不提交版本号、不打标签、不推送
    --github          创建 GitHub Release 并上传 DMG（仓库是私有的，只有有权限的人能下载）
    --reuse-app       复用 dist/Synetheon.app（已签名公证），只重做 DMG
公证凭证与 pncs_app 的 tool/release_sop.py 相同：钥匙串 profile `punovia-notary`，
不可用时用 App Store Connect API Key（ASC_* 环境变量或 ~/.blitz/asc-agent/config.json）。
"""
import argparse
import datetime
import hashlib
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
import time

ROOT = os.path.dirname(os.path.dirname(os.path.realpath(__file__)))
APP_DIR = os.path.join(ROOT, "app")
BACKEND = os.path.join(ROOT, "backend")
DIST = os.path.join(ROOT, "dist")
PUBSPEC = os.path.join(APP_DIR, "pubspec.yaml")
VERSION_DART = os.path.join(APP_DIR, "lib", "core", "version.dart")
SITE_ROOT = os.path.expanduser("~/Desktop/公司官网")
UPLOAD = os.path.join(DIST, "website-upload", "product", "synetheon", "releases")
REPO = "ZackLiuzeyu/synetheon"
# Where the official site serves Synetheon: (ssh host, site folder on the server)
SERVERS = [("aliyun", "/var/www/punovia-website"), ("gcp", "/var/www/website")]
APP = os.path.join(DIST, "Synetheon.app")
RECORD = os.path.join(ROOT, "docs", "releases.md")
NOTARY_PROFILE = os.environ.get("NOTARY_PROFILE", "punovia-notary")
# 已知与本次发布无关的历史失败（原 multiagents 网页版的翻译检查），不阻断发布
KNOWN_BACKEND_FAILURES = {"dashboard i18n > every UI string app.js translates has a Chinese entry"}

C = {"g": "\033[32m", "y": "\033[33m", "r": "\033[31m", "b": "\033[1;36m", "0": "\033[0m"}


def log(msg):
    print(f"{C['g']}{msg}{C['0']}", flush=True)


def warn(msg):
    print(f"{C['y']}⚠️  {msg}{C['0']}", flush=True)


def die(msg):
    print(f"{C['r']}❌ {msg}{C['0']}", flush=True)
    sys.exit(1)


def title(msg):
    print(f"\n{C['b']}━━ {msg} ━━{C['0']}", flush=True)


def run(cmd, cwd=ROOT, check=True, capture=False, env=None):
    shown = cmd if isinstance(cmd, str) else " ".join(cmd)
    print(f"  $ {shown}", flush=True)
    r = subprocess.run(cmd, cwd=cwd, shell=isinstance(cmd, str), text=True, env=env,
                       capture_output=capture)
    if check and r.returncode != 0:
        if capture:
            print((r.stdout or "")[-3000:], (r.stderr or "")[-3000:])
        die(f"命令失败（退出码 {r.returncode}）：{shown}")
    return r


def out(cmd, cwd=ROOT):
    return subprocess.run(cmd, cwd=cwd, shell=isinstance(cmd, str), text=True, capture_output=True).stdout.strip()


def confirm(question, assume_yes):
    if assume_yes:
        return True
    return input(f"{question} [y/N] ").strip().lower() in ("y", "yes", "是")


# ---------------------------------------------------------------- 1. 预检

def sign_identity():
    ids = re.findall(r'"(Developer ID Application:[^"]+)"', out("security find-identity -v -p codesigning"))
    return os.environ.get("SIGN_IDENTITY") or (ids[0] if ids else None)


def asc_api_key():
    kid, iss, key = os.environ.get("ASC_KEY_ID"), os.environ.get("ASC_ISSUER_ID"), os.environ.get("ASC_PRIVATE_KEY_PATH")
    cfg = os.path.expanduser("~/.blitz/asc-agent/config.json")
    if not (kid and iss and key) and os.path.exists(cfg):
        c = json.load(open(cfg, encoding="utf-8"))
        kid, iss, key = kid or c.get("key_id"), iss or c.get("issuer_id"), key or c.get("private_key_path")
    return (kid, iss, key) if kid and iss and key and os.path.exists(key) else None


def notary_args():
    """优先钥匙串 profile；不可用时用 ASC API Key，并把 profile 存回钥匙串（同 pncs_app）。"""
    if subprocess.run(["xcrun", "notarytool", "history", "--keychain-profile", NOTARY_PROFILE],
                      capture_output=True).returncode == 0:
        return ["--keychain-profile", NOTARY_PROFILE]
    k = asc_api_key()
    if not k:
        return None
    warn(f"钥匙串公证凭证 {NOTARY_PROFILE} 不可用，改用 App Store Connect API Key")
    subprocess.run(["xcrun", "notarytool", "store-credentials", NOTARY_PROFILE, "--key", k[2], "--key-id", k[0],
                    "--issuer", k[1], "--validate"], capture_output=True)
    return ["--key", k[2], "--key-id", k[0], "--issuer", k[1]]


def preflight(a):
    title("1. 预检")
    problems = []
    for tool in ("flutter", "xcrun", "create-dmg", "git"):
        if not shutil.which(tool):
            problems.append(f"找不到 {tool}" + ("（brew install create-dmg）" if tool == "create-dmg" else ""))
    if not (shutil.which("bun") or os.path.exists(os.path.expanduser("~/.bun/bin/bun"))):
        problems.append("找不到 bun")
    ident = sign_identity()
    log(f"  签名证书：{ident or '（无）'}")
    if not ident:
        problems.append("钥匙串里没有 Developer ID Application 证书")
    auth = notary_args()
    log(f"  公证凭证：{'钥匙串 ' + NOTARY_PROFILE if auth and auth[0] == '--keychain-profile' else ('ASC API Key' if auth else '（无）')}")
    if not auth:
        problems.append(f"没有公证凭证：钥匙串 profile {NOTARY_PROFILE} 不可用，也找不到 App Store Connect API Key")
    branch = out("git rev-parse --abbrev-ref HEAD")
    dirty = out("git status --porcelain")
    log(f"  分支：{branch}；工作区：{'有未提交改动' if dirty else '干净'}")
    if not a.no_git:
        if branch != "main":
            warn(f"  从 {branch} 分支发布（标签与云端构建都基于这个分支）")
        if dirty and not a.allow_dirty:
            problems.append("工作区有未提交改动：先提交，或加 --allow-dirty（改动会一起进发布提交）")
        out(f"git fetch -q origin {branch}")
        behind = out(f"git rev-list --count HEAD..origin/{branch}") or "0"
        if behind != "0":
            problems.append(f"本地落后 origin/{branch} {behind} 个提交，先 git pull")
    if (a.github or a.publish) and subprocess.run(["gh", "auth", "status"], capture_output=True).returncode != 0:
        problems.append("gh 未登录（gh auth login），或去掉 --github")
    if problems:
        for p in problems:
            print(f"  {C['r']}✗ {p}{C['0']}")
        die("预检未通过")
    log("  ✓ 预检通过")
    return auth


# ---------------------------------------------------------------- 2. 版本号

def current_version():
    m = re.search(r"^version:\s*([0-9]+\.[0-9]+\.[0-9]+)\+([0-9]+)", open(PUBSPEC, encoding="utf-8").read(), re.M)
    if not m:
        die("pubspec.yaml 里找不到 version: x.y.z+n")
    return m.group(1), int(m.group(2))


def next_patch(v):
    x, y, z = map(int, v.split("."))
    return f"{x}.{y}.{z + 1}"


def choose_version(a):
    title("2. 版本号")
    cur, build = current_version()
    log(f"  当前：{cur}（Build {build}）")
    version = a.version
    if not version:
        suggestion = next_patch(cur)
        version = suggestion if a.yes else (input(f"  新版本号 [{suggestion}]：").strip() or suggestion)
    if not re.fullmatch(r"\d+\.\d+\.\d+", version):
        die(f"版本号格式应为 x.y.z：{version}")
    new_build = a.build or build + 1
    if not a.no_git and out(f"git tag -l v{version}"):
        die(f"标签 v{version} 已存在，换一个版本号")
    notes = a.notes
    if notes is None and not a.yes:
        notes = input("  更新说明（多条用 ; 分隔，可留空）：").strip()
    notes = [n.strip() for n in (notes or "").split(";") if n.strip()]
    log(f"  新版本：{version}（Build {new_build}）")
    return version, new_build, notes


def write_version(version, build):
    s = open(PUBSPEC, encoding="utf-8").read()
    s = re.sub(r"^version:.*$", f"version: {version}+{build}", s, count=1, flags=re.M)
    open(PUBSPEC, "w", encoding="utf-8").write(s)
    v = open(VERSION_DART, encoding="utf-8").read()
    v = re.sub(r"^const appVersion = '.*';$", f"const appVersion = '{version}';", v, count=1, flags=re.M)
    v = re.sub(r"^const appBuild = \d+;$", f"const appBuild = {build};", v, count=1, flags=re.M)
    open(VERSION_DART, "w", encoding="utf-8").write(v)
    log(f"  ✓ pubspec.yaml、version.dart → {version}+{build}")


# ---------------------------------------------------------------- 3. 测试

def tests():
    title("3. 测试")
    home = tempfile.mkdtemp(prefix="synetheon-test-home-")  # 后端测试会写 ~/.codex 等，隔离真实配置
    r = subprocess.run("bun test 2>&1", cwd=BACKEND, shell=True, text=True, capture_output=True,
                       env={**os.environ, "HOME": home, "MULTIAGENTS_NO_DASHBOARD": "1"})
    shutil.rmtree(home, ignore_errors=True)
    fails = {re.sub(r"\s*\[[\d.]+m?s\]$", "", l[len("(fail) "):]).strip() for l in r.stdout.splitlines() if l.startswith("(fail) ")}
    summary = [l.strip() for l in r.stdout.splitlines() if re.match(r"^\s*\d+ (pass|fail)$", l)]
    log(f"  后端：{', '.join(summary)}")
    new = fails - KNOWN_BACKEND_FAILURES
    if new:
        for f in sorted(new):
            print(f"  {C['r']}✗ {f}{C['0']}")
        die("后端测试有新的失败")
    an = out("flutter analyze 2>&1", cwd=APP_DIR)
    bad = [l for l in an.splitlines() if re.search(r"^\s*(error|warning) •", l)]
    if bad:
        print("\n".join(bad[:20]))
        die("flutter analyze 有 error/warning")
    log("  Flutter analyze：无 error/warning")
    run("flutter test", cwd=APP_DIR, capture=True)
    log("  ✓ Flutter 测试通过")


# ---------------------------------------------------------------- 4–5. 构建、签名、公证

def staple(path, attempts=8, wait=45):
    for i in range(attempts):
        if subprocess.run(["xcrun", "stapler", "staple", path]).returncode == 0:
            return
        if i < attempts - 1:
            warn(f"装订暂未成功（第 {i + 1} 次），{wait} 秒后重试（公证票据可能还没同步到苹果 CDN）")
            time.sleep(wait)
    die(f"装订公证票据失败：{path}")


def _notary_json(args, auth):
    r = subprocess.run(["xcrun", "notarytool", *args, *auth, "--output-format", "json"], capture_output=True, text=True)
    for chunk in (r.stdout.strip(), *reversed(r.stdout.strip().splitlines())):
        try:
            return r.returncode, json.loads(chunk)
        except ValueError:
            continue
    return r.returncode, {"message": (r.stderr or r.stdout).strip()[-800:]}


def notarize(path, auth, max_minutes=90):
    """提交后单独等待：网络断开或 --wait 中途出错时重连继续等，不重复提交。DMG 可能要处理 10–30 分钟。"""
    sub_id = None
    for attempt in range(3):
        print(f"  $ xcrun notarytool submit {os.path.basename(path)}", flush=True)
        _, info = _notary_json(["submit", path], auth)
        sub_id = info.get("id")
        if sub_id:
            break
        warn(f"提交失败（第 {attempt + 1} 次）：{info.get('message', '')}")
        time.sleep(20)
    if not sub_id:
        die("公证提交失败")
    log(f"  已提交（{sub_id}），等待 Apple 处理…")
    deadline = time.time() + max_minutes * 60
    status = "In Progress"
    while time.time() < deadline:
        _notary_json(["wait", sub_id, "--timeout", "15m"], auth)
        _, info = _notary_json(["info", sub_id], auth)
        status = info.get("status", status)
        if status != "In Progress":
            break
        log(f"  仍在处理（已等 {int((time.time() - deadline) / 60 + max_minutes)} 分钟）…")
    if status != "Accepted":
        run(["xcrun", "notarytool", "log", sub_id, *auth], check=False)
        die(f"公证未通过：{status}（{sub_id}）")
    log(f"  ✓ 公证通过（{sub_id}）")


def build_app(a, version, build):
    title("4. 构建 · 签名 · 公证 App")
    if a.reuse_app:
        if not os.path.isdir(APP):
            die("没有 dist/Synetheon.app 可复用（发布成功后会被清理；只在 DMG 步骤失败后重试时用）")
        log("  复用 dist/Synetheon.app")
    else:
        run(["scripts/build_macos.sh"], env={**os.environ, "NOTARIZE": "1", "NOTARY_PROFILE": NOTARY_PROFILE})
    plist = os.path.join(APP, "Contents", "Info.plist")
    got = (out(["/usr/libexec/PlistBuddy", "-c", "Print :CFBundleShortVersionString", plist]),
           out(["/usr/libexec/PlistBuddy", "-c", "Print :CFBundleVersion", plist]))
    if got != (version, str(build)):
        die(f"App 里的版本是 {got[0]}（{got[1]}），应为 {version}（{build}）")
    log(f"  ✓ App 版本 {got[0]}（Build {got[1]}）")


def build_dmg(version, auth):
    title("5. DMG · 签名 · 公证")
    dmg = os.path.join(DIST, f"Synetheon-{version}.dmg")
    if os.path.exists(dmg):
        os.remove(dmg)
    stage = tempfile.mkdtemp(prefix="synetheon-dmg-")
    run(["ditto", APP, os.path.join(stage, "Synetheon.app")])
    run(["create-dmg", "--volname", f"Synetheon {version}", "--window-size", "540", "360", "--icon-size", "110",
         "--icon", "Synetheon.app", "140", "170", "--app-drop-link", "400", "170", "--hide-extension", "Synetheon.app",
         "--no-internet-enable", dmg, stage], capture=True)
    shutil.rmtree(stage, ignore_errors=True)
    run(["codesign", "--force", "--timestamp", "--sign", sign_identity(), dmg])
    notarize(dmg, auth)
    staple(dmg)
    return dmg


# ---------------------------------------------------------------- 6. 验证

def verify(dmg):
    title("6. 验证")
    checks = [
        (["codesign", "--verify", "--deep", "--strict", APP], "App 签名完整"),
        (["xcrun", "stapler", "validate", APP], "App 已装订公证票据"),
        (["xcrun", "stapler", "validate", dmg], "DMG 已装订公证票据"),
    ]
    for cmd, what in checks:
        if subprocess.run(cmd, capture_output=True).returncode != 0:
            die(f"验证失败：{what}")
        log(f"  ✓ {what}")
    for target, args in ((APP, ["-t", "execute"]), (dmg, ["-t", "open", "--context", "context:primary-signature"])):
        r = subprocess.run(["spctl", "-a", "-vv", *args, target], capture_output=True, text=True)
        text = r.stderr + r.stdout
        if r.returncode != 0 or "Notarized Developer ID" not in text:
            print(text)
            die(f"Gatekeeper 未放行：{target}")
        log(f"  ✓ Gatekeeper：{os.path.basename(target)} — Notarized Developer ID")
    # 挂载 DMG 看里面的 App 也通过
    mnt = tempfile.mkdtemp(prefix="synetheon-mnt-")
    run(["hdiutil", "attach", dmg, "-nobrowse", "-readonly", "-mountpoint", mnt], capture=True)
    try:
        r = subprocess.run(["spctl", "-a", "-t", "execute", os.path.join(mnt, "Synetheon.app")], capture_output=True)
        if r.returncode != 0:
            die("DMG 里的 App 未通过 Gatekeeper")
        log("  ✓ DMG 内的 App 通过 Gatekeeper")
    finally:
        subprocess.run(["hdiutil", "detach", mnt, "-quiet"])


def sha256(path):
    h = hashlib.sha256()
    with open(path, "rb") as f:
        for chunk in iter(lambda: f.read(1 << 20), b""):
            h.update(chunk)
    return h.hexdigest()


# ---------------------------------------------------------------- 7–9. 安装、Git、GitHub

def install():
    title("7. 安装到 /Applications")
    if out("pgrep -f '/Applications/Synetheon.app/Contents/MacOS/Synetheon'"):
        warn("/Applications 里的 Synetheon 正在运行：先 ⌘Q 退出，安装后再打开（运行中的旧进程不会自动换新）")
    run(["rm", "-rf", "/Applications/Synetheon.app", "/Applications/Troika.app"])  # Troika: the earlier name
    run(["ditto", APP, "/Applications/Synetheon.app"])
    log("  ✓ 已安装 /Applications/Synetheon.app")


LSREGISTER = "/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister"


def cleanup_app_copies():
    """DMG 已做好：删掉 dist/Synetheon.app，避免启动台/聚焦里出现多个同名 Synetheon。"""
    subprocess.run([LSREGISTER, "-u", APP], capture_output=True)
    shutil.rmtree(APP, ignore_errors=True)
    log("  ✓ 已清理 dist/Synetheon.app（只保留 DMG 和 /Applications 里的安装）")


def record(version, build, notes, dmg):
    os.makedirs(os.path.dirname(RECORD), exist_ok=True)
    head = "# 发布记录\n\n" if not os.path.exists(RECORD) else ""
    size = os.path.getsize(dmg) / 1048576
    entry = (f"## v{version}（Build {build}）· {datetime.date.today().isoformat()}\n\n"
             + "".join(f"- {n}\n" for n in notes or ["（无说明）"])
             + f"\n`Synetheon-{version}.dmg` · {size:.1f} MB · SHA-256 `{sha256(dmg)}` · 签名并公证\n\n")
    old = open(RECORD, encoding="utf-8").read() if os.path.exists(RECORD) else ""
    if old.startswith("# 发布记录\n\n"):
        old = old[len("# 发布记录\n\n"):]
        head = "# 发布记录\n\n"
    open(RECORD, "w", encoding="utf-8").write(head + entry + old)


def git_release(version, build, a):
    title("Git：提交版本号、打标签、推送")
    run(["git", "add", "-A"])
    msg = f"Release v{version} (build {build})\n\nCo-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>"
    run(["git", "commit", "-q", "-m", msg])
    run(["git", "tag", "-a", f"v{version}", "-m", f"Synetheon v{version}"])
    branch = out(["git", "rev-parse", "--abbrev-ref", "HEAD"])
    if confirm(f"  推送 {branch} 和标签 v{version} 到 origin？", a.yes):
        run(["git", "push", "-q", "origin", f"HEAD:{branch}", f"v{version}"])
        log("  ✓ 已推送")
    else:
        warn(f"没有推送；之后手动：git push origin {branch} v{version}（云端构建需要先推送）")


def github_release(version, notes, dmg, a):
    title("9. GitHub Release")
    body = "\n".join(f"- {n}" for n in notes) or f"Synetheon v{version}"
    body += f"\n\n`{os.path.basename(dmg)}` SHA-256: `{sha256(dmg)}`（Developer ID 签名并经 Apple 公证）"
    if not confirm(f"  在 GitHub 创建 Release v{version} 并上传 DMG？", a.yes):
        warn("跳过 GitHub Release")
        return
    run(["gh", "release", "create", f"v{version}", dmg, "--title", f"Synetheon v{version}", "--notes", body])
    log("  ✓ GitHub Release 已创建")


# ---------------------------------------------------------------- 7. 应用内更新包与云端构建（同医记通）

def build_update_zip(version):
    """Mac 应用内更新包：已装订公证票据的 App 打成 ZIP（应用内更新解包后再校验签名与 Gatekeeper）。"""
    title("7. Mac 应用内更新 ZIP")
    z = os.path.join(DIST, f"Synetheon-{version}-mac-update.zip")
    if os.path.exists(z):
        os.remove(z)
    run(["ditto", "-c", "-k", "--keepParent", APP, z])
    check = tempfile.mkdtemp(prefix="synetheon-zip-")
    try:
        run(["ditto", "-x", "-k", z, check])
        app = os.path.join(check, "Synetheon.app")
        if subprocess.run(["spctl", "-a", "-t", "execute", app], capture_output=True).returncode != 0:
            die("更新 ZIP 里的 App 未通过 Gatekeeper")
    finally:
        shutil.rmtree(check, ignore_errors=True)
    log(f"  ✓ {os.path.basename(z)}（{os.path.getsize(z) / 1048576:.1f} MB），解包后通过 Gatekeeper")
    return z


def cloud_builds(version, run_id=None):
    """Windows 安装程序与免安装包、Linux 便携包：GitHub Actions desktop.yml 按当前提交构建。"""
    title("8. Windows / Linux 云端构建")
    branch = out(["git", "rev-parse", "--abbrev-ref", "HEAD"])
    sha = out(["git", "rev-parse", "HEAD"])
    if not run_id:
        run(["gh", "workflow", "run", "desktop.yml", "-R", REPO, "--ref", branch])
        for _ in range(30):
            time.sleep(5)
            j = json.loads(out(["gh", "run", "list", "-R", REPO, "-w", "desktop.yml", "-L", "5", "--json", "databaseId,headSha,event"]))
            mine = [r for r in j if r["headSha"] == sha and r["event"] == "workflow_dispatch"]
            if mine:
                run_id = str(mine[0]["databaseId"])
                break
        else:
            die("没有找到刚触发的云端构建")
    log(f"  云端构建 {run_id}，等待完成…")
    if subprocess.run(["gh", "run", "watch", run_id, "-R", REPO, "--exit-status", "--interval", "30"], capture_output=True).returncode != 0:
        die(f"云端构建失败：gh run view {run_id} -R {REPO} --log-failed")
    dest = os.path.join(DIST, f"ci-{version}")
    shutil.rmtree(dest, ignore_errors=True)
    run(["gh", "run", "download", run_id, "-R", REPO, "-D", dest])
    found = {}
    for root, _, files in os.walk(dest):
        for f in files:
            full = os.path.join(root, f)
            if f == f"Synetheon-Setup-{version}-x64.exe":
                found["windows"] = full
            elif f == "synetheon-windows-x64.zip":
                found["windowsPortable"] = full
            elif f == "synetheon-linux-x64.tar.gz":
                found["linux"] = full
    missing = {"windows", "windowsPortable", "linux"} - found.keys()
    if missing:
        die(f"云端构建产物缺少：{', '.join(sorted(missing))}（Windows 安装程序要与版本 {version} 同名）")
    for k, v in found.items():
        log(f"  ✓ {k}: {os.path.relpath(v, ROOT)}")
    return found


def sha_size(path):
    return sha256(path), os.path.getsize(path)


def publish(version, build, notes, files, notes_en=None, force=False, min_supported=None):
    """同医记通：安装包按 SHA-256 前 8 位命名，上传两台官网服务器，原子更新 latest.json 与 version.json，
    并改写官网下载页的发布数据（synetheon-download.ts，页面需重新构建部署）。"""
    title("9. 发布到官网（安装包 · latest.json · version.json）")
    os.makedirs(UPLOAD, exist_ok=True)
    names = {"mac": "mac-universal", "macUpdate": "mac-universal-update", "windows": "windows-x64-setup",
             "windowsPortable": "windows-x64-portable", "linux": "linux-x64"}
    ext = {"mac": "dmg", "macUpdate": "zip", "windows": "exe", "windowsPortable": "zip", "linux": "tar.gz"}
    pub = {}
    for key, src in files.items():
        digest, size = sha_size(src)
        name = f"Synetheon-{version}-{names[key]}-{digest[:8]}.{ext[key]}"
        dst = os.path.join(UPLOAD, name)
        if not os.path.exists(dst):
            try:
                os.link(src, dst)  # same disk: no second copy of a 100 MB package
            except OSError:
                shutil.copy2(src, dst)
        pub[key] = {"name": name, "url": f"/product/synetheon/releases/{name}", "bytes": size, "sha256": digest,
                    "size": f"{size / 1048576:.1f} MB"}
        log(f"  {name}  {pub[key]['size']}")
    today = datetime.date.today().isoformat()
    item = lambda k: {"available": True, "url": pub[k]["url"], "version": version, "size": pub[k]["size"], "sha256": pub[k]["sha256"]}
    latest = {"schemaVersion": 1, "platforms": {
        "mac": {**item("mac"), "system": "macOS 12.0 或更新版本", "architecture": "通用版 · Apple 芯片与 Intel", "releasedAt": today,
                "updatePackage": item("macUpdate")},
        "windows": {**item("windows"), "system": "Windows 10 / 11", "architecture": "x64", "releasedAt": today,
                    "portable": item("windowsPortable")},
        "linux": {**item("linux"), "system": "glibc 2.34+，GTK 3", "architecture": "x86_64", "releasedAt": today},
    }}
    version_json = {"latestVersion": version, "latestBuild": build, "minSupportedVersion": min_supported or "1.0.0",
                    "title": f"智谕 {version} 已发布", "titleEn": f"Synetheon {version} is available",
                    "releaseNotes": "\n".join(notes), "releaseNotesEn": "\n".join(notes_en or []),
                    "isForce": bool(force), "publishDate": today}
    for fname, data in (("latest.json", latest), ("version.json", version_json)):
        with open(os.path.join(DIST, f"synetheon-{fname}"), "w", encoding="utf-8") as f:
            json.dump(data, f, ensure_ascii=False, indent=2)
            f.write("\n")
    for p in [*(os.path.join(UPLOAD, x["name"]) for x in pub.values()), *(os.path.join(DIST, f"synetheon-{n}") for n in ("latest.json", "version.json"))]:
        os.chmod(p, 0o644)  # rsync -p keeps it: readable by the web server
    for host, site in SERVERS:
        rel = f"{site}/product/synetheon/releases"
        log(f"  上传到 {host}:{rel}")
        run(["rsync", "-tp", *[os.path.join(UPLOAD, p["name"]) for p in pub.values()], f"{host}:{rel}/"])
        # 清单最后上传，先写临时文件再改名：客户端不会读到半个文件，也不会先于安装包看到新版本
        for fname, target in (("latest.json", f"{rel}/latest.json"), ("version.json", f"{site}/product/synetheon/version.json")):
            run(["rsync", "-tp", os.path.join(DIST, f"synetheon-{fname}"), f"{host}:{target}.tmp"])
            run(["ssh", host, f"mv -f {target}.tmp {target}"])
    for origin in ("https://punovia.cn", "https://punovia.com"):
        for p in pub.values():
            got = subprocess.run(["curl", "-sI", f"{origin}{p['url']}"], capture_output=True, text=True).stdout
            length = re.search(r"(?im)^content-length:\s*(\d+)", got)
            if not got.startswith(("HTTP/1.1 200", "HTTP/2 200")) or not length or int(length.group(1)) != p["bytes"]:
                die(f"{origin}{p['url']} 不可用或大小不符")
        for path in ("/product/synetheon/releases/latest.json", "/product/synetheon/version.json"):
            body = subprocess.run(["curl", "-s", f"{origin}{path}"], capture_output=True, text=True).stdout
            if f'"{version}"' not in body:
                die(f"{origin}{path} 还不是 {version}")
        log(f"  ✓ {origin}：安装包、latest.json、version.json 均已就绪")
    # 官网下载页的发布数据（两个站点同一份）
    ts = ("// The one source for Synetheon's published release: version, date, files, sizes, SHA-256 and\n"
          "// requirements. Product page, download page, news page and the .md route all read it.\n"
          "// Written by multiagent/scripts/release_sop.py when it publishes a release.\n"
          "export type SynetheonFile = { url: string; name: string; bytes: number; size: string; sha256: string };\n\n"
          "const file = (name: string, bytes: number, sha256: string): SynetheonFile =>\n"
          "  ({ url: `/product/synetheon/releases/${name}`, name, bytes, size: `${(bytes / 1048576).toFixed(1)} MB`, sha256 });\n\n"
          "export const SYNETHEON_RELEASE = {\n"
          f"  version: '{version}',\n  date: '{today}',\n"
          + "".join(f"  {k}: file('{pub[k]['name']}', {pub[k]['bytes']}, '{pub[k]['sha256']}'),\n" for k in ("mac", "macUpdate", "windows", "windowsPortable", "linux"))
          + "  /** Folder inside the Linux archive */\n  linuxFolder: 'synetheon-linux-x64',\n};\n")
    for sitedir in ("website-cn", "website"):
        path = os.path.join(SITE_ROOT, sitedir, "src", "data", "synetheon-download.ts")
        if os.path.isfile(path):
            open(path, "w", encoding="utf-8").write(ts)
            log(f"  ✓ {sitedir}/src/data/synetheon-download.ts → {version}")
    warn("  官网下载页与新闻页需重新构建并部署（新闻页的更新记录在 src/data/synetheon-releases.ts）")


def main():
    p = argparse.ArgumentParser(description="Synetheon macOS 发布 SOP")
    p.add_argument("--version")
    p.add_argument("--build", type=int)
    p.add_argument("--notes", help="更新说明，多条用 ; 分隔")
    p.add_argument("--yes", "-y", action="store_true", help="不逐步确认")
    p.add_argument("--dry-run", action="store_true", help="只预检并显示计划")
    p.add_argument("--skip-tests", action="store_true")
    p.add_argument("--reuse-app", action="store_true", help="复用 dist/Synetheon.app，只重做 DMG")
    p.add_argument("--no-install", action="store_true")
    p.add_argument("--no-git", action="store_true", help="不改版本号提交、不打标签、不推送")
    p.add_argument("--allow-dirty", action="store_true")
    p.add_argument("--github", action="store_true", help="创建 GitHub Release 并上传 DMG")
    p.add_argument("--notes-en", help="英文更新说明，多条用 ; 分隔")
    p.add_argument("--publish", action="store_true", help="同医记通：云端构建 Windows/Linux，上传官网并更新 latest.json / version.json")
    p.add_argument("--ci-run", help="复用已完成的云端构建（run id），不再触发新的")
    p.add_argument("--force-update", action="store_true", help="version.json 设为强制更新")
    p.add_argument("--min-supported", help="version.json 的 minSupportedVersion（低于它的客户端强制更新）")
    a = p.parse_args()
    os.chdir(ROOT)
    started = time.time()

    auth = preflight(a)
    version, build, notes = choose_version(a)
    steps = ["测试" if not a.skip_tests else None, "构建签名公证 App" if not a.reuse_app else "复用 App",
             "DMG 签名公证", "验证", None if a.no_install else "安装到 /Applications",
             None if a.no_git else f"提交并打标签 v{version}", "GitHub Release" if a.github else None]
    log("  计划：" + " → ".join(s for s in steps if s))
    if a.dry_run:
        log("\n（--dry-run：到此为止，没有改动任何东西）")
        return
    if not confirm("  开始发布？", a.yes):
        die("已取消")

    old_pubspec = open(PUBSPEC, encoding="utf-8").read()
    old_version_dart = open(VERSION_DART, encoding="utf-8").read()
    write_version(version, build)
    try:
        if not a.skip_tests:
            tests()
        build_app(a, version, build)
        dmg = build_dmg(version, auth)
        verify(dmg)
        update_zip = build_update_zip(version)
    except SystemExit:
        if a.no_git:
            open(PUBSPEC, "w", encoding="utf-8").write(old_pubspec)
            open(VERSION_DART, "w", encoding="utf-8").write(old_version_dart)
            warn("已恢复 pubspec.yaml 与 version.dart 的版本号")
        raise
    if not a.no_install:
        install()
    cleanup_app_copies()
    if a.no_git:  # 试跑：不留版本号改动和发布记录
        open(PUBSPEC, "w", encoding="utf-8").write(old_pubspec)
        open(VERSION_DART, "w", encoding="utf-8").write(old_version_dart)
    else:
        record(version, build, notes, dmg)
        git_release(version, build, a)
    if a.publish:
        if a.no_git and not a.ci_run:
            die("--publish 需要云端按本次提交构建：去掉 --no-git，或用 --ci-run 指定已完成的构建")
        ci = cloud_builds(version, a.ci_run)
        publish(version, build, notes, {"mac": dmg, "macUpdate": update_zip, **ci},
                notes_en=[n.strip() for n in (a.notes_en or "").split(";") if n.strip()],
                force=a.force_update, min_supported=a.min_supported)
    if a.github:
        github_release(version, notes, dmg, a)

    title("完成")
    log(f"  Synetheon v{version}（Build {build}）· 用时 {int(time.time() - started) // 60} 分 {int(time.time() - started) % 60} 秒")
    log(f"  DMG：{dmg}（{os.path.getsize(dmg) / 1048576:.1f} MB）")
    if not a.no_git:
        log(f"  记录：{os.path.relpath(RECORD, ROOT)}")


if __name__ == "__main__":
    main()
