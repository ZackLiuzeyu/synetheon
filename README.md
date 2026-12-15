# 智谕（Synetheon）

智谕是多 Agent 协同工作平台：让来自不同服务商的 AI 在同一个工作空间中共享上下文、分工执行、交叉审核，关键决定由你作出。支持 macOS、Windows 与 Linux。

[产品介绍](https://punovia.cn/product/synetheon) · [下载与安装](https://punovia.cn/product/synetheon/download) · [隐私政策](https://punovia.cn/product/synetheon/privacy-policy)

智谕运行在你的电脑上。选定项目文件夹和目标，再挑选 AI 成员组成团队；它们在项目中读写文件、运行命令并互相沟通。你可以使用已登录的命令行 Agent，也可以接入 OpenAI 兼容 API（包括本地 Ollama）。一个 AI 账号或 API 密钥就能开始；跨服务商审核需要接入相应成员。智谕不提供模型，也不转售订阅。

项目文件与会话保存在本机。成员工作所需的内容会由对应命令行工具或 API 发送给 AI 服务商。AI 生成内容可能有误，重要结论请自行核对。更多数据流向与权限边界见[官网说明](https://punovia.cn/product/synetheon)。

基于 Arman Andreasyan 的开源项目 [multiagents](https://github.com/zetbrush/multiagents)（MIT 许可）改写，见 `LICENSE`、`NOTICE.md`。

```
backend/   bun + TypeScript 后端（broker、调度器、控制台 API），即改写后的 multiagents
app/       Flutter 客户端（重写了原网页的全部界面）
scripts/   build_macos.sh：打包成自带后端的 .app
dist/      本地打包产物（不纳入 Git）
design/    图标源文件：make_icon.py 画图标，apply_icons.py 写入各平台（macOS/iOS/Android/Windows/Web）
```

## 架构

后端负责启动、监管 claude / codex / gemini 进程，这部分保持 TypeScript 不变；Flutter 只替换界面，通过原有的 HTTP API（`POST /api/<action>`）和 WebSocket（`/ws` 推送状态）通信，行为与网页版一致。

- **macOS / Windows / Linux**：App 启动时自动拉起内置后端（macOS 在 `Contents/Resources/backend` + 内置 bun；Windows/Linux 在可执行文件旁的 `backend/`、`bun/`），⌘Q 退出 App 时一并停止；broker 没有别人在用（没有活着的 agent 或终端会话连着它）时也一起停掉，不留后台进程。broker 中途没了，控制台会在 10 秒内自动重启它。如果端口上已有控制台服务在跑，就直接连它。
- **构建**：macOS 用 `./release` 或 `scripts/build_macos.sh`；Windows/Linux 由 GitHub Actions（`.github/workflows/desktop.yml`）构建 `synetheon-windows-x64.zip` / `synetheon-linux-x64.tar.gz`，并启动打包后的 App 检查后端和 broker 都能起来（本地也可用 `scripts/build_windows.ps1`、`scripts/build_linux.sh`）。
- **手机 / 平板**：在 Mac 端「设置 → 允许局域网访问」并设置访问令牌（≥12 位），手机端选「远程服务器」，填 `http://<Mac 的 IP>:7900` 和同一令牌。

## 使用

```bash
./release                         # 正式发布：测试 → 签名 → 公证 → DMG → 安装 → 打标签（见 docs/RELEASE.md）
scripts/build_macos.sh            # 打包到 dist/Synetheon.app
scripts/build_macos.sh --install  # 打包并复制到 /Applications
```

开发调试：`cd app && flutter run -d macos`（调试版会自动找到上级目录的 `backend/`）。

## 医学论文技能（medical-paper）

为写医学论文打造的一整套能力，位于 `backend/skills/medical-paper/`：

- **文献核查工具（所有 agent 都能用）**：`verify_reference` 核查单条文献、`check_references` 批量核查整份参考文献、`search_literature` 在 PubMed 检索真实文献。数据来自 Crossref 和 PubMed：报告「已核实 / 信息不符（标题、第一作者、年份、期刊哪里不对）/ 未能确认 / 查无此文（可能是编造的）/ 已撤稿」。宁可「未能确认」也不误判为「已核实」。
- **技能本身**：`SKILL.md`（硬性规则：不凭记忆引用、定稿前全量核查、引用须支持对应句子、不编造数据、遵循报告规范、结论匹配研究设计、科学判断交给人）+ 参考文件（报告规范 CONSORT/STROBE/PRISMA/STARD/TRIPOD/CARE/ARRIVE…、IMRaD 各部分写法、统计报告、引用格式 Vancouver/AMA/GB/T 7714、中英文学术写作与声明、投稿与修回）+ 回复信、投稿信模板。新建团队时勾选后，会装进项目的 `.claude/skills/`（Claude 自动识别），所有 agent 开工前都会先读它。
- **研究模板**：新建团队里一键选择「医学论文写作 / 审稿意见修回 / 系统综述·Meta 分析 / 开题报告·基金申请」，自动配好主笔、文献核查、方法学与统计审稿、主编等角色、任务、计划和流程。
- **参考文献核查面板**：在预览里打开稿件（.docx/.md/.txt）点「核查参考文献」，或在会话菜单里粘贴列表，逐条给出结果和真实记录的链接，可复制报告。

注意：核查时会把参考文献的文字发给 Crossref 和 PubMed（公开数据库）进行查询。

## 科研全流程：选题 → 开题 → 分析 → 写作

新建团队选「全流程：选题→开题→分析→写作」：Codex（调研与主笔）、Gemini（数据分析）、Claude（主编·审核）各一个，按阶段推进，每个阶段结束先交叉审核、再给你发阶段小结，等你说「继续」才进入下一阶段；你随时可以插话改方向（或用问答模式打断）。

**默认分工（所有研究模板都一样）**：Codex 做背景调研、文献和写作；Gemini 量大管饱，负责全部分析（数据、统计、图表）；Claude 只审不写，审核 Codex 和 Gemini 的产出并把关每个阶段。新建团队的默认团队就是「调研 + 分析 + 审核」。

**角色决定行为**：角色从预设里选（下拉框，也可「自定义角色…」）。每个预设角色在后端有自己的工作规范和完成标准（`backend/adapters/role-practices.ts`：调研与主笔、文献调研、生信/统计分析、主编·审核、方法学审稿、评审专家，以及原作者的软件工程师、代码评审、测试、设计师、技术负责人）；审核类角色（主编、审稿、评审、Reviewer、QA、Tech Lead）完成即通过、收到别人的审核请求、它的 approve 才让别人算完成（`backend/shared/roles.ts`）。英文关键词按整词匹配，所以「clinical」「study design」不会误触发命令行或 UI 设计的规范。

- **开题技能 `research-proposal`**：PICO/PECO → MeSH+自由词检索式（S1–S6 六组，含专门验证「没人做过」的检索）→ 检索记录、筛选记录 → 证据图谱 → 六类研究空白 → 3–5 个候选选题按**创新性、临床意义、可行性**三个维度打分（每个分值有锚定标准和证据要求，外加淘汰标准），由你选题，再写开题报告。
- **分析技能 `bioinformatics-analysis`**：脚本化可复现（固定种子、记录版本、原始数据只读）、先写分析计划再跑、关键结果由另一家的 agent 用另一种语言独立复算（附容差和对照表）、AUC ≥ 0.95 必须先查数据泄漏和过拟合；各类分析的规范（差异表达、富集、WGCNA、去卷积、单细胞伪 bulk、机器学习、生存、孟德尔随机化、Meta）和审稿人常抓的错误。
- **图表规范**：`references/figures.md` 对比各 OA 期刊的图表要求（宽度、字体、字号、面板标号、格式、分辨率），附 ggplot2（`theme_pub.R`）和 matplotlib（`pubfig.py`）模板，按期刊一键切换尺寸和字号，导出可编辑 Arial 的 PDF + 600 dpi TIFF。
- **导师风格（默认写作模板）**：`medical-paper/references/house-style.md` 从导师亲手改过的稿件（488 处插入、248 处删除、2 条批注）里提炼：一段式摘要、三段式引言、结果小标题写成结论句、方法写完整句子、所有运算符两侧加空格（n = 30、P < 0.05）、不用「≈」报告统计量、AUC = 1 要先排除过拟合……以及版式（Times New Roman 10 磅、1.5 倍行距、首行缩进、连续行号、A4、三线表、EndNote 编号文献）。`templates/md2docx.py` 把按骨架写的 Markdown 直接转成这个版式的 Word（无需安装任何依赖）。示例都是改写过的句式，没有收录稿件原文。
- **期刊要求库**：`journal_guide` 工具 + `journals.json`，78 本期刊（Frontiers、PLOS、BMC、Nature 子刊、OUP、Wiley、Elsevier/Cell/Lancet、MDPI、BMJ、肾脏/风湿/过敏领域期刊），每本都有官方投稿须知链接；Frontiers、PLOS、OUP 的条目读自官方页面，Nature/Elsevier/Wiley 是出版社通用规范，BMC/Cell/MDPI 等官网拒绝程序读取的标为「未核实」。投稿前务必点链接核对。

## 交叉审核（不同厂家的 AI 互相纠错）

agent 完成开题、分析、图表、稿件或代码后调用 `request_review`：自动挑其他厂家的队友（每家一个，优先审稿角色）**独立**复核——没交意见前看不到别人的意见。全部通过就继续；全部要求修改就改完进入下一轮；**意见不一致，或作者不同意审核意见时，交给你裁决**。「交叉审核」标签页列出每项审核、各家意见和分歧，点「裁决」选择通过 / 修改 / 放弃并附说明，裁决会发给作者和审核者。审核记录存在会话知识库里（不会被 agent 删除），审核消息和裁决走正常消息通道，所以待命中的 Gemini 也会被唤醒。

## 改动与通知

- **「改动」标签页**：列出 agent 对项目做的所有改动（对比上次 git 提交），逐个文件看差异；可勾选后一键提交，或放弃改动（恢复到上次提交、删除新文件）。项目还不是 git 仓库时可一键初始化。后端自己的 `.multiagents/` 记录文件不会出现、也不会被提交。
- **系统通知**：窗口在后台或已关闭（⌘W）时，有步骤等你批准、agent 给你发消息、团队等你最终批准，都会弹系统通知。首次启动 macOS 会询问是否允许通知；可在「设置 → 通知」关闭。

## 独立工作区（git worktree）

添加 agent 或新建团队时可勾选「独立工作区」：该 agent 在自己的副本和分支（`synetheon/<会话>/<agent>`，位于 `~/.multiagents/worktrees/`）里工作，多个 agent 同时改同一个文件也不会互相覆盖。

- agent 不提交；它的改动在「改动」标签里选「X 的独立工作区」查看。
- 「合并到主目录」把它的工作以**未提交改动**的形式带进主目录，由你检查后提交。你自己在改的同名文件不会被覆盖（会拒绝合并）；两个 agent 改了同一处时会出现标准的冲突标记，在「改动」里标红。
- 「删除工作区」删掉副本和分支；删除会话时也会一并清理。
- 项目沙盒对独立 agent 的边界是它自己的工作区。需要项目是已有提交的 Git 仓库。

## 分支、推送与 PR

「改动」标签页顶部的分支菜单：切换 / 新建分支、拉取（仅快进）、推送，并显示待推送/待拉取的提交数。「创建 PR」通过 GitHub 命令行 `gh` 推送当前分支并在 GitHub 上开 PR（需先 `gh auth login`）；该分支已有 PR 时显示链接。在某个 agent 的独立工作区里则是「推送并创建 PR」：先把它的工作提交到它自己的分支，再推送、开 PR，方便在 GitHub 上审阅 agent 的工作。推送和开 PR 前都会确认。

## 内置终端

「终端」标签页：在项目目录或某个 agent 的独立工作区里打开你的登录 shell（zsh 等，`claude`、`codex`、`agy` 都在 PATH 里），可同时开多个，切换标签不会断开。shell 跑在后端（`backend/dashboard/terminal.ts`，伪终端 + WebSocket），所以手机/平板远程连接时也能用；它用的是你自己的权限，不受项目沙盒限制，受访问令牌保护。

## 项目沙盒（默认开启）

每个会话都有「项目沙盒」开关（会话栏的绿色标签，新建团队时也可勾选）。开启时：

| agent | 项目目录内 | 项目目录外 |
|---|---|---|
| Claude | 正常工作，「完全自主」模式照样不打扰你；命令行跑在 Claude 自带的内核沙盒里 | 文件读写 → 弹出审批卡；命令想跳出沙盒 → 审批卡 |
| Codex | 内核沙盒，只能写项目目录 | 申请提权 → 审批卡（审批策略由 never 改为 on-request） |
| API agent | 正常工作 | 文件操作 → 审批卡；命令行跑在内核沙盒里 |
| Gemini | 内核沙盒 | 该 CLI 没有审批通道，直接拒绝写入 |

内核沙盒用的是 macOS Seatbelt：家目录和外接磁盘里，只有项目目录和各 CLI 自己的状态目录（~/.claude、~/.codex、~/.gemini、~/.npm、缓存等）可写；软链接绕不过去，~/.zshrc、~/.ssh 这类文件也写不了。实现见 `backend/orchestrator/confinement.ts`。

## 网络代理

「设置 → 网络代理」：打开后 Claude、Codex、Gemini（以及额度查询）都通过本机代理 `127.0.0.1:<端口>` 联网，端口填代理软件（Clash、V2Ray 等）的 HTTP / 混合端口；保存时会检查该端口有没有程序在监听。默认关闭；对之后启动的 agent 生效，不用重启。设置存在后端所在电脑的 `~/.multiagents/settings.json`，所以手机远程连接时改的是 Mac 上的设置。

## 登录与各 CLI

App 里不需要登录任何东西：后端直接启动你电脑上的 `claude`、`codex`、`agy`，它们用的是你在终端里登录好的账号（Claude、agy 在钥匙串，Codex 在 `~/.codex/auth.json`）。终端里能用，App 里就能用；换账号也是在终端里换。

Gemini 通过 Antigravity CLI（`agy`）以常驻会话运行（`agy --input-format stream-json`，见 `backend/orchestrator/agy-driver.ts`），和 Claude 一样：你和队友的消息直接作为它的下一轮写进去，不用重新拉起；它会把一轮做完再读下一条（agy 没有轮中插话）。「打断」和换模型会让 agy 在同一对话里（`--conversation`）重启，排在后面的消息不会丢。模型名要用 `agy models` 列出的（如 `gemini-4-neon-high`、最便宜的 `gemini-3.8-flash-low`），agy 拒绝的模型会在「活动」里显示原因。如果某版 agy 的常驻会话出问题，可设 `MULTIAGENTS_AGY_ONESHOT=1` 退回「每轮一个进程、有消息再唤醒」的旧方式。

## 其他 CLI 与国产模型

除了 Claude、Codex、Gemini，还有三种方式把别的 AI 拉进团队：

- **其他 CLI**（agent 类型「其他 CLI」，`backend/shared/cli-profiles.ts`）：任何能非交互执行一段提示词的 agent CLI 都能加入团队。内置预设：Qwen Code（阿里）、Kimi Code CLI（月之暗面）、iFlow CLI、CodeBuddy Code（腾讯）、GitHub Copilot CLI、Cursor CLI、opencode、Gemini CLI。「设置 → CLI 工具」里能看到哪些已安装、复制安装命令、「试运行」一轮检查参数，也能改预设或添加任意 CLI（命令、参数模板 `{prompt}` `{model}` `{mcp_file}` `{cwd}`、MCP 注入方式、输出格式、状态目录、环境变量；存在 `~/.multiagents/clis.json`）。支持 MCP 的 CLI 会拿到团队工具（消息、计划、交叉审核）；每条消息跑一轮，结束后待命，来消息自动再启动。它们无人值守运行（用各自的自动批准参数），项目沙盒照样生效，只额外放行该 CLI 自己的状态目录（如 `~/.copilot`）。各家 CLI 的参数随版本变化：预设按 2026-11 的官方文档编写，Copilot CLI 已在本机实测，其余装好后请先「试运行」。
- **Claude Code 跑国产模型**：在「模型接入」里给 DeepSeek、通义千问、Kimi、智谱 GLM、MiniMax 等填上 **Anthropic 兼容地址**（预设已带），新建 Claude agent 时「模型来源」选它，就用 Claude Code 自带的工具链跑这家的模型（`ANTHROPIC_BASE_URL` / `ANTHROPIC_AUTH_TOKEN`，所有模型档位都映射到你选的模型）。
- **OpenAI 兼容 API**（agent 类型「Other (OpenAI-compatible API)」）：DeepSeek、通义千问、Kimi、GLM、MiniMax、豆包（火山方舟）、百度千帆、腾讯混元、阶跃星辰、硅基流动、OpenRouter、本地 Ollama……在进程内运行，用 Synetheon 自己的文件/命令工具。

交叉审核按「实际用的是谁家的模型」挑审稿人：跑在 DeepSeek 上的 Claude Code 和 DeepSeek API agent 算同一家，Qwen Code 和 Kimi 算两家。

## 注意

- **⌘W 只关窗口**，App、后端和 agent 都继续运行；点 Dock 图标或「窗口 → 显示主窗口」（⌘0）回来。**⌘Q 才是退出**，退出时由 App 启动的 agent 会被停止，之后可用「重新拉起断开的 agent」恢复。
- **端口**：7900 已被别的控制台服务占用时，App 会直接连上它而不是启动内置后端；可在设置里换个端口。会话数据在 `~/.multiagents/peers.db`。
- App 本身不开 App Sandbox：App Sandbox 会被所有子进程继承，并把 HOME 重定向到容器里，claude/codex 会找不到登录信息和配置，根本跑不起来。限制 agent 范围的是上面的项目沙盒。
- 打包脚本会自动用钥匙串里的 Developer ID 证书签名（Hardened Runtime），并用公司统一的公证凭证公证、装订票据（与 pncs_app 的发布脚本相同）：优先钥匙串里的 `punovia-notary`（可用 `NOTARY_PROFILE` 改），不可用时改用 App Store Connect API Key（`ASC_KEY_ID` / `ASC_ISSUER_ID` / `ASC_PRIVATE_KEY_PATH`，或 Blitz 的 `~/.blitz/asc-agent/config.json`）。本地快速打包可用 `NOTARIZE=0` 跳过公证。
- 后端改动：① `dashboard/server.ts` 新增 `MULTIAGENTS_WEB_HOST` / `MULTIAGENTS_WEB_TOKEN`，默认仍只监听 127.0.0.1，监听其他地址时必须设置令牌；② 项目沙盒（`orchestrator/confinement.ts`，接入 launcher / runtime / api-driver / codex-driver，测试在 `tests/confinement.test.ts`）。

## 测试

```bash
cd app
flutter analyze
flutter test                                              # 界面渲染（桌面 + 手机宽度，各标签页）与文件链接解析
MA_SERVER=http://127.0.0.1:7900 flutter test test/api_live_test.dart   # 连真实后端的只读接口测试
```

后端：`cd backend && HOME=$(mktemp -d) bun test`（含 `tests/gemini-agent.test.ts`：用仿真 agy 走真实 broker + 控制台，验证 Gemini 待命、被你或队友的消息唤醒、接着同一对话、回复送达）。连真实 CLI 的联测要 `MULTIAGENTS_LIVE_TESTS=1`（消耗额度）：`tests/live-gemini.test.ts` 用真实 agy，`tests/live-team.test.ts` 让 Claude（haiku）、Codex（gpt-6-luna）、Gemini（gemini-3.8-flash-low）用最便宜的模型合作完成一个小任务（约 1 分钟）。

`test/render_test.dart` 支持 `MA_STATE=<state.json> MA_OUT=<目录>`，用录下来的真实状态渲染出截图检查界面。
