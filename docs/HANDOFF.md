# 智谕 Synetheon 交接文档（2026-12-01）

## 一、当前状态
- 仓库：`~/Desktop/multiagent`，分支 `troika-pncs-ui-gemini-driver`，远程 `origin = ZackLiuzeyu/troika`（`upstream` 是原作者 zetbrush/multiagents）。代码已全部推送。
- 测试：后端 `cd backend && HOME=$(mktemp -d) bun test`（511 个，全过）；界面 `cd app && flutter test`（103 个，全过）。
- 已安装：`/Applications/Synetheon.app`（通用版 arm64 + x86_64，公司证书签名并已公证）。

## 二、安装包（`dist/`）
| 文件 | 说明 |
|---|---|
| `Synetheon-1.0.0.dmg` | macOS **通用版**（Apple 芯片 + Intel，内嵌 `arm64 + x86_64 baseline` 合并 bun），签名并已公证，106.10 MiB |
| `Synetheon-Setup-1.0.0-x64.exe` | Windows 安装程序（Inno Setup，按用户安装） |
| `Synetheon-1.0.0-x64.msix` | Windows MSIX，**用的是测试证书**（`Synetheon-test.cer`），正式发布需代码签名证书或上架微软商店 |
| `synetheon-windows-x64.zip` | Windows 免安装版 |
| `synetheon-linux-x64.tar.gz` | Linux |
| `website-upload/product/synetheon/releases/` | 已按官网命名规则（带 SHA-256 前 8 位）整理好并**已上传至中英文官网服务器**的 4 个安装包 |

构建方式：
- Mac：`python3 scripts/release_sop.py --version 1.0.0 --build 1 --no-git --skip-tests --yes`（签名、公证、DMG、安装）；只打 App 用 `scripts/build_macos.sh --install`，不公证加 `NOTARIZE=0`。
- Windows/Linux：GitHub Actions `desktop.yml`，`gh workflow run desktop.yml -R ZackLiuzeyu/troika --ref troika-pncs-ui-gemini-driver`，产物用 `gh run download <id> -R ZackLiuzeyu/troika`。
- 图标：`python3 scripts/make_icon.py`。

## 三、官网（`~/Desktop/公司官网/website-cn` 中文 / `website` 英文，Next.js）
已完成构建（各 125 页）并**已部署上线**（`punovia.cn` 阿里云与 `punovia.com` GCP，发布包与回滚脚本见 `~/Desktop/公司官网/deployment/20261201-synetheon-launch/`）：
- 首页：医记通与春雨智量之间新增智谕板块（`components/home/HomeExperience.tsx`、`home.css`）。
- 详情页 `/product/synetheon`：`data/synetheon-product.ts`（文案，已更新为 macOS 通用版）、`components/synetheon/SynetheonExperience.tsx`；截图在 `public/images/synetheon/`（来自 SLE 会话，已遮去用户目录）。
- 下载页 `/product/synetheon/download`：`components/synetheon/SynetheonDownload.tsx`，安装包信息在 `data/synetheon-download.ts`；4 个安装包已上传至两台服务器的 `/product/synetheon/releases/` 并通过 SHA-256 与 HTTP HEAD 校验。
- 用户协议与隐私政策：已基于智谕源码实际行为起草中英文版（`content/legal/synetheon/{user-agreement,privacy-policy}.html`），接入 `products.json`、详情页、下载页、作品集页、文档中心、`/terms`、`/privacy-policy` 与 `/product/synetheon.md`（建议公司法务后续再复核）。
- **2026-12-02 改版**：产品页与下载页按《修改要求》重写并已部署，截图重拍（右侧不再出现论文），报告见 `~/Desktop/公司官网/deployment/20261202-synetheon-pages/整改报告.md`。
- 新闻页：智谕 1.0.0 更新记录（`data/synetheon-releases.ts`）+ 官网更新条目。
- 其余：`product-facts.ts`、`tab-titles.json`、作品集页（编号已顺延）、页脚、首页描述、`/product/synetheon.md`。

## 四、待办（按优先级）
1. **智谕用户协议 / 隐私政策法务复核**：官网已上线首版（基于源码事实起草），如公司法务有修订意见再更新 `content/legal/synetheon/*.html` 并重新发布。
2. **APNs 推送**（代码已写好未生效，详见记忆 `apns-push-pending`）：需要你在苹果开发者后台生成 APNs 密钥（.p8，记 Key ID）、给 `com.punovia.synetheon` 开推送、生成 Developer ID 描述文件；拿到后嵌入描述文件、加 `aps-environment` 权限、重新签名公证，再在「设置 → 通知与显示」填密钥并发送测试推送。
3. **MSIX 正式签名**：买 Windows 代码签名证书，填 GitHub 仓库密钥 `WINDOWS_PFX`（base64）和 `WINDOWS_PFX_PASSWORD`，或上架 Microsoft Store。
4. **Windows 内置终端**：后端伪终端仅支持 macOS/Linux，Windows 上已隐藏终端标签页；以后可用 ConPTY 实现。
5. **SLE 研究会话**：按你的要求保持暂停；第三方评估报告与 V2.0 指令在 `~/troika-sle-paper/proposal/V2_PI_instructions.md`，恢复后团队会先交三份独立报告和 2–4 个带信号预试验的备选题目。
6. **正式版本发布**（版本号、Git 标签、GitHub Release）：`./release` 或 `scripts/release_sop.py`（不加 `--no-git`、加 `--github`）。

## 五、这几轮新增的主要能力（便于对外介绍）
古典界面（宋体、宣纸/藏青/古金、中英文字体分选）、启动动画、浑仪印图标；一页式 AI 接入向导（含国产 CLI、真实连通测试、按系统给命令）；全部标签页的新手引导；万能预览（TIFF/HEIC/Office/笔记本/音视频）；用量预警与自动暂停恢复；卡死工具与无人审批的自动处理；在服务器上计算（SSH）；网页版与加密公网分享；交叉审核与开题/成文两个决策关卡。

## 六、1.1.0（2026-12-02）
- 已发布并上线：安装包与 `latest.json`、`version.json` 在两台服务器的 `/product/synetheon/`；官网下载页、新闻页、主页（动态渐变背景）已部署（`~/Desktop/公司官网/deployment/20261202-synetheon-1.1.0/`）。
- 新增：学术绘图技能 `backend/skills/academic-figure-skill`（Apache-2.0，NOTICE 已注明）；应用内更新（`app/lib/core/update*.dart`、`app/lib/ui/update_dialog.dart`，与医记通同一套规则：启动 3 秒静默检查、24 小时内不再提醒、isForce / minSupportedVersion 强制更新、设置 → 关于手动检查；Mac 用更新 ZIP 原位替换，Windows 安装版静默运行新安装程序覆盖安装、免安装版替换文件夹，Linux 替换程序文件夹）。
- Windows 修复：后端的 HOME 设为用户目录；1.0.0 存在程序文件夹 `backend\undefined\.multiagents` 的数据首次启动自动迁移；安装程序只替换代码文件夹。
- 发版：`python3 scripts/release_sop.py --version x.y.z --notes "…;…" --notes-en "…;…" --publish --yes`（构建公证 Mac、更新 ZIP、云端构建 Windows/Linux、上传两台服务器并最后更新清单，改写官网 `synetheon-download.ts`）；之后官网要重新构建部署，新闻条目写在 `src/data/synetheon-releases.ts`。
- 待验证：应用内更新的真实端到端（1.0.0 没有更新功能，第一次真实更新是 1.1.0 → 下一版）；Windows 静默覆盖安装尚未在真机上跑过。
- 注意：Mac 磁盘接近满（发版时下载失败过一次），发版前留出 3 GB 以上空间。
