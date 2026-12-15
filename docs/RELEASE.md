# Synetheon（智谕）发布 SOP：打包 · 签名 · 公证

一条命令完成：

```bash
./release                                   # 交互式：问版本号和更新说明，关键步骤前确认
./release --version 1.1.0 --notes "交叉审核;期刊要求库" --yes
```

脚本是 `scripts/release_sop.py`，`./release` 是它的快捷入口。
公证凭证与 pncs_app（`tool/release_sop.py`）共用，不需要另外配置。

## 流程

| 步骤 | 做什么 | 失败时 |
|---|---|---|
| 1. 预检 | 检查以下各项：<br>• 工具：flutter、bun、create-dmg、xcrun<br>• Developer ID 证书：Shanghai Punovia Technology Co., Ltd.（M2TQK4C32H）<br>• 公证凭证<br>• 在 main 分支、工作区干净、没有落后 origin<br>• `--github` 时 gh 已登录 | 列出全部问题后停止，不改任何东西 |
| 2. 版本号 | 读取 `app/pubspec.yaml`：<br>• 默认 patch +1，Build +1<br>• 检查标签 `vX.Y.Z` 不存在<br>• 写回 pubspec（Info.plist 的版本取自这里） | — |
| 3. 测试 | 后端：`bun test`，用临时 HOME，不碰真实的 ~/.codex 等。<br>Flutter：`flutter analyze`（不允许 error/warning）和 `flutter test` | 出现新失败就停止。原 multiagents 网页版那条翻译检查是已知历史失败，不阻断发布 |
| 4. App | `scripts/build_macos.sh`：<br>• Flutter 构建，内嵌 bun 和后端<br>• 由内到外签名，带 Hardened Runtime 和时间戳<br>• 公证 → 装订票据<br>然后核对 App 里的版本号 | 公证被拒时打印 Apple 的日志 |
| 5. DMG | 用 create-dmg 生成 `dist/Synetheon-<版本>.dmg`（含拖到 Applications 的快捷方式），对 DMG 签名 → 公证 → 装订票据 | 装订报错 68（票据还没同步）时每 45 秒重试，最多 8 次 |
| 6. 验证 | 依次检查：<br>• App 签名完整<br>• App 与 DMG 都已装订票据<br>• Gatekeeper 对 App 和 DMG 都显示 `Notarized Developer ID`<br>• 挂载 DMG 后，里面的 App 也能通过 Gatekeeper | 任一项不过就停止 |
| 7. 安装与清理 | 复制到 `/Applications/Synetheon.app`，然后删除 `dist/Synetheon.app` 和 Flutter 构建目录里的副本（并从系统注册中注销），所以启动台和聚焦里只会有一个 Synetheon；DMG 保留在 `dist/` | 正在运行的旧进程不会自动换新：先 ⌘Q，再重新打开 |
| 8. Git | 写入 `docs/releases.md`（版本、说明、大小、SHA-256），提交 `Release vX.Y.Z`，打标签 `vX.Y.Z`，确认后推送 | — |
| 9. GitHub Release | 仅在加 `--github` 时执行：创建 Release 并上传 DMG（公开仓库中的 Release 可供所有人下载） | — |

## 公证凭证

查找顺序和 pncs_app 一样：

1. 钥匙串 profile `punovia-notary`（用 `NOTARY_PROFILE` 可以改）。
2. 它不可用时（2026-11-20 出现过凭证从钥匙串消失），改用 App Store Connect API Key：先读环境变量 `ASC_KEY_ID` / `ASC_ISSUER_ID` / `ASC_PRIVATE_KEY_PATH`，没有再读 Blitz 的 `~/.blitz/asc-agent/config.json`。用 API Key 公证时，脚本会顺手把 profile 重新存回钥匙串。

两者都没有时，手动重建 profile：

```bash
xcrun notarytool store-credentials punovia-notary --team-id M2TQK4C32H   # 按提示输入 Apple ID 和 App 专用密码
```

## 常用开关

| 开关 | 用途 |
|---|---|
| `--dry-run` | 只做预检、显示计划 |
| `--no-git` | 试跑：版本号改动会还原，不写发布记录、不打标签、不推送 |
| `--reuse-app` | DMG 步骤失败后重试：复用还没被清理的 `dist/Synetheon.app`（已签名公证），只重做 DMG |
| `--skip-tests` | 跳过测试（紧急修复时才用） |
| `--no-install` | 不安装到 /Applications |
| `--allow-dirty` | 允许工作区有未提交改动（改动会一起进发布提交） |
| `--github` | 创建 GitHub Release |
| `--yes` | 不逐步确认 |

只在本机快速试一版、不需要发布时：`NOTARIZE=0 scripts/build_macos.sh --install`。

## 发布前人工核对

- [ ] 用新装的 App 新建一个团队，三个 agent 都能连上，聊天、审批卡、改动、终端、交叉审核标签页都正常。
- [ ] 中文系统下显示「智谕」，英文系统下显示「Synetheon」；⌘W 只关窗口，⌘Q 才退出。
- [ ] 更新说明写清用户能感知的变化。

## 排错

| 现象 | 处理 |
|---|---|
| `status: Invalid` | 看脚本打印的公证日志。常见原因：<br>• 某个可执行文件或 .node 没签名，或缺 Hardened Runtime：`build_macos.sh` 由内到外签名，新增的原生模块要放进签名循环<br>• 签名没带时间戳 |
| Gatekeeper `rejected` / `Unnotarized` | 票据没装订：`xcrun stapler staple dist/Synetheon.app`，然后用 `--reuse-app` 重跑 |
| bun 启动崩溃 | bun 需要 JIT 权限：`app/macos/Runner/Bun.entitlements` 必须用于签 bun |
| 提示 Developer ID 证书找不到 | 钥匙串里要有证书和私钥；`security find-identity -v -p codesigning` 应能看到 Shanghai Punovia |
