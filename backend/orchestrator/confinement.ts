// ============================================================================
// multiagents — project confinement
// ============================================================================
// With confinement on (session config `confine`, on unless set to false) an
// agent works inside its session's project directory, and stepping outside it
// needs a person's approval:
//
//   Claude   file tools: paths outside the project go to the approval queue,
//            whatever the approval mode; inside it "Fully autonomous" still
//            never asks. Shell commands run in Claude's own sandbox (writes
//            limited to the project); a command that asks to leave the
//            sandbox (dangerouslyDisableSandbox) goes to the approval queue.
//   Codex    workspace-write sandbox (as before) with approvals "on-request"
//            instead of "never", so escalations go to the approval queue.
//   API      file tools outside the project ask instead of failing; Bash runs
//            under the macOS sandbox below.
//   Gemini   the CLI has no approval channel: the whole process runs under the
//            macOS sandbox below, so writes outside the project fail.
//
// The macOS sandbox (Seatbelt, sandbox-exec) allows everything except writes
// to the home folder and external volumes outside the project and the CLIs' own
// state (~/.claude, ~/.codex, ~/.gemini, ~/.npm, ~/.multiagents, caches…).
// Symlinks cannot escape it: the kernel checks the resolved path.
// ============================================================================

import * as fs from "node:fs";
import * as os from "node:os";
import * as path from "node:path";
import type { ApprovalMode, Session } from "../shared/types.ts";
import { safeJsonParse } from "../shared/utils.ts";

/** Confinement is on unless the session config turns it off. */
export function confineEnabled(session: Pick<Session, "config"> | null | undefined): boolean {
  if (process.env.MULTIAGENTS_NO_CONFINE === "1") return false;
  if (!session) return true;
  return safeJsonParse<Record<string, unknown>>(session.config, {}).confine !== false;
}

/** The real path of `p`, resolving symlinks through the deepest ancestor that exists. */
export function realPathLoose(p: string): string {
  let cur = path.resolve(p);
  const rest: string[] = [];
  while (true) {
    try {
      return path.join(fs.realpathSync(cur), ...rest);
    } catch {
      const parent = path.dirname(cur);
      if (parent === cur) return path.resolve(p);
      rest.unshift(path.basename(cur));
      cur = parent;
    }
  }
}

function expandHome(p: string): string {
  return p === "~" ? os.homedir() : p.startsWith("~/") ? path.join(os.homedir(), p.slice(2)) : p;
}

/** Whether `p` (absolute, or relative to the project) lies inside the project directory. */
export function isInsideProject(projectDir: string, p: string): boolean {
  const root = realPathLoose(projectDir);
  const real = realPathLoose(path.resolve(projectDir, expandHome(p)));
  return real === root || real.startsWith(root + path.sep);
}

/** Path-like inputs of the file tools (Claude's names; the API agent uses the same ones). */
const PATH_FIELDS: Record<string, string[]> = {
  Read: ["file_path"],
  Write: ["file_path"],
  Edit: ["file_path"],
  MultiEdit: ["file_path"],
  NotebookEdit: ["notebook_path"],
  NotebookRead: ["notebook_path"],
  LS: ["path"],
  Glob: ["path"],
  Grep: ["path"],
};

/** Marker returned for a shell command that asks to run outside the sandbox. */
export const UNSANDBOXED_SHELL = "(shell command outside the sandbox)";

/**
 * What a tool call would touch outside the project: file paths, or the
 * unsandboxed-shell marker. Empty when the call stays inside.
 */
export function outsideTargets(tool: string, input: Record<string, unknown>, projectDir: string): string[] {
  if (tool === "Bash" && input.dangerouslyDisableSandbox === true) return [UNSANDBOXED_SHELL];
  const fields = PATH_FIELDS[tool];
  if (!fields) return [];
  const out: string[] = [];
  for (const f of fields) {
    const v = input[f];
    if (typeof v === "string" && v.trim() && !isInsideProject(projectDir, v.trim())) out.push(realPathLoose(path.resolve(projectDir, expandHome(v.trim()))));
  }
  return out;
}

/** Key for "always allow" of an outside target: its directory (a file) or the marker. */
export function outsideApprovalKey(target: string): string {
  return target === UNSANDBOXED_SHELL ? `outside:${target}` : `outside:${path.dirname(target)}`;
}

/**
 * Claude permission mode for an approval mode. Under confinement "Fully
 * autonomous" runs in "default", so Claude asks the host for every edit and the
 * host allows the ones inside the project without bothering anyone.
 */
export function claudeModeFor(mode: ApprovalMode, confine: boolean): "bypassPermissions" | "acceptEdits" | "default" | "auto" {
  switch (mode) {
    case "bypass": return confine ? "default" : "bypassPermissions";
    case "auto": return "auto";
    case "accept_edits": return "acceptEdits";
    default: return "default";
  }
}

/** Codex approval policy for an approval mode: escalations ask under confinement. */
export function codexPolicyFor(mode: ApprovalMode, confine: boolean): string {
  switch (mode) {
    case "bypass": return confine ? "on-request" : "never";
    case "auto": return "on-request";
    default: return "untrusted";
  }
}

/** Claude's own sandbox for shell commands (passed with --settings). */
export function claudeSandboxSettings(): string {
  return JSON.stringify({
    sandbox: {
      enabled: true,
      // Sandboxed commands need no approval; a command that must leave the sandbox asks
      autoAllowBashIfSandboxed: true,
      allowUnsandboxedCommands: true,
    },
  });
}

function sbString(s: string): string {
  return `"${s.replace(/\\/g, "\\\\").replace(/"/g, '\\"')}"`;
}

/**
 * Where the CLIs keep their own state: they must write there to run. Kept to an
 * explicit list — a blanket "~/.*" would let an agent edit ~/.zshrc or
 * ~/.ssh/authorized_keys and so escape on the next shell or login.
 */
const TOOL_STATE_DIRS = [
  ".claude", ".codex", ".gemini", ".antigravity", ".multiagents",
  ".npm", ".bun", ".cache", ".local/state", ".local/share/multiagents",
  "Library/Caches", "Library/Logs",
];
/** Files directly in the home folder (Claude keeps ~/.claude.json and rotates backups next to it). */
const TOOL_STATE_FILES = /^\.claude\.json(\..*)?$/;

/** Seatbelt profile: everything allowed except writes to the home folder and external volumes outside the project and tool state. */
export function seatbeltProfile(projectDir: string, extraStateDirs: string[] = []): string {
  const home = realPathLoose(os.homedir());
  const project = realPathLoose(projectDir);
  const esc = (x: string) => x.replace(/[.*+?^${}()|[\]\\/]/g, "\\$&");
  return [
    "(version 1)",
    "(allow default)",
    `(deny file-write* (subpath ${sbString(home)}) (subpath "/Volumes"))`,
    "(allow file-write*",
    `  (subpath ${sbString(project)})`,
    ...[...TOOL_STATE_DIRS, ...extraStateDirs.filter(safeStateDir)].map((d) => `  (subpath ${sbString(path.join(home, d))})`),
    `  (regex #"^${esc(home)}/${TOOL_STATE_FILES.source.slice(1, -1)}$"))`,
  ].join("\n");
}

const SANDBOX_EXEC = "/usr/bin/sandbox-exec";

/** Prefix a command with the Seatbelt sandbox (macOS); elsewhere the command is returned as is. */
export function confineCommand(cmd: string[], projectDir: string, extraStateDirs: string[] = []): string[] {
  if (process.platform !== "darwin" || !fs.existsSync(SANDBOX_EXEC)) return cmd;
  return [SANDBOX_EXEC, "-p", seatbeltProfile(projectDir, extraStateDirs), ...cmd];
}

/**
 * A home-relative folder an agent CLI may write its own state to (CLI profiles' state_dirs).
 * Never the home folder itself, nothing that runs at login or holds credentials of other tools.
 */
export function safeStateDir(d: string): boolean {
  const n = path.normalize(d).replace(/\\/g, "/").replace(/\/+$/, "");
  if (!n || n === "." || path.isAbsolute(n) || n.split("/").includes("..")) return false;
  const top = n.split("/")[0]!;
  if ([".ssh", ".gnupg", ".aws", ".kube", ".docker", ".config", ".local", "Library", "Desktop", "Documents", "Downloads"].includes(top) && n === top) return false;
  if (/^(\.ssh|\.gnupg|\.aws|\.kube|Library\/(LaunchAgents|Keychains)|\.config\/(autostart|systemd|fish|git|gh))(\/|$)/.test(n)) return false;
  if (/^\.(zsh|bash|profile|zprofile|zlogin|zshenv|bash_profile|bashrc|inputrc|gitconfig)/.test(top)) return false;
  return true;
}
