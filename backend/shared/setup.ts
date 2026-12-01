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

export type ToolId = "claude" | "codex" | "gemini" | "node" | "git";

export interface SetupTool {
  id: ToolId;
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

async function run(cmd: string[], timeoutMs = 20_000, cwd = os.tmpdir()): Promise<{ code: number; out: string }> {
  try {
    const p = Bun.spawn(cmd, { cwd, env: env(), stdout: "pipe", stderr: "pipe", stdin: "ignore" });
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

const SPEC: Record<ToolId, Omit<SetupTool, "installed" | "path" | "version" | "loggedIn" | "account">> = {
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

export const SETUP_ORDER: ToolId[] = ["git", "claude", "codex", "node", "gemini"];

async function inspect(id: ToolId): Promise<SetupTool> {
  const spec = SPEC[id];
  const exe = whichCommand(spec.command);
  const t: SetupTool = { ...spec, installed: !!exe, path: exe, version: null, loggedIn: null, account: null };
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

export async function setupStatus(): Promise<{ os: string; tools: SetupTool[] }> {
  const tools = await Promise.all(SETUP_ORDER.map(inspect));
  return { os: process.platform, tools };
}

/** One real, tiny turn through the CLI. */
export async function setupTest(id: ToolId): Promise<{ ok: boolean; seconds: number; reply: string }> {
  const spec = SPEC[id];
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

export function isToolId(x: unknown): x is ToolId {
  return typeof x === "string" && (SETUP_ORDER as string[]).includes(x);
}
