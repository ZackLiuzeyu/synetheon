# 智谕 Synetheon 交接文档（2026-12-01）

## 一、当前状态
- 仓库：`~/Desktop/multiagent`，分支 `troika-pncs-ui-gemini-driver`，远程 `origin = ZackLiuzeyu/troika`（`upstream` 是原作者 zetbrush/multiagents）。代码已全部推送。
- 测试：后端 `cd backend && HOME=$(mktemp -d) bun test`（511 个，全过）；界面 `cd app && flutter test`（103 个，全过）。
- 已安装：`/Applications/Synetheon.app`（公司证书签名并已公证；比仓库最新代码少一个提交，只差截图用的启动参数，不影响使用）。

## 二、安装包（`dist/`）
| 文件 | 说明 |
|---|---|
| `Synetheon-1.0.0.dmg` | macOS，签名并已公证，**仅支持 Apple 芯片**（内嵌 bun 只有 arm64，见待办） |
| `Synetheon-Setup-1.0.0-x64.exe` | Windows 安装程序（Inno Setup，按用户安装） |
| `Synetheon-1.0.0-x64.msix` | Windows MSIX，**用的是测试证书**（`Synetheon-test.cer`），正式发布需代码签名证书或上架微软商店 |
| `synetheon-windows-x64.zip` | Windows 免安装版 |
| `synetheon-linux-x64.tar.gz` | Linux |
| `website-upload/product/synetheon/releases/` | 已按官网命名规则（带 SHA-256 前 8 位）整理好的待上传安装包 |

构建方式：
- Mac：`python3 scripts/release_sop.py --version 1.0.0 --build 1 --no-git --skip-tests --yes`（签名、公证、DMG、安装）；只打 App 用 `scripts/build_macos.sh --install`，不公证加 `NOTARIZE=0`。
- Windows/Linux：GitHub Actions `desktop.yml`，`gh workflow run desktop.yml -R ZackLiuzeyu/troika --ref troika-pncs-ui-gemini-driver`，产物用 `gh run download <id> -R ZackLiuzeyu/troika`。
- 图标：`python3 scripts/make_icon.py`。

## 三、官网（`~/Desktop/公司官网/website-cn` 中文 / `website` 英文，Next.js）
已完成、两站都已 `npm run build` 通过（各 119 页），**尚未部署**：
- 首页：医记通与春雨智量之间新增智谕板块（`components/home/HomeExperience.tsx`、`home.css`）。
- 详情页 `/product/synetheon`：`data/synetheon-product.ts`（文案）、`components/synetheon/SynetheonExperience.tsx`；截图在 `public/images/synetheon/`（来自 SLE 会话，已遮去用户目录）。
- 下载页 `/product/synetheon/download`：`components/synetheon/SynetheonDownload.tsx`，安装包信息在 `data/synetheon-download.ts`。
- 新闻页：智谕 1.0.0 更新记录（`data/synetheon-releases.ts`）+ 官网更新条目。
- 其余：`products.json`、`product-facts.ts`、`tab-titles.json`、作品集页（编号已顺延）、页脚、首页描述、`/product/synetheon.md`。

**部署前必须做**：把 `dist/website-upload/product/synetheon/releases/` 下 4 个安装包上传到服务器同路径（与医记通安装包放法一致），否则下载按钮 404。

## 四、待办（按优先级）
1. **官网部署**：上传安装包 + 部署两个站（按你们原来的部署流程，`deployment/` 下有历史记录）。
2. **智谕的用户协议 / 隐私政策**：目前没有，作品集页和详情页已暂时隐藏协议链接；文本需公司定稿后加到 `products.json` 的 `documents`。
3. **Intel Mac 支持**：`scripts/build_macos.sh` 里把 bun 换成 arm64 + x64 合并的通用版（`lipo -create`），重新公证，再把官网文案「仅 Apple 芯片」改掉。
4. **APNs 推送**（代码已写好未生效，详见记忆 `apns-push-pending`）：需要你在苹果开发者后台生成 APNs 密钥（.p8，记 Key ID）、给 `com.punovia.synetheon` 开推送、生成 Developer ID 描述文件；拿到后嵌入描述文件、加 `aps-environment` 权限、重新签名公证，再在「设置 → 通知与显示」填密钥并发送测试推送。
5. **MSIX 正式签名**：买 Windows 代码签名证书，填 GitHub 仓库密钥 `WINDOWS_PFX`（base64）和 `WINDOWS_PFX_PASSWORD`，或上架 Microsoft Store。
6. **Windows 内置终端**：后端伪终端仅支持 macOS/Linux，Windows 上已隐藏终端标签页；以后可用 ConPTY 实现。
7. **SLE 研究会话**：按你的要求保持暂停；第三方评估报告与 V2.0 指令在 `~/troika-sle-paper/proposal/V2_PI_instructions.md`，恢复后团队会先交三份独立报告和 2–4 个带信号预试验的备选题目。
8. 正式版本发布（版本号、Git 标签、GitHub Release）：`./release` 或 `scripts/release_sop.py`（不加 `--no-git`、加 `--github`）。

## 五、这几轮新增的主要能力（便于对外介绍）
古典界面（宋体、宣纸/藏青/古金、中英文字体分选）、启动动画、浑仪印图标；一页式 AI 接入向导（含国产 CLI、真实连通测试、按系统给命令）；全部标签页的新手引导；万能预览（TIFF/HEIC/Office/笔记本/音视频）；用量预警与自动暂停恢复；卡死工具与无人审批的自动处理；在服务器上计算（SSH）；网页版与加密公网分享；交叉审核与开题/成文两个决策关卡。
