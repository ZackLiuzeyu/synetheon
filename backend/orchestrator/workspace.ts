// ============================================================================
// Synetheon — isolated workspaces (git worktrees), one per agent on request
// ============================================================================
// An isolated agent works in its own checkout of the project's repository, on
// its own branch, so agents working in parallel cannot overwrite each other:
//
//   ~/.multiagents/worktrees/<session>/<slot>-<name>/   branch synetheon/<session>/<slot>-<name>
//
// The checkout starts from the repository's HEAD (uncommitted changes in the
// main folder are not in it). Agents do not commit; a person reviews their
// changes (Changes tab, per workspace) and merges them into the main folder,
// where they arrive as uncommitted changes to look over and commit.
// The workspace is recorded in the slot snapshot (`workspace`), so a respawned
// agent returns to it.
// ============================================================================

import * as fs from "node:fs";
import * as os from "node:os";
import * as path from "node:path";
import type { Slot } from "../shared/types.ts";
import { safeJsonParse } from "../shared/utils.ts";
import { installedSkillPaths } from "../shared/skills.ts";

export interface Workspace {
  /** The agent's working directory: the project's place inside the checkout */
  path: string;
  /** The checkout (worktree root) */
  root: string;
  branch: string;
  /** Commit the branch started from */
  base: string;
  /** The main repository's top level */
  repo: string;
  created_at: number;
}

/** Files the orchestrator writes into an agent's folder; never part of the work */
export const GENERATED = [".multiagents", ".mcp.json", ".agents/mcp_config.json", ...installedSkillPaths()];

export function workspaceOf(slot: Pick<Slot, "context_snapshot"> | null | undefined): Workspace | null {
  const ws = safeJsonParse<Record<string, unknown>>(slot?.context_snapshot ?? "{}", {}).workspace as Workspace | undefined;
  return ws && typeof ws.path === "string" && typeof ws.root === "string" ? ws : null;
}

/** The directory an agent works in: its workspace while it exists, else the project. */
export function agentDir(slot: Pick<Slot, "context_snapshot"> | null | undefined, projectDir: string): string {
  const ws = workspaceOf(slot);
  return ws && fs.existsSync(ws.path) ? ws.path : projectDir;
}

function git(cwd: string, args: string[], allow: number[] = [0]): { code: number; out: string; err: string } {
  const r = Bun.spawnSync(["git", ...args], { cwd, env: { ...process.env, LC_ALL: "C", GIT_TERMINAL_PROMPT: "0" } });
  const res = { code: r.exitCode, out: r.stdout.toString(), err: r.stderr.toString() };
  if (!allow.includes(res.code)) throw new Error((res.err || res.out).trim().split("\n").slice(-2).join(" ") || `git ${args[0]} failed`);
  return res;
}

function slug(s: string): string {
  return s.toLowerCase().normalize("NFKD").replace(/[^a-z0-9]+/g, "-").replace(/^-|-$/g, "").slice(0, 40) || "agent";
}

export function worktreesHome(): string {
  return path.join(process.env.MULTIAGENTS_WORKTREES ?? path.join(os.homedir(), ".multiagents", "worktrees"));
}

/** Create the checkout for a slot. The project must be in a git repository with at least one commit. */
export function createWorkspace(projectDir: string, sessionId: string, slotId: number, name: string): Workspace {
  const top = (() => {
    const r = git(projectDir, ["rev-parse", "--show-toplevel"], [0, 128]);
    if (r.code !== 0) throw new Error("An isolated workspace needs the project to be a git repository (Changes tab → Initialize git, then commit once)");
    return fs.realpathSync(r.out.trim());
  })();
  const head = git(top, ["rev-parse", "--verify", "-q", "HEAD"], [0, 1, 128]);
  if (head.code !== 0) throw new Error("An isolated workspace starts from the last commit, and the repository has none yet: commit once first");
  const base = head.out.trim();
  const sub = path.relative(top, fs.realpathSync(projectDir));
  const tag = `${slotId}-${slug(name)}`;
  const root = path.join(worktreesHome(), slug(sessionId), tag);
  const branch = `synetheon/${slug(sessionId)}/${tag}`;
  fs.mkdirSync(path.dirname(root), { recursive: true });
  if (fs.existsSync(root)) git(top, ["worktree", "remove", "--force", root], [0, 128]);
  git(top, ["worktree", "prune"], [0]);
  // A branch left from an earlier workspace of this slot is replaced
  git(top, ["branch", "-D", branch], [0, 1]);
  git(top, ["worktree", "add", "-q", "-b", branch, root, base]);
  return { path: path.join(root, sub), root, branch, base, repo: top, created_at: Date.now() };
}

/** Commit the workspace's changes to its branch (by the person, on merge). Returns whether there was anything. */
export function commitWorkspace(ws: Workspace, message: string): boolean {
  const pathspec = [".", ...GENERATED.map((g) => `:(exclude)${g}`)];
  git(ws.path, ["add", "-A", "--", ...pathspec]);
  if (git(ws.path, ["diff", "--cached", "--quiet"], [0, 1]).code === 0) return false;
  git(ws.path, ["-c", "user.name=Synetheon", "-c", "user.email=synetheon@localhost", "commit", "-q", "--no-verify", "-m", message]);
  return true;
}

export interface MergeResult {
  /** The workspace with its new base (save it to the slot) */
  workspace: Workspace;
  /** Files that arrived in the main folder */
  files: string[];
  /** Files with conflicts to resolve by hand */
  conflicts: string[];
  message: string;
}

/**
 * Bring a workspace's work into the main folder as uncommitted changes
 * (squash merge, nothing is committed there). Refuses when the main folder has
 * uncommitted changes to the same files, so nobody's edits are overwritten.
 */
export function mergeWorkspace(ws: Workspace, agentName: string): MergeResult {
  if (!fs.existsSync(ws.root)) throw new Error("The workspace no longer exists");
  commitWorkspace(ws, `Work of ${agentName} (Synetheon workspace)`);
  const changed = git(ws.repo, ["diff", "--name-only", `${ws.base}..${ws.branch}`]).out.split("\n").filter(Boolean);
  if (!changed.length) return { workspace: ws, files: [], conflicts: [], message: "Nothing to merge: the workspace has no changes" };
  const dirty = git(ws.repo, ["status", "--porcelain=v1", "--", ...changed]).out.split("\n").filter(Boolean);
  if (dirty.length) {
    throw new Error(`The main folder has uncommitted changes to ${dirty.length} of the same file(s) (${dirty.slice(0, 3).map((l) => l.slice(3)).join(", ")}…). Commit or discard them first.`);
  }
  const r = git(ws.repo, ["merge", "--squash", "--no-commit", ws.branch], [0, 1]);
  const conflicts = git(ws.repo, ["diff", "--name-only", "--diff-filter=U"]).out.split("\n").filter(Boolean);
  // Unstage: the changes wait in the main folder like any other edit
  if (!conflicts.length) git(ws.repo, ["reset", "-q"], [0]);
  // The workspace continues from here: the next merge only brings what came after
  const tip = git(ws.repo, ["rev-parse", ws.branch]).out.trim();
  return {
    workspace: { ...ws, base: tip },
    files: changed,
    conflicts,
    message: conflicts.length
      ? `Merged with ${conflicts.length} conflict(s) to resolve: ${conflicts.slice(0, 3).join(", ")}`
      : r.code === 0 ? `Merged ${changed.length} file(s) into the main folder as uncommitted changes` : "Merge finished",
  };
}

/** Delete the checkout and its branch. */
export function removeWorkspace(ws: Workspace): void {
  if (fs.existsSync(ws.repo)) {
    git(ws.repo, ["worktree", "remove", "--force", ws.root], [0, 128]);
    git(ws.repo, ["worktree", "prune"], [0]);
    git(ws.repo, ["branch", "-D", ws.branch], [0, 1]);
  }
  fs.rmSync(ws.root, { recursive: true, force: true });
}

/** What an isolated agent is told about its workspace. */
export function workspaceBriefing(ws: Workspace): string {
  return [
    "YOUR WORKSPACE:",
    `You work in your own copy of the project (a git worktree) at ${ws.path}, on branch ${ws.branch}.`,
    "Teammates work in their own copies and do not see your file changes until the person merges them; describe what you changed in your messages.",
    "Do not commit, push, switch branches or touch the main project folder. Leave your changes uncommitted: the person reviews and merges them.",
  ].join("\n");
}
