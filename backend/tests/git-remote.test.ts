import { test, expect, beforeEach, afterEach } from "bun:test";
import * as fs from "node:fs";
import * as os from "node:os";
import * as path from "node:path";
import { handleGit } from "../dashboard/git.ts";
import { createWorkspace, type Workspace } from "../orchestrator/workspace.ts";

let tmp: string, remote: string, repo: string, ghLog: string;
let workspace: Workspace | null = null;

const sh = (cwd: string, ...args: string[]) => {
  const r = Bun.spawnSync(["git", ...args], { cwd });
  if (r.exitCode !== 0) throw new Error(`git ${args.join(" ")}: ${r.stderr}`);
  return r.stdout.toString().trim();
};

const broker = () => ({
  getSession: async () => ({ id: "s", project_dir: repo }),
  getSlot: async () => ({ id: 9, session_id: "s", display_name: "Codex", context_snapshot: JSON.stringify({ workspace }) }),
}) as any;

async function call(op: string, opts: { query?: Record<string, string>; body?: Record<string, unknown> } = {}) {
  const url = new URL(`http://x/api/git/${op}`);
  for (const [k, v] of Object.entries({ session_id: "s", ...(opts.query ?? {}) })) url.searchParams.set(k, v);
  const req = opts.body ? new Request(url.toString(), { method: "POST", body: JSON.stringify({ session_id: "s", ...opts.body }) }) : new Request(url.toString());
  try {
    return { ok: true, ...((await (await handleGit(broker(), op, req, url)).json()) as any) };
  } catch (e: any) {
    return { ok: false, error: e.message };
  }
}

beforeEach(() => {
  Object.assign(process.env, { GIT_AUTHOR_NAME: "t", GIT_AUTHOR_EMAIL: "t@t", GIT_COMMITTER_NAME: "t", GIT_COMMITTER_EMAIL: "t@t" });
  tmp = fs.realpathSync(fs.mkdtempSync(path.join(os.tmpdir(), "synetheon-remote-")));
  process.env.MULTIAGENTS_WORKTREES = path.join(tmp, "wt");
  remote = path.join(tmp, "remote.git");
  repo = path.join(tmp, "repo");
  sh(tmp, "init", "-q", "--bare", "-b", "main", remote);
  sh(tmp, "clone", "-q", remote, repo);
  fs.writeFileSync(path.join(repo, "a.md"), "a\n");
  sh(repo, "add", "-A");
  sh(repo, "commit", "-q", "-m", "init");
  sh(repo, "push", "-q", "-u", "origin", "main");
  sh(repo, "remote", "set-head", "origin", "main");
  // A fake gh: records its arguments, answers like gh pr create
  ghLog = path.join(tmp, "gh.log");
  const fake = path.join(tmp, "gh");
  fs.writeFileSync(fake, `#!/bin/sh\nprintf '%s\\n' "$@" > "${ghLog}"\nif [ "$1 $2" = "pr view" ]; then echo '{"number":7,"url":"https://github.com/o/r/pull/7","state":"OPEN","title":"T","isDraft":false}'; exit 0; fi\necho "https://github.com/o/r/pull/7"\n`);
  fs.chmodSync(fake, 0o755);
  process.env.MULTIAGENTS_GH_COMMAND = fake;
  workspace = null;
});

afterEach(() => {
  delete process.env.MULTIAGENTS_GH_COMMAND;
  delete process.env.MULTIAGENTS_WORKTREES;
  fs.rmSync(tmp, { recursive: true, force: true });
});

test("branches: current, upstream, ahead count, remote, default base", async () => {
  fs.writeFileSync(path.join(repo, "a.md"), "a2\n");
  sh(repo, "commit", "-qam", "local");
  const r = (await call("branches")).result;
  expect(r).toMatchObject({ repo: true, current: "main", remote: "origin", base: "main", gh: true });
  expect(r.branches).toEqual([{ name: "main", current: true, upstream: "origin/main", ahead: 1, behind: 0 }]);
});

test("create a branch, push it (sets the upstream), pull fast-forward", async () => {
  expect((await call("branch", { body: { name: "feature/x" } })).ok).toBe(true);
  expect(sh(repo, "branch", "--show-current")).toBe("feature/x");
  expect((await call("branch", { body: { name: "bad name..lock" } })).error).toContain("not a valid branch name");
  fs.writeFileSync(path.join(repo, "b.md"), "b\n");
  sh(repo, "add", "-A");
  sh(repo, "commit", "-qm", "feature");
  const pushed = await call("push", { body: {} });
  expect(pushed.result.message).toBe("Pushed feature/x to origin");
  expect(sh(remote, "branch", "--list", "feature/x")).toContain("feature/x");

  // someone else pushes to main; pulling on main brings it
  const other = path.join(tmp, "other");
  sh(tmp, "clone", "-q", remote, other);
  fs.writeFileSync(path.join(other, "c.md"), "c\n");
  sh(other, "add", "-A");
  sh(other, "commit", "-qm", "theirs");
  sh(other, "push", "-q");
  expect((await call("switch", { body: { branch: "main" } })).ok).toBe(true);
  expect((await call("pull", { body: {} })).ok).toBe(true);
  expect(fs.existsSync(path.join(repo, "c.md"))).toBe(true);
});

test("a pull request from the main folder: pushes, then gh pr create with title, base and head", async () => {
  await call("branch", { body: { name: "fix/intro" } });
  fs.writeFileSync(path.join(repo, "a.md"), "fixed\n");
  sh(repo, "commit", "-qam", "fix");
  const r = await call("pr", { body: { title: "Fix the intro", body: "Details", base: "main", draft: true } });
  expect(r.ok).toBe(true);
  expect(r.result.url).toBe("https://github.com/o/r/pull/7");
  const args = fs.readFileSync(ghLog, "utf8").trim().split("\n");
  expect(args.slice(0, 2)).toEqual(["pr", "create"]);
  expect(args).toContain("Fix the intro");
  expect(args[args.indexOf("--base") + 1]).toBe("main");
  expect(args[args.indexOf("--head") + 1]).toBe("fix/intro");
  expect(args).toContain("--draft");
  expect(sh(remote, "branch", "--list", "fix/intro")).toContain("fix/intro");
  expect((await call("pr", { query: {} })).result.pr.url).toBe("https://github.com/o/r/pull/7");
});

test("refuses a PR of a branch into itself, and explains a missing gh", async () => {
  expect((await call("pr", { body: { title: "t", base: "main" } })).error).toContain("cannot be merged into itself");
  process.env.MULTIAGENTS_GH_COMMAND = "";
  const saved = process.env.PATH;
  process.env.PATH = "/usr/bin:/bin";
  try {
    if (!Bun.which("gh")) expect((await call("pr", { body: { title: "t" } })).error).toContain("GitHub CLI");
  } finally {
    process.env.PATH = saved;
  }
});

test("a pull request from an agent's workspace commits its work to the agent's branch and pushes it", async () => {
  workspace = createWorkspace(repo, "s", 9, "Codex");
  fs.writeFileSync(path.join(workspace.path, "a.md"), "agent version\n");
  const r = await call("pr", { body: { slot_id: 9, title: "Agent work", base: "main" } });
  expect(r.ok).toBe(true);
  expect(r.result.head).toBe(workspace.branch);
  expect(sh(remote, "show", `${workspace.branch}:a.md`)).toBe("agent version");
  // the workspace may not switch branches
  expect((await call("switch", { body: { slot_id: 9, branch: "main" } })).error).toContain("own branch");
});

test("push without a remote says what to do", async () => {
  sh(repo, "remote", "remove", "origin");
  expect((await call("push", { body: {} })).error).toContain("no remote");
});
