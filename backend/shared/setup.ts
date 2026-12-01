// ============================================================================
// Synetheon — first-run setup: is each agent CLI installed, logged in, and does it answer?
// ============================================================================
// POST /api/setup/status → every tool with: installed (path, version), logged in (and as what),
//                          the commands to install and log in on this OS.
// POST /api/setup/test   {id} → one real, tiny turn ("Reply with OK") through the CLI, with the
//                          same PATH and proxy the agents get. Costs a few tokens.
// Install commands are the vendors' official ones (checked Dec 2026):
//   Claude Code  curl -fsSL https://claude.ai/install.sh | bash       (Windows: irm https://claude.ai/install.ps1 | iex)
//   Codex        npm install -g @openai/codex                         (needs Node.js; or brew install --cask codex)
//   Antigravity  curl -fsSL https://antigravity.google/cli/install.sh | bash   (Windows: irm …/install.ps1 | iex)
// ============================================================================

import * as os from "node:os";
import { ENRICHED_PATH, whichCommand } from "../orchestrator/launcher.ts";
import { proxyEnv } from "./settings.ts";
import { loadCliProfiles, getCliProfile, buildCliArgv, type CliProfile } from "./cli-profiles.ts";
import * as fs from "node:fs";
import * as path from "node:path";

export type ToolId = "claude" | "codex" | "gemini" | "node" | "git";
export type SetupGroup = "core" | "more" | "prerequisite";

export interface SetupTool {
  /** A core tool, or the id of an agent CLI profile (qwen, kimi, iflow…) */
  id: string;
  /** core: the three built-in agents; more: other agent CLIs (many from Chinese vendors); prerequisite */
  group: SetupGroup;
  vendor: string | null;
  name: string;
  /** What it is for, one line */
  role: string;
  command: string;
  /** Needed by the app itself (git) or only by one install route (node) */
  kind: "agent" | "prerequisite";
  installed: boolean;
  path: string | null;
  version: string | null;
  /** null: not an account-based tool, or unknown */
  loggedIn: boolean | null;
  account: string | null;
  install: string[];
  login: string[];
  /** How to tell it worked */
  check: string;
  docs: string;
}

const win = process.platform === "win32";
const mac = process.platform === "darwin";

function env(): Record<string, string> {
  return { ...(process.env as Record<string, string>), PATH: ENRICHED_PATH, ...proxyEnv(), NO_COLOR: "1" };
}

async function run(cmd: string[], timeoutMs = 20_000, cwd = os.tmpdir(), extraEnv: Record<string, string> = {}): Promise<{ code: number; out: string }> {
  try {
    const p = Bun.spawn(cmd, { cwd, env: { ...env(), ...extraEnv }, stdout: "pipe", stderr: "pipe", stdin: "ignore" });
    const timer = setTimeout(() => p.kill(), timeoutMs);
    const [out, err] = await Promise.all([new Response(p.stdout).text(), new Response(p.stderr).text()]);
    const code = await p.exited;
    clearTimeout(timer);
    return { code, out: `${out}\n${err}`.trim() };
  } catch (e) {
    return { code: -1, out: e instanceof Error ? e.message : String(e) };
  }
}

const firstLine = (s: string) => s.split("\n").map((l) => l.trim()).find(Boolean) ?? null;

const SPEC: Record<ToolId, Omit<SetupTool, "installed" | "path" | "version" | "loggedIn" | "account" | "group" | "vendor">> = {
  git: {
    id: "git", name: "Git", role: "Keeps every change the agents make, so you can see and undo it", command: "git", kind: "prerequisite",
    install: mac ? ["xcode-select --install"] : win ? ["winget install --id Git.Git -e"] : ["sudo apt install -y git"],
    login: [], check: "git --version", docs: "https://git-scm.com/downloads",
  },
  node: {
    id: "node", name: "Node.js", role: "Needed to install Codex with npm", command: "node", kind: "prerequisite",
    install: mac ? ["brew install node"] : win ? ["winget install OpenJS.NodeJS.LTS"] : ["curl -fsSL https://deb.nodesource.com/setup_lts.x | sudo -E bash -", "sudo apt install -y nodejs"],
    login: [], check: "node --version", docs: "https://nodejs.org/",
  },
  claude: {
    id: "claude", name: "Claude Code", role: "Anthropic's agent: careful review, editing and writing", command: "claude", kind: "agent",
    install: win ? ["irm https://claude.ai/install.ps1 | iex"] : ["curl -fsSL https://claude.ai/install.sh | bash"],
    login: ["claude auth login"], check: "claude auth status", docs: "https://code.claude.com/docs/en/setup",
  },
  codex: {
    id: "codex", name: "Codex", role: "OpenAI's agent: research, code and long writing", command: "codex", kind: "agent",
    install: mac ? ["npm install -g @openai/codex", "# or: brew install --cask codex"] : ["npm install -g @openai/codex"],
    login: ["codex login"], check: "codex login status", docs: "https://developers.openai.com/codex",
  },
  gemini: {
    id: "gemini", name: "Antigravity (Gemini)", role: "Google's agent: large analyses and data work", command: "agy", kind: "agent",
    install: win ? ["irm https://antigravity.google/cli/install.ps1 | iex"] : ["curl -fsSL https://antigravity.google/cli/install.sh | bash"],
    login: ["agy"], check: "agy models", docs: "https://antigravity.google/",
  },
};

export const SETUP_ORDER: ToolId[] = ["git", "node", "claude", "codex", "gemini"];

const VENDOR: Record<ToolId, string | null> = { git: null, node: null, claude: "Anthropic", codex: "OpenAI", gemini: "Google" };

/** What each agent CLI preset is, for people who have not heard of it */
const PROFILE_ROLE: Record<string, string> = {
  qwen: "Alibaba's Qwen Code — sign in with a Qwen account or use an API key",
  kimi: "Moonshot's Kimi agent in the terminal",
  iflow: "iFlow's agent, with Qwen, Kimi, DeepSeek and other models",
  codebuddy: "Tencent's CodeBuddy agent",
  copilot: "GitHub Copilot in the terminal (needs a Copilot plan)",
  cursor: "Cursor's agent in the terminal",
  opencode: "An open-source agent that works with any model provider",
  "gemini-cli": "Google's open-source Gemini CLI",
};

async function inspect(id: ToolId): Promise<SetupTool> {
  const spec = SPEC[id];
  const exe = whichCommand(spec.command);
  const t: SetupTool = {
    ...spec, group: spec.kind === "prerequisite" ? "prerequisite" : "core", vendor: VENDOR[id],
    installed: !!exe, path: exe, version: null, loggedIn: null, account: null,
  };
  if (!exe) {
    if (spec.kind === "agent") t.loggedIn = false;
    return t;
  }
  const v = await run([exe, "--version"], 15_000);
  t.version = v.code === 0 ? firstLine(v.out)?.replace(/^v/, "") ?? null : null;
  if (id === "claude") {
    const r = await run([exe, "auth", "status"], 20_000);
    try {
      const j = JSON.parse(r.out.slice(r.out.indexOf("{"), r.out.lastIndexOf("}") + 1));
      t.loggedIn = !!j.loggedIn;
      t.account = j.loggedIn ? [j.authMethod, j.email ?? j.account?.email].filter(Boolean).join(" · ") || null : null;
    } catch {
      t.loggedIn = r.code === 0 && /logged in/i.test(r.out) ? true : false;
    }
  } else if (id === "codex") {
    const r = await run([exe, "login", "status"], 20_000);
    t.loggedIn = r.code === 0 && /logged in/i.test(r.out);
    t.account = t.loggedIn ? firstLine(r.out) : null;
  } else if (id === "gemini") {
    const r = await run([exe, "models"], 40_000);
    t.loggedIn = r.code === 0 && /gemini/i.test(r.out);
    t.account = t.loggedIn ? "Google" : null;
  }
  return t;
}

/**
 * The install commands for this computer. A preset written for macOS/Linux shells (curl … | bash)
 * is not shown on Windows — there the official guide is linked instead; tools that need uv say how
 * to get uv first, in this OS's shell.
 */
export function installFor(p: CliProfile, platform: NodeJS.Platform = process.platform): string[] {
  if (!p.install) return [];
  const w = platform === "win32";
  if (w && /\|\s*(ba|z)?sh\b|\bcurl\b/.test(p.install)) return [];
  const lines: string[] = [];
  if (/^uv\s/.test(p.install)) {
    lines.push(w
      ? '# uv first: powershell -ExecutionPolicy ByPass -c "irm https://astral.sh/uv/install.ps1 | iex"'
      : "# uv first: curl -LsSf https://astral.sh/uv/install.sh | sh");
  }
  if (/^npm\s/.test(p.install)) lines.push("# needs Node.js (see the line at the top)");
  lines.push(p.install);
  return lines;
}

/** Another agent CLI (a profile): installed or not, its version; signing in is checked by the test. */
async function inspectProfile(p: CliProfile): Promise<SetupTool> {
  const exe = whichCommand(p.command);
  const t: SetupTool = {
    id: p.id, group: "more", vendor: p.vendor ?? null, name: p.name,
    role: PROFILE_ROLE[p.id] ?? `${p.vendor ? `${p.vendor}'s` : "A"} command-line agent`,
    command: p.command, kind: "agent", installed: !!exe, path: exe, version: null,
    loggedIn: null, account: null,
    install: installFor(p),
    login: [p.command],
    check: `${p.command} --version`, docs: p.docs ?? "",
  };
  if (exe) {
    const v = await run([exe, "--version"], 15_000);
    t.version = v.code === 0 ? firstLine(v.out)?.replace(/^v/, "") ?? null : null;
  }
  return t;
}

export async function setupStatus(): Promise<{ os: string; tools: SetupTool[] }> {
  // gemini-cli and agy are different programs; every profile is listed
  const tools = await Promise.all([...SETUP_ORDER.map(inspect), ...loadCliProfiles().map(inspectProfile)]);
  return { os: process.platform, tools };
}

/** One real, tiny turn through the CLI. */
export async function setupTest(id: string): Promise<{ ok: boolean; seconds: number; reply: string }> {
  if (!(SETUP_ORDER as string[]).includes(id)) return await profileTest(id);
  const spec = SPEC[id as ToolId];
  const exe = whichCommand(spec.command);
  if (!exe) return { ok: false, seconds: 0, reply: `${spec.command} is not installed` };
  const prompt = "This is a connectivity test. Reply with exactly the word OK and nothing else.";
  const cmd =
    id === "claude" ? [exe, "-p", prompt, "--model", "haiku", "--output-format", "text"]
    : id === "codex" ? [exe, "exec", "--skip-git-repo-check", prompt]
    : id === "gemini" ? [exe, "-p", prompt, "--print-timeout", "100s"]
    : [exe, "--version"];
  const started = Date.now();
  const r = await run(cmd, 120_000);
  const seconds = Math.round((Date.now() - started) / 100) / 10;
  const tail = r.out.split("\n").filter((l) => l.trim()).slice(-6).join("\n").slice(-600);
  return { ok: r.code === 0 && /\bOK\b/.test(r.out), seconds, reply: tail || `(exit ${r.code})` };
}

/** One real turn through an agent CLI profile, in a scratch folder. */
async function profileTest(id: string): Promise<{ ok: boolean; seconds: number; reply: string }> {
  const p = getCliProfile(id);
  if (!p) return { ok: false, seconds: 0, reply: `Unknown CLI "${id}"` };
  const exe = whichCommand(p.command);
  if (!exe) return { ok: false, seconds: 0, reply: `${p.command} is not installed` };
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), "synetheon-setup-test-"));
  try {
    const mcpFile = path.join(dir, "mcp.json");
    fs.writeFileSync(mcpFile, JSON.stringify({ mcpServers: {} }));
    const argv = buildCliArgv(p, { prompt: "This is a connectivity test. Reply with exactly the word OK and nothing else. Do not use any tools.", mcpFile, cwd: dir });
    argv[0] = exe;
    const started = Date.now();
    const r = await run(argv, 150_000, dir, p.env ?? {});
    const seconds = Math.round((Date.now() - started) / 100) / 10;
    const tailText = r.out.split("\n").filter((l) => l.trim()).slice(-6).join("\n").slice(-600);
    // Not signed in shows up here: the CLI asks for a login or an API key
    return { ok: r.code === 0 && /\bOK\b/.test(r.out), seconds, reply: tailText || `(exit ${r.code})` };
  } finally {
    fs.rmSync(dir, { recursive: true, force: true });
  }
}

export function isToolId(x: unknown): x is string {
  return typeof x === "string" && ((SETUP_ORDER as string[]).includes(x) || getCliProfile(x) !== null);
}
