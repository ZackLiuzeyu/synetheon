// ============================================================================
// Synetheon — git changes of a session's project (the Changes tab)
// ============================================================================
//   GET  /api/git/status?session_id=        changed files (project-relative)
//   GET  /api/git/diff?session_id=&path=    unified diff of one file vs HEAD
//   POST /api/git/discard {session_id, paths}   restore tracked files, delete new ones
//   POST /api/git/commit  {session_id, message, paths?}
//   POST /api/git/init    {session_id}
// The project may be a subfolder of a repository: only its own files are listed
// and touched. Paths go through resolveInRoot, so nothing outside the project.
// git runs without a shell (argument arrays), with a time limit.
// ============================================================================

import * as fs from "node:fs";
import * as path from "node:path";
import type { BrokerClient } from "../shared/broker-client.ts";
import { ApiError } from "./control.ts";
import { projectRoot } from "./files.ts";
import { realPathLoose } from "../orchestrator/confinement.ts";
import { GENERATED, workspaceOf, commitWorkspace, type Workspace } from "../orchestrator/workspace.ts";

const GIT_TIMEOUT_MS = 30_000;
/** The orchestrator's own bookkeeping in the project: never listed or committed */
const INTERNAL = ".multiagents";
const isInternal = (p: string) => p === INTERNAL || p.startsWith(INTERNAL + "/");
/** Files the launcher writes for the agents: hidden while untracked (the person's own copies stay visible) */
const isGenerated = (p: string) => GENERATED.some((g) => p === g || p.startsWith(g + "/"));
const DIFF_LIMIT = 400_000;

interface GitResult { code: number; out: string; err: string }

/** Run a command without a shell; a non-allowed exit code becomes an ApiError with its last lines. */
async function run(cmd: string[], cwd: string, allowCodes: number[] = [0], timeoutMs = GIT_TIMEOUT_MS): Promise<GitResult> {
  let proc;
  try {
    proc = Bun.spawn(cmd, {
      cwd,
      stdin: "ignore",
      stdout: "pipe",
      stderr: "pipe",
      // Never wait for a password prompt: credentials come from the helper / gh login, or the call fails
      env: { ...process.env, LC_ALL: "C", GIT_OPTIONAL_LOCKS: "0", GIT_TERMINAL_PROMPT: "0", GH_PROMPT_DISABLED: "1", GH_NO_UPDATE_NOTIFIER: "1" },
    });
  } catch {
    throw new ApiError(`${cmd[0]} is not installed`, 500);
  }
  let timedOut = false;
  const timer = setTimeout(() => { timedOut = true; try { proc.kill(); } catch { /* gone */ } }, timeoutMs);
  const [out, err, code] = await Promise.all([new Response(proc.stdout).text(), new Response(proc.stderr).text(), proc.exited]);
  clearTimeout(timer);
  if (timedOut) throw new ApiError(`${cmd[0]} ${cmd[1] ?? ""} took too long (over ${Math.round(timeoutMs / 1000)}s)`, 504);
  if (!allowCodes.includes(code)) throw new ApiError((err || out).trim().split("\n").slice(-3).join(" ") || `${cmd[0]} ${cmd[1] ?? ""} failed (${code})`, 422);
  return { code, out, err };
}

const git = (cwd: string, args: string[], allowCodes: number[] = [0], timeoutMs?: number) => run(["git", ...args], cwd, allowCodes, timeoutMs);

export interface ChangedFile {
  /** Project-relative, "/"-separated */
  path: string;
  /** Previous path of a rename */
  from?: string;
  /** added | modified | deleted | renamed | untracked | conflict | typechange */
  status: string;
  staged: boolean;
  additions: number | null;
  deletions: number | null;
  binary: boolean;
}

function statusName(x: string, y: string): string {
  if (x === "?" && y === "?") return "untracked";
  if (x === "U" || y === "U" || (x === "A" && y === "A") || (x === "D" && y === "D")) return "conflict";
  const c = x !== " " ? x : y;
  return { A: "added", M: "modified", D: "deleted", R: "renamed", C: "added", T: "typechange" }[c] ?? "modified";
}

async function repoInfo(root: string): Promise<{ top: string; hasHead: boolean } | null> {
  const r = await git(root, ["rev-parse", "--show-toplevel"], [0, 128]);
  if (r.code !== 0) return null;
  const top = fs.realpathSync(r.out.trim());
  const head = await git(root, ["rev-parse", "--verify", "-q", "HEAD"], [0, 1, 128]);
  return { top, hasHead: head.code === 0 };
}

/** Repository path → project-relative path (null when outside the project). */
function toProject(root: string, top: string, repoPath: string): string | null {
  const rel = path.relative(root, path.join(top, repoPath));
  if (rel.startsWith("..") || path.isAbsolute(rel)) return null;
  return rel.split(path.sep).join("/");
}

export async function gitStatus(root: string) {
  const info = await repoInfo(root);
  if (!info) return { repo: false as const };
  const branch = (await git(root, ["branch", "--show-current"], [0, 128])).out.trim() || null;
  const st = await git(root, ["status", "--porcelain=v1", "-z", "--untracked-files=all", "--", "."]);
  const files = new Map<string, ChangedFile>();
  const parts = st.out.split("\0");
  for (let i = 0; i < parts.length; i++) {
    const entry = parts[i]!;
    if (entry.length < 4) continue;
    const x = entry[0]!, y = entry[1]!;
    const p = toProject(root, info.top, entry.slice(3));
    let from: string | undefined;
    if (x === "R" || x === "C") from = toProject(root, info.top, parts[++i] ?? "") ?? undefined;
    if (!p || isInternal(p) || (x === "?" && isGenerated(p))) continue;
    files.set(p, { path: p, ...(from ? { from } : {}), status: statusName(x, y), staged: x !== " " && x !== "?", additions: null, deletions: null, binary: false });
  }
  // Line counts: tracked files against HEAD (or the index in a repo without commits)
  const numstat = await git(root, info.hasHead ? ["diff", "HEAD", "--numstat", "-z", "--", "."] : ["diff", "--cached", "--numstat", "-z", "--", "."], [0]);
  const ns = numstat.out.split("\0");
  for (let i = 0; i < ns.length; i++) {
    const m = /^(-|\d+)\t(-|\d+)\t(.*)$/s.exec(ns[i]!);
    if (!m) continue;
    let repoPath = m[3]!;
    if (repoPath === "") { i += 2; repoPath = ns[i] ?? ""; } // rename: "<a>\t<d>\t\0from\0to"
    const p = toProject(root, info.top, repoPath);
    const f = p ? files.get(p) : undefined;
    if (!f) continue;
    f.binary = m[1] === "-";
    f.additions = f.binary ? null : Number(m[1]);
    f.deletions = f.binary ? null : Number(m[2]);
  }
  // New files: count their lines (small text files only)
  for (const f of files.values()) {
    if (f.status !== "untracked" || f.additions !== null) continue;
    try {
      const abs = path.join(root, f.path);
      const st2 = fs.statSync(abs);
      if (st2.size > 2_000_000) continue;
      const buf = fs.readFileSync(abs);
      if (buf.includes(0)) { f.binary = true; continue; }
      const text = buf.toString("utf8");
      f.additions = text ? text.split("\n").length - (text.endsWith("\n") ? 1 : 0) : 0;
      f.deletions = 0;
    } catch { /* vanished */ }
  }
  const list = [...files.values()].sort((a, b) => a.path.localeCompare(b.path));
  return { repo: true as const, branch, hasCommits: info.hasHead, root, files: list };
}

function relInside(root: string, rel: unknown): string {
  if (typeof rel !== "string" || !rel.trim()) throw new ApiError("path is required");
  const abs = path.resolve(root, rel);
  if (abs !== root && !abs.startsWith(root + path.sep)) throw new ApiError("Path is outside the project directory", 403);
  // Symlinks resolved through the deepest part that exists (a deleted file has no real path)
  const real = realPathLoose(abs);
  if (real !== root && !real.startsWith(root + path.sep)) throw new ApiError("Path is outside the project directory", 403);
  return path.relative(root, abs).split(path.sep).join("/");
}

export async function gitDiff(root: string, rel: string) {
  const info = await repoInfo(root);
  if (!info) throw new ApiError("The project is not a git repository");
  const p = relInside(root, rel);
  const tracked = (await git(root, ["ls-files", "--error-unmatch", "--", p], [0, 1])).code === 0;
  let diff: string;
  if (tracked) {
    diff = (await git(root, info.hasHead ? ["diff", "HEAD", "--", p] : ["diff", "--cached", "--", p])).out;
  } else if (fs.existsSync(path.join(root, p))) {
    diff = (await git(root, ["diff", "--no-index", "--", "/dev/null", p], [0, 1])).out;
  } else {
    diff = "";
  }
  const binary = /^Binary files /m.test(diff);
  const truncated = diff.length > DIFF_LIMIT;
  return { path: p, diff: truncated ? diff.slice(0, DIFF_LIMIT) : diff, truncated, binary };
}

async function gitDiscard(root: string, paths: unknown): Promise<{ message: string }> {
  if (!Array.isArray(paths) || paths.length === 0) throw new ApiError("paths is required");
  const info = await repoInfo(root);
  if (!info) throw new ApiError("The project is not a git repository");
  const rels = paths.map((p) => relInside(root, p));
  let restored = 0, removed = 0;
  for (const p of rels) {
    const inHead = info.hasHead && (await git(root, ["cat-file", "-e", `HEAD:./${p}`], [0, 1, 128])).code === 0;
    if (inHead) {
      await git(root, ["restore", "--source=HEAD", "--staged", "--worktree", "--", p]);
      restored++;
    } else {
      // New file (untracked or only staged): unstage, then delete it
      await git(root, ["rm", "--cached", "-q", "--ignore-unmatch", "--", p], [0]);
      const abs = path.join(root, p);
      if (fs.existsSync(abs) && fs.statSync(abs).isFile()) { fs.rmSync(abs); removed++; }
    }
  }
  return { message: `Discarded changes: ${restored} restored, ${removed} new file(s) deleted` };
}

async function gitCommit(root: string, message: unknown, paths: unknown): Promise<{ message: string; commit: string }> {
  if (typeof message !== "string" || !message.trim()) throw new ApiError("A commit message is required");
  const info = await repoInfo(root);
  if (!info) throw new ApiError("The project is not a git repository");
  const picked = Array.isArray(paths) && paths.length ? paths.map((p) => relInside(root, p)).filter((p) => !isInternal(p)) : ["."];
  if (!picked.length) throw new ApiError("Nothing to commit");
  const untrackedGenerated = (await git(root, ["ls-files", "--others", "--exclude-standard", "--", ...GENERATED], [0])).out.split("\n").filter(Boolean);
  const rels = [...picked, `:(exclude)${INTERNAL}`, ...untrackedGenerated.map((p) => `:(exclude)${p}`)];
  await git(root, ["add", "-A", "--", ...rels]);
  const staged = await git(root, ["diff", "--cached", "--quiet", "--", ...rels], [0, 1]);
  if (staged.code === 0) throw new ApiError("Nothing to commit");
  await git(root, ["commit", "-q", "-m", message.trim(), "--", ...rels]);
  const sha = (await git(root, ["rev-parse", "--short", "HEAD"])).out.trim();
  return { message: `Committed ${sha}`, commit: sha };
}

async function gitInit(root: string): Promise<{ message: string }> {
  if (await repoInfo(root)) throw new ApiError("The project is already a git repository");
  await git(root, ["init", "-q"]);
  return { message: "Initialized a git repository in the project" };
}

// --- Branches, remotes, pull requests ---

const NET_TIMEOUT_MS = 120_000;

/** The gh CLI (MULTIAGENTS_GH_COMMAND overrides it, for tests). */
function ghCommand(): string[] | null {
  const override = process.env.MULTIAGENTS_GH_COMMAND?.trim();
  if (override) return override.split(/\s+/);
  return Bun.which("gh") ? ["gh"] : null;
}

export interface BranchInfo { name: string; current: boolean; upstream: string | null; ahead: number; behind: number }

/** Branches, the current one's upstream state, remotes and the default base for a PR. */
export async function gitBranches(root: string) {
  const info = await repoInfo(root);
  if (!info) return { repo: false as const };
  const current = (await git(root, ["branch", "--show-current"])).out.trim() || null;
  const refs = (await git(root, ["for-each-ref", "refs/heads", "--format=%(refname:short)%00%(upstream:short)%00%(upstream:track,nobracket)"])).out;
  const branches: BranchInfo[] = refs.split("\n").filter(Boolean).map((l) => {
    const [name, upstream, track] = l.split("\0");
    const ahead = /ahead (\d+)/.exec(track ?? "")?.[1];
    const behind = /behind (\d+)/.exec(track ?? "")?.[1];
    return { name: name!, current: name === current, upstream: upstream || null, ahead: Number(ahead ?? 0), behind: Number(behind ?? 0) };
  });
  const remotes = [...new Set((await git(root, ["remote"])).out.split("\n").filter(Boolean))];
  const remote = remotes.includes("origin") ? "origin" : remotes[0] ?? null;
  // Default PR base: the remote's HEAD branch, else main/master
  let base: string | null = null;
  if (remote) {
    const head = await git(root, ["symbolic-ref", "-q", "--short", `refs/remotes/${remote}/HEAD`], [0, 1, 128]);
    if (head.code === 0) base = head.out.trim().replace(`${remote}/`, "");
  }
  base ??= branches.some((b) => b.name === "main") ? "main" : branches.some((b) => b.name === "master") ? "master" : null;
  return { repo: true as const, current, branches, remote, remotes, base, gh: ghCommand() !== null };
}

async function remoteOf(root: string): Promise<string> {
  const remotes = (await git(root, ["remote"])).out.split("\n").filter(Boolean);
  if (!remotes.length) throw new ApiError("The repository has no remote to push to (add one with git remote add origin <url>)");
  return remotes.includes("origin") ? "origin" : remotes[0]!;
}

async function currentBranch(root: string): Promise<string> {
  const b = (await git(root, ["branch", "--show-current"])).out.trim();
  if (!b) throw new ApiError("Not on a branch (detached HEAD)");
  return b;
}

async function validBranchName(root: string, name: unknown): Promise<string> {
  if (typeof name !== "string" || !name.trim()) throw new ApiError("A branch name is required");
  const r = await git(root, ["check-ref-format", "--branch", name.trim()], [0, 1, 128]);
  if (r.code !== 0) throw new ApiError(`"${name}" is not a valid branch name`);
  return r.out.trim();
}

/** Push the current branch (setting its upstream the first time). */
async function gitPush(root: string): Promise<{ message: string; branch: string; remote: string }> {
  const branch = await currentBranch(root);
  const remote = await remoteOf(root);
  const upstream = await git(root, ["rev-parse", "--abbrev-ref", "--symbolic-full-name", "@{u}"], [0, 128]);
  await git(root, upstream.code === 0 ? ["push", "-q"] : ["push", "-q", "-u", remote, branch], [0], NET_TIMEOUT_MS);
  return { message: `Pushed ${branch} to ${remote}`, branch, remote };
}

async function gitPull(root: string): Promise<{ message: string }> {
  const r = await git(root, ["pull", "--ff-only", "-q"], [0], NET_TIMEOUT_MS);
  return { message: r.err.includes("up to date") || r.out.includes("up to date") ? "Already up to date" : "Pulled the latest changes" };
}

async function gitCreateBranch(root: string, name: unknown): Promise<{ message: string }> {
  const b = await validBranchName(root, name);
  await git(root, ["switch", "-q", "-c", b]);
  return { message: `Created and switched to ${b}` };
}

async function gitSwitch(root: string, name: unknown): Promise<{ message: string }> {
  const b = await validBranchName(root, name);
  await git(root, ["switch", "-q", b]);
  return { message: `Switched to ${b}` };
}

/** The open PR of the current branch, if any (needs gh). */
export async function gitPrStatus(root: string) {
  const gh = ghCommand();
  if (!gh) return { gh: false, pr: null };
  const r = await run([...gh, "pr", "view", "--json", "number,url,state,title,isDraft"], root, [0, 1], 20_000).catch(() => null);
  if (!r || r.code !== 0) return { gh: true, pr: null };
  try { return { gh: true, pr: JSON.parse(r.out) }; } catch { return { gh: true, pr: null }; }
}

/**
 * Push and open a pull request with gh. In a workspace the agent's uncommitted
 * work is first committed to its branch.
 */
async function gitCreatePr(root: string, body: Record<string, unknown>, ws: Workspace | null, agentName: string | null) {
  const gh = ghCommand();
  if (!gh) throw new ApiError("Creating a pull request needs the GitHub CLI: install gh and run gh auth login");
  const title = typeof body.title === "string" ? body.title.trim() : "";
  if (!title) throw new ApiError("A title is required");
  const text = typeof body.body === "string" ? body.body : "";
  if (ws) commitWorkspace(ws, title);
  const head = await currentBranch(root);
  const base = typeof body.base === "string" && body.base.trim() ? await validBranchName(root, body.base) : null;
  if (base === head) throw new ApiError(`The branch ${head} cannot be merged into itself: pick another base or create a branch first`);
  await gitPush(root);
  const args = [...gh, "pr", "create", "--title", title, "--body", text || (agentName ? `Work of ${agentName}, made with Synetheon.` : "Made with Synetheon."), "--head", head];
  if (base) args.push("--base", base);
  if (body.draft === true) args.push("--draft");
  const r = await run(args, root, [0], NET_TIMEOUT_MS);
  const url = r.out.trim().split("\n").reverse().find((l) => /^https?:\/\//.test(l.trim()))?.trim() ?? null;
  return { message: url ? `Pull request created: ${url}` : "Pull request created", url, head, base };
}

/** The session's project folder, or with a slot id the agent's own workspace. */
export async function rootFor(broker: BrokerClient, sessionId: string | null, slotId: unknown): Promise<string> {
  const project = await projectRoot(broker, sessionId);
  if (slotId === null || slotId === undefined || slotId === "") return project;
  const id = Number(slotId);
  const slot = Number.isInteger(id) ? await broker.getSlot(id).catch(() => null) : null;
  if (!slot || slot.session_id !== sessionId) throw new ApiError(`Agent slot ${String(slotId)} is not part of session "${sessionId}"`, 404);
  const ws = workspaceOf(slot);
  if (!ws || !fs.existsSync(ws.path)) throw new ApiError(`${slot.display_name ?? `Slot ${id}`} has no workspace`, 404);
  return fs.realpathSync(ws.path);
}

/** Dispatch /api/git/<op>. */
export async function handleGit(broker: BrokerClient, op: string, req: Request, url: URL): Promise<Response> {
  const ok = (result: unknown) => Response.json({ ok: true, result });
  if (req.method === "GET") {
    const root = await rootFor(broker, url.searchParams.get("session_id"), url.searchParams.get("slot_id"));
    if (op === "status") return ok(await gitStatus(root));
    if (op === "diff") return ok(await gitDiff(root, url.searchParams.get("path") ?? ""));
    if (op === "branches") return ok(await gitBranches(root));
    if (op === "pr") return ok(await gitPrStatus(root));
    throw new ApiError(`Unknown git query "${op}"`, 404);
  }
  let body: Record<string, unknown>;
  try { body = (await req.json()) as Record<string, unknown>; } catch { throw new ApiError("Body must be JSON"); }
  const root = await rootFor(broker, typeof body.session_id === "string" ? body.session_id : null, body.slot_id);
  switch (op) {
    case "discard": return ok(await gitDiscard(root, body.paths));
    case "commit": return ok(await gitCommit(root, body.message, body.paths));
    case "init": return ok(await gitInit(root));
    case "push": return ok(await gitPush(root));
    case "pull": return ok(await gitPull(root));
    case "branch":
      if (body.slot_id !== undefined && body.slot_id !== null) throw new ApiError("An agent's workspace stays on its own branch");
      return ok(await gitCreateBranch(root, body.name));
    case "switch":
      if (body.slot_id !== undefined && body.slot_id !== null) throw new ApiError("An agent's workspace stays on its own branch");
      return ok(await gitSwitch(root, body.branch));
    case "pr": {
      const slot = body.slot_id !== undefined && body.slot_id !== null ? await broker.getSlot(Number(body.slot_id)).catch(() => null) : null;
      return ok(await gitCreatePr(root, body, workspaceOf(slot), slot?.display_name ?? null));
    }
    default: throw new ApiError(`Unknown git action "${op}"`, 404);
  }
}
