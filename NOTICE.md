# Notices

**Synetheon (智谕)**, © 2026 Shanghai Punovia Technology Co., Ltd. (上海谱纳创思科技有限公司), is based on **multiagents** by Arman Andreasyan
(<https://github.com/zetbrush/multiagents>, MIT License). The backend in `backend/`
is a modified version of it; see `LICENSE` and `backend/LICENSE`.

Synetheon works with, but is not affiliated with or endorsed by, Anthropic (Claude Code),
OpenAI (Codex) or Google (Gemini / Antigravity). Those names are trademarks of their owners.

## Bundled third-party software

| Component | License | Where |
|---|---|---|
| multiagents | MIT | `backend/` |
| Bun runtime | MIT; statically links JavaScriptCore/WebKit (LGPL-2) — patched WebKit source: <https://github.com/oven-sh/webkit> | `Synetheon.app/Contents/Resources/bun/` (full text: `bun/LICENSE.md`) |
| @modelcontextprotocol/sdk and other npm packages | see each package's LICENSE | `backend/node_modules/` |
| Flutter and Dart packages | BSD / MIT / Apache-2.0 | listed in the app under Settings → About → Licenses |
| academic-figure-skill (Tingxi Yu, <https://github.com/TingxiYu/academic-figure-skill>, commit 1df9940; example images reduced to 256 colours, test harness and other-tool installers left out) | Apache-2.0 | `backend/skills/academic-figure-skill/` (full text: `LICENSE` there) |
