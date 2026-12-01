import { test, expect, beforeEach, afterEach } from "bun:test";
import * as fs from "node:fs";
import * as os from "node:os";
import * as path from "node:path";
import { createWorkspace, mergeWorkspace, removeWorkspace, agentDir, workspaceBriefing, type Workspace } from "../orchestrator/workspace.ts";
import { handleGit } from "../dashboard/git.ts";

let tmp: string, repo: string, project: string;
const sh = (cwd: string, ...args: string[]) => {
  const r = Bun.spawnSync(["git", ...args], { cwd });
  if (r.exitCode !== 0) throw new Error(r.stderr.toString());
  return r.stdout.toString();
};

beforeEach(() => {
  Object.assign(process.env, { GIT_AUTHOR_NAME: "t", GIT_AUTHOR_EMAIL: "t@t", GIT_COMMITTER_NAME: "t", GIT_COMMITTER_EMAIL: "t@t" });
  tmp = fs.realpathSync(fs.mkdtempSync(path.join(os.tmpdir(), "synetheon-ws-")));
  process.env.MULTIAGENTS_WORKTREES = path.join(tmp, "worktrees");
  repo = path.join(tmp, "repo");
  project = path.join(repo, "paper");
  fs.mkdirSync(project, { recursive: true });
  fs.writeFileSync(path.join(project, "intro.md"), "a\nb\n");
  fs.writeFileSync(path.join(project, "methods.md"), "m\n");
  sh(repo, "init", "-q", "-b", "main");
  sh(repo, "add", "-A");
  sh(repo, "commit", "-q", "-m", "init");
});

afterEach(() => {
  delete process.env.MULTIAGENTS_WORKTREES;
  fs.rmSync(tmp, { recursive: true, force: true });
});

test("a workspace is a checkout on its own branch, at the project's place inside it", () => {
  const ws = createWorkspace(project, "My Session", 7, "Claude Writer");
  expect(ws.branch).toBe("synetheon/my-session/7-claude-writer");
  expect(ws.path).toBe(path.join(ws.root, "paper"));
  expect(fs.readFileSync(path.join(ws.path, "intro.md"), "utf8")).toBe("a\nb\n");
  expect(sh(repo, "worktree", "list")).toContain(ws.root);
  expect(agentDir({ context_snapshot: JSON.stringify({ workspace: ws }) }, project)).toBe(ws.path);
  expect(agentDir({ context_snapshot: "{}" }, project)).toBe(project);
  expect(workspaceBriefing(ws)).toContain("Do not commit");
});

test("needs a repository with a commit", () => {
  const plain = path.join(tmp, "plain");
  fs.mkdirSync(plain);
  expect(() => createWorkspace(plain, "s", 1, "a")).toThrow(/git repository/);
  sh(plain, "init", "-q");
  expect(() => createWorkspace(plain, "s", 1, "a")).toThrow(/commit once/);
});

test("the workspace's changes are listed on their own and merge into the main folder uncommitted", async () => {
  let ws: Workspace = createWorkspace(project, "s", 3, "Codex");
  fs.writeFileSync(path.join(ws.path, "intro.md"), "a\nB\nc\n");
  fs.writeFileSync(path.join(ws.path, "results.md"), "r\n");
  // orchestrator files in the workspace stay out of it
  fs.mkdirSync(path.join(ws.path, ".multiagents"));
  fs.writeFileSync(path.join(ws.path, ".multiagents", "session.json"), "{}");
  fs.writeFileSync(path.join(ws.path, ".mcp.json"), "{}");

  const broker = {
    getSession: async () => ({ id: "s", project_dir: project }),
    getSlot: async () => ({ id: 3, session_id: "s", display_name: "Codex", context_snapshot: JSON.stringify({ workspace: ws }) }),
  } as any;
  const url = new URL("http://x/api/git/status?session_id=s&slot_id=3");
  const listed = ((await (await handleGit(broker, "status", new Request(url.toString()), url)).json()) as any).result.files.map((f: any) => f.path);
  expect(listed).toEqual(["intro.md", "results.md"]);
  // the main folder is untouched so far
  expect(sh(repo, "status", "--porcelain")).toBe("");

  const r = mergeWorkspace(ws, "Codex");
  expect(r.conflicts).toEqual([]);
  expect(r.files.sort()).toEqual(["paper/intro.md", "paper/results.md"]);
  expect(fs.readFileSync(path.join(project, "intro.md"), "utf8")).toBe("a\nB\nc\n");
  expect(fs.existsSync(path.join(project, ".mcp.json"))).toBe(false);
  // uncommitted in the main folder, nothing staged, no new commit there
  expect(sh(repo, "log", "--oneline").trim().split("\n")).toHaveLength(1);
  expect(sh(repo, "diff", "--cached", "--name-only")).toBe("");
  ws = r.workspace;

  // A second merge brings only what came after
  expect(mergeWorkspace(ws, "Codex").files).toEqual([]);
});

test("a merge never overwrites the person's uncommitted edits to the same files", () => {
  const ws = createWorkspace(project, "s", 4, "Gemini");
  fs.writeFileSync(path.join(ws.path, "intro.md"), "agent\n");
  fs.writeFileSync(path.join(project, "intro.md"), "mine\n");
  expect(() => mergeWorkspace(ws, "Gemini")).toThrow(/uncommitted changes/);
  expect(fs.readFileSync(path.join(project, "intro.md"), "utf8")).toBe("mine\n");
});

test("removing deletes the checkout and its branch", () => {
  const ws = createWorkspace(project, "s", 5, "Tmp");
  removeWorkspace(ws);
  expect(fs.existsSync(ws.root)).toBe(false);
  expect(sh(repo, "branch", "--list", ws.branch).trim()).toBe("");
  // and the slot can get a fresh one again
  expect(fs.existsSync(createWorkspace(project, "s", 5, "Tmp").path)).toBe(true);
});
