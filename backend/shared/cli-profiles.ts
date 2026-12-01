// ============================================================================
// Synetheon — any agent CLI as a team member (agent type "custom")
// ============================================================================
// A CLI profile says how to run one agent CLI non-interactively: the command,
// the argument template, how it is told about the team-tools MCP server and
// what its output looks like. Built-in presets cover the common CLIs (Qwen
// Code, Kimi, iFlow, CodeBuddy, Copilot, Cursor, opencode, Gemini CLI…); the
// person can edit them or add any other CLI. Edited and added profiles live in
// ~/.multiagents/clis.json; a profile there with a preset's id replaces it.
//
// A custom agent runs one process per turn (like `agy -p`): it reads teammate
// messages through the MCP tools ([PENDING MESSAGES] + inbox file), ends its
// turn, and is started again when a message arrives (runtime.ts standby).
//
// Argument template tokens: {prompt} the task text, {model} the model,
// {mcp_file} a JSON file {"mcpServers": {...}} written for this agent,
// {cwd} the project folder. An argument that contains a token whose value
// is empty is dropped; model_args are only added when a model is set.
// ============================================================================

import * as fs from "node:fs";
import * as path from "node:path";
import { homedir } from "node:os";

/** How the CLI learns about the team-tools MCP server. */
export type CliMcpMode =
  /** A per-agent JSON file passed in the args through {mcp_file} */
  | { kind: "file" }
  /** Merged into a JSON settings file in the project, under `mcpServers` (Qwen/iFlow/Gemini/Cursor style) */
  | { kind: "settings"; path: string }
  /** opencode.json in the project: `mcp: {name: {type: "local", command: [...], environment}}` */
  | { kind: "opencode" }
  /** The CLI has no MCP support: it cannot use the team tools (it only gets its task) */
  | { kind: "none" };

export interface CliProfile {
  id: string;
  name: string;
  /** Who makes it, for the picker ("Alibaba", "Moonshot"…) */
  vendor?: string;
  /** Executable name or absolute path */
  command: string;
  args: string[];
  /** Added only when the agent has a model set, e.g. ["--model", "{model}"] */
  model_args?: string[];
  mcp: CliMcpMode;
  /** "stream": JSON lines (Claude, Gemini or OpenAI style events, detected per line); "text": plain output */
  output: "stream" | "text";
  /** Extra environment for the process */
  env?: Record<string, string>;
  /** Home-relative folders the CLI writes its own state to (sessions, logs, login): writable under the project sandbox */
  state_dirs?: string[];
  /** Model names to suggest */
  models?: string[];
  install?: string;
  docs?: string;
  /** False for presets whose flags were taken from the docs but not run here; the dialog says to try it */
  verified?: boolean;
  /** Set on the presets themselves (not stored) */
  builtin?: boolean;
}

/**
 * Presets. CLI flags change between versions: these follow each project's docs
 * as of 2026-11 — the dialog's "Try it" runs one turn to check a profile.
 */
export const CLI_PRESETS: CliProfile[] = [
  {
    id: "qwen", name: "Qwen Code", vendor: "Alibaba", command: "qwen",
    args: ["-p", "{prompt}", "--approval-mode", "yolo", "--output-format", "stream-json"],
    model_args: ["-m", "{model}"],
    state_dirs: [".qwen"],
    mcp: { kind: "settings", path: ".qwen/settings.json" },
    output: "stream",
    models: ["qwen3-coder-plus", "qwen3-coder-flash", "qwen3-max"],
    install: "npm install -g @qwen-code/qwen-code",
    docs: "https://qwenlm.github.io/qwen-code-docs/en/users/features/headless",
  },
  {
    id: "kimi", name: "Kimi Code CLI", vendor: "Moonshot", command: "kimi",
    args: ["-p", "{prompt}", "--output-format", "stream-json", "--yolo", "--mcp-config-file", "{mcp_file}"],
    model_args: ["-m", "{model}"],
    state_dirs: [".kimi"],
    mcp: { kind: "file" },
    output: "stream",
    models: ["kimi-k2", "kimi-for-coding"],
    install: "uv tool install kimi-cli",
    docs: "https://moonshotai.github.io/kimi-cli/en/reference/kimi-command.html",
  },
  {
    id: "iflow", name: "iFlow CLI", vendor: "iFlow", command: "iflow",
    args: ["-p", "{prompt}", "--yolo"],
    model_args: ["-m", "{model}"],
    state_dirs: [".iflow"],
    mcp: { kind: "settings", path: ".iflow/settings.json" },
    output: "text",
    models: ["qwen3-coder-plus", "kimi-k2", "glm-4.6", "deepseek-v3.2"],
    install: "npm install -g @iflow-ai/iflow-cli",
    docs: "https://platform.iflow.cn/en/cli/configuration/settings",
  },
  {
    id: "codebuddy", name: "CodeBuddy Code", vendor: "Tencent", command: "codebuddy",
    args: ["-p", "{prompt}", "--output-format", "stream-json", "--dangerously-skip-permissions", "--mcp-config", "{mcp_file}"],
    model_args: ["--model", "{model}"],
    state_dirs: [".codebuddy"],
    mcp: { kind: "file" },
    output: "stream",
    install: "npm install -g @tencent-ai/codebuddy-code",
    docs: "https://www.codebuddy.ai/docs/cli/cli-reference",
  },
  {
    id: "copilot", name: "GitHub Copilot CLI", vendor: "GitHub", command: "copilot",
    args: ["-p", "{prompt}", "--allow-all", "--no-ask-user", "-s", "--additional-mcp-config", "@{mcp_file}"],
    model_args: ["--model", "{model}"],
    state_dirs: [".copilot"],
    mcp: { kind: "file" },
    output: "text",
    // Which models a Copilot plan may use differs per account (`copilot help config` lists all of
    // them; on the account this was tried with only "auto" ran). Leave the model empty, or "auto".
    models: ["auto"],
    install: "npm install -g @github/copilot",
    docs: "https://docs.github.com/copilot/how-tos/use-copilot-agents/use-copilot-cli",
    verified: true,
  },
  {
    id: "cursor", name: "Cursor CLI", vendor: "Cursor", command: "cursor-agent",
    args: ["-p", "{prompt}", "--output-format", "stream-json", "--force"],
    model_args: ["--model", "{model}"],
    state_dirs: [".cursor"],
    mcp: { kind: "settings", path: ".cursor/mcp.json" },
    output: "stream",
    install: "curl https://cursor.com/install -fsS | bash",
    docs: "https://cursor.com/docs/cli/overview",
  },
  {
    id: "opencode", name: "opencode", vendor: "SST", command: "opencode",
    args: ["run", "{prompt}"],
    model_args: ["--model", "{model}"],
    state_dirs: [".local/share/opencode", ".config/opencode"],
    mcp: { kind: "opencode" },
    output: "text",
    models: ["deepseek/deepseek-chat", "moonshotai/kimi-k2", "zhipuai/glm-4.6", "alibaba/qwen3-coder-plus"],
    install: "npm install -g opencode-ai",
    docs: "https://opencode.ai/docs/cli/",
  },
  {
    id: "gemini-cli", name: "Gemini CLI", vendor: "Google", command: "gemini",
    args: ["-p", "{prompt}", "--yolo", "--output-format", "stream-json"],
    model_args: ["-m", "{model}"],
    state_dirs: [".gemini"],
    mcp: { kind: "settings", path: ".gemini/settings.json" },
    output: "stream",
    // Headless runs in a folder never opened interactively are refused unless it is trusted
    env: { GEMINI_CLI_TRUST_WORKSPACE: "true" },
    models: ["gemini-2.5-pro", "gemini-2.5-flash"],
    install: "npm install -g @google/gemini-cli",
    docs: "https://github.com/google-gemini/gemini-cli/blob/main/docs/cli/headless.md",
  },
];

function clisFile(): string {
  return process.env.MULTIAGENTS_CLIS_FILE ?? path.join(process.env.HOME ?? homedir(), ".multiagents", "clis.json");
}

function loadStored(): CliProfile[] {
  try {
    const raw = JSON.parse(fs.readFileSync(clisFile(), "utf-8"));
    return Array.isArray(raw) ? raw.filter((p) => p && typeof p.id === "string" && typeof p.command === "string" && Array.isArray(p.args)) : [];
  } catch {
    return [];
  }
}

function writeStored(list: CliProfile[]): void {
  const file = clisFile();
  fs.mkdirSync(path.dirname(file), { recursive: true });
  fs.writeFileSync(file, JSON.stringify(list.map(({ builtin: _b, ...p }) => p), null, 2));
}

/** Presets (replaced by a stored profile with the same id) followed by the person's own. */
export function loadCliProfiles(): CliProfile[] {
  const stored = loadStored();
  const byId = new Map(stored.map((p) => [p.id, p]));
  const out: CliProfile[] = CLI_PRESETS.map((p) => (byId.has(p.id) ? { ...byId.get(p.id)!, builtin: true } : { ...p, builtin: true }));
  for (const p of stored) if (!CLI_PRESETS.some((b) => b.id === p.id)) out.push({ ...p, builtin: false });
  return out;
}

export function getCliProfile(id: string | null | undefined): CliProfile | null {
  if (!id) return null;
  return loadCliProfiles().find((p) => p.id === id) ?? null;
}

function slug(name: string, taken: Set<string>): string {
  const base = name.toLowerCase().normalize("NFKD").replace(/[^a-z0-9]+/g, "-").replace(/^-|-$/g, "") || "cli";
  let id = base;
  for (let i = 2; taken.has(id); i++) id = `${base}-${i}`;
  return id;
}

/** Validate and store a profile (an edited preset is stored under the preset's id). */
export function saveCliProfile(input: Partial<CliProfile> & { name: string; command: string }): CliProfile {
  const name = String(input.name ?? "").trim();
  const command = String(input.command ?? "").trim();
  if (!name) throw new Error("A CLI needs a name");
  if (!command) throw new Error("A CLI needs a command");
  if (/\s/.test(command) && !fs.existsSync(command)) throw new Error("The command is one executable (put its arguments under Arguments)");
  const args = strList(input.args);
  const modelArgs = strList(input.model_args);
  const mcp = parseMcp(input.mcp);
  if (mcp.kind === "file" && !args.some((a) => a.includes("{mcp_file}"))) {
    throw new Error("With \"MCP config file in the arguments\", one argument must contain {mcp_file}");
  }
  if (!args.some((a) => a.includes("{prompt}"))) throw new Error("One argument must contain {prompt} (where the task text goes)");
  const stored = loadStored();
  const all = loadCliProfiles();
  const id = input.id && all.some((p) => p.id === input.id) ? input.id : slug(name, new Set(all.map((p) => p.id)));
  const preset = CLI_PRESETS.find((p) => p.id === id);
  const profile: CliProfile = {
    id, name, command, args,
    ...(modelArgs.length ? { model_args: modelArgs } : {}),
    mcp,
    output: input.output === "stream" ? "stream" : "text",
    ...(input.vendor?.trim() ? { vendor: input.vendor.trim() } : preset?.vendor ? { vendor: preset.vendor } : {}),
    ...(input.env && typeof input.env === "object" && Object.keys(input.env).length ? { env: Object.fromEntries(Object.entries(input.env).map(([k, v]) => [k, String(v)])) } : {}),
    ...(strList(input.models).length ? { models: strList(input.models) } : preset?.models ? { models: preset.models } : {}),
    ...(strList(input.state_dirs).length ? { state_dirs: strList(input.state_dirs) } : preset?.state_dirs ? { state_dirs: preset.state_dirs } : {}),
    ...(preset?.install ? { install: preset.install } : input.install ? { install: String(input.install) } : {}),
    ...(preset?.docs ? { docs: preset.docs } : input.docs ? { docs: String(input.docs) } : {}),
  };
  writeStored(stored.some((p) => p.id === id) ? stored.map((p) => (p.id === id ? profile : p)) : [...stored, profile]);
  return { ...profile, builtin: !!preset };
}

/** Delete a profile of the person's own, or reset an edited preset. */
export function deleteCliProfile(id: string): boolean {
  const stored = loadStored();
  const next = stored.filter((p) => p.id !== id);
  if (next.length === stored.length) return false;
  writeStored(next);
  return true;
}

function strList(v: unknown): string[] {
  if (typeof v === "string") return v.split("\n").map((s) => s.trim()).filter(Boolean);
  return Array.isArray(v) ? v.map((s) => String(s)).filter((s) => s !== "") : [];
}

function parseMcp(v: unknown): CliMcpMode {
  const m = (v && typeof v === "object" ? v : { kind: v }) as { kind?: unknown; path?: unknown };
  switch (m.kind) {
    case "file": return { kind: "file" };
    case "opencode": return { kind: "opencode" };
    case "settings": {
      const p = String(m.path ?? "").trim();
      if (!p || path.isAbsolute(p) || p.split(/[\\/]/).includes("..")) throw new Error("The settings file is a path inside the project, e.g. .qwen/settings.json");
      return { kind: "settings", path: p };
    }
    default: return { kind: "none" };
  }
}

/** Fill the argument template. */
export function buildCliArgv(p: CliProfile, values: { prompt: string; model?: string; mcpFile?: string; cwd: string }): string[] {
  const tokens: Record<string, string> = { prompt: values.prompt, model: values.model ?? "", mcp_file: values.mcpFile ?? "", cwd: values.cwd };
  const fill = (list: string[]) => {
    const out: string[] = [];
    for (let i = 0; i < list.length; i++) {
      const a = list[i]!;
      const used = [...a.matchAll(/\{(prompt|model|mcp_file|cwd)\}/g)].map((m) => m[1]!);
      if (used.some((t) => !tokens[t])) {
        // "--flag {value}" with an empty value: drop the flag too
        if (a.startsWith("{") && out.length && out[out.length - 1]!.startsWith("-")) out.pop();
        continue;
      }
      out.push(a.replace(/\{(prompt|model|mcp_file|cwd)\}/g, (_, t: string) => tokens[t]!));
    }
    return out;
  };
  return [p.command, ...fill(p.args), ...(values.model && p.model_args ? fill(p.model_args) : [])];
}

/** Team-tools server entry, the shape every mcpServers-style config takes. */
export interface McpServerEntry { command: string; args: string[]; env?: Record<string, string> }

/**
 * Tell the CLI about the team-tools server. Returns the {mcp_file} path for "file" mode.
 * The per-agent file carries the agent's slot; project settings files are shared by every
 * agent of that CLI in the project, so the server finds its slot from its environment or
 * from its parent's pid instead (.multiagents/slots/<pid>.json).
 */
export function writeCliMcpConfig(p: CliProfile, projectDir: string, slotId: number, perAgent: McpServerEntry, shared: McpServerEntry): string | undefined {
  switch (p.mcp.kind) {
    case "file": {
      const dir = path.join(projectDir, ".multiagents", "mcp");
      fs.mkdirSync(dir, { recursive: true });
      const file = path.join(dir, `${p.id}-${slotId}.json`);
      fs.writeFileSync(file, JSON.stringify({ mcpServers: { "multiagents-peer": perAgent } }, null, 2));
      return file;
    }
    case "settings": {
      const file = path.join(projectDir, p.mcp.path);
      mergeJson(file, (cfg) => {
        const servers = (cfg.mcpServers && typeof cfg.mcpServers === "object" ? cfg.mcpServers : {}) as Record<string, unknown>;
        servers["multiagents-peer"] = shared;
        cfg.mcpServers = servers;
      });
      return undefined;
    }
    case "opencode": {
      mergeJson(path.join(projectDir, "opencode.json"), (cfg) => {
        const mcp = (cfg.mcp && typeof cfg.mcp === "object" ? cfg.mcp : {}) as Record<string, unknown>;
        mcp["multiagents-peer"] = { type: "local", command: [shared.command, ...shared.args], enabled: true, ...(shared.env ? { environment: shared.env } : {}) };
        cfg.mcp = mcp;
        if (!cfg.$schema) cfg.$schema = "https://opencode.ai/config.json";
      });
      return undefined;
    }
    default:
      return undefined;
  }
}

function mergeJson(file: string, edit: (cfg: Record<string, unknown>) => void): void {
  let cfg: Record<string, unknown> = {};
  try {
    const raw = JSON.parse(fs.readFileSync(file, "utf-8"));
    if (raw && typeof raw === "object" && !Array.isArray(raw)) cfg = raw;
  } catch { /* new file, or not JSON: start over rather than fail the launch */ }
  edit(cfg);
  fs.mkdirSync(path.dirname(file), { recursive: true });
  fs.writeFileSync(file, JSON.stringify(cfg, null, 2));
}
