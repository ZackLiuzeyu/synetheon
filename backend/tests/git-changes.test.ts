import { test, expect, describe, beforeEach, afterEach } from "bun:test";
import * as fs from "node:fs";
import * as os from "node:os";
import * as path from "node:path";
import { handleGit } from "../dashboard/git.ts";

let repo: string;
let project: string;

function sh(cwd: string, ...args: string[]) {
  const r = Bun.spawnSync(["git", ...args], { cwd, env: { ...process.env, GIT_AUTHOR_NAME: "t", GIT_AUTHOR_EMAIL: "t@t", GIT_COMMITTER_NAME: "t", GIT_COMMITTER_EMAIL: "t@t" } });
  if (r.exitCode !== 0) throw new Error(r.stderr.toString());
  return r.stdout.toString();
}

/** A fake broker whose only session points at `dir`. */
const brokerFor = (dir: string) => ({ getSession: async () => ({ id: "s", project_dir: dir }) }) as any;

async function call(op: string, opts: { query?: Record<string, string>; body?: Record<string, unknown> } = {}) {
  const url = new URL(`http://x/api/git/${op}`);
  for (const [k, v] of Object.entries({ session_id: "s", ...(opts.query ?? {}) })) url.searchParams.set(k, v);
  const req = opts.body
    ? new Request(url.toString(), { method: "POST", body: JSON.stringify({ session_id: "s", ...opts.body }) })
    : new Request(url.toString());
  try {
    return { ok: true, ...((await (await handleGit(brokerFor(project), op, req, url)).json()) as any) };
  } catch (e: any) {
    return { ok: false, error: e.message, status: e.status };
  }
}

beforeEach(() => {
  // commit needs an identity; a clean machine (or the suite's temp HOME) has none
  Object.assign(process.env, { GIT_AUTHOR_NAME: "t", GIT_AUTHOR_EMAIL: "t@t", GIT_COMMITTER_NAME: "t", GIT_COMMITTER_EMAIL: "t@t" });
  repo = fs.realpathSync(fs.mkdtempSync(path.join(os.tmpdir(), "synetheon-git-")));
  sh(repo, "init", "-q", "-b", "main");
  project = path.join(repo, "paper");
  fs.mkdirSync(path.join(project, "sec"), { recursive: true });
  fs.writeFileSync(path.join(project, "intro.md"), "one\ntwo\nthree\n");
  fs.writeFileSync(path.join(project, "sec", "methods.md"), "m1\n");
  fs.writeFileSync(path.join(project, "old.txt"), "bye\n");
  fs.writeFileSync(path.join(repo, "outside.md"), "not part of the project\n");
  sh(repo, "add", "-A");
  sh(repo, "commit", "-q", "-m", "init");
});

afterEach(() => fs.rmSync(repo, { recursive: true, force: true }));

describe("git changes", () => {
  test("a folder outside any repository reports repo: false, and init makes one", async () => {
    const plain = fs.realpathSync(fs.mkdtempSync(path.join(os.tmpdir(), "synetheon-plain-")));
    const saved = project;
    project = plain;
    try {
      expect((await call("status")).result.repo).toBe(false);
      expect((await call("init", { body: {} })).ok).toBe(true);
      expect((await call("status")).result.repo).toBe(true);
    } finally {
      project = saved;
      fs.rmSync(plain, { recursive: true, force: true });
    }
  });

  test("status lists only the project's own changes, project-relative, with line counts", async () => {
    fs.writeFileSync(path.join(project, "intro.md"), "one\nTWO\nthree\nfour\n");
    fs.writeFileSync(path.join(project, "sec", "results.md"), "r1\nr2\n");
    fs.rmSync(path.join(project, "old.txt"));
    fs.writeFileSync(path.join(repo, "outside.md"), "changed outside\n");
    const r = (await call("status")).result;
    expect(r.repo).toBe(true);
    expect(r.branch).toBe("main");
    const byPath = Object.fromEntries(r.files.map((f: any) => [f.path, f]));
    expect(Object.keys(byPath).sort()).toEqual(["intro.md", "old.txt", "sec/results.md"]);
    expect(byPath["intro.md"]).toMatchObject({ status: "modified", additions: 2, deletions: 1 });
    expect(byPath["old.txt"]).toMatchObject({ status: "deleted", deletions: 1 });
    expect(byPath["sec/results.md"]).toMatchObject({ status: "untracked", additions: 2 });
  });

  test("diff of a modified file, a new file and a deleted file", async () => {
    fs.writeFileSync(path.join(project, "intro.md"), "one\nTWO\nthree\n");
    fs.writeFileSync(path.join(project, "new.md"), "fresh\n");
    fs.rmSync(path.join(project, "old.txt"));
    expect((await call("diff", { query: { path: "intro.md" } })).result.diff).toContain("+TWO");
    expect((await call("diff", { query: { path: "new.md" } })).result.diff).toContain("+fresh");
    expect((await call("diff", { query: { path: "old.txt" } })).result.diff).toContain("-bye");
  });

  test("discard restores tracked files and deletes new ones", async () => {
    fs.writeFileSync(path.join(project, "intro.md"), "garbage\n");
    fs.writeFileSync(path.join(project, "new.md"), "fresh\n");
    fs.rmSync(path.join(project, "old.txt"));
    const r = await call("discard", { body: { paths: ["intro.md", "new.md", "old.txt"] } });
    expect(r.ok).toBe(true);
    expect(fs.readFileSync(path.join(project, "intro.md"), "utf8")).toBe("one\ntwo\nthree\n");
    expect(fs.existsSync(path.join(project, "new.md"))).toBe(false);
    expect(fs.readFileSync(path.join(project, "old.txt"), "utf8")).toBe("bye\n");
    expect((await call("status")).result.files).toEqual([]);
  });

  test("commit takes only the project's files (or the given ones)", async () => {
    fs.writeFileSync(path.join(project, "intro.md"), "one\ntwo\nthree\nfour\n");
    fs.writeFileSync(path.join(project, "sec", "methods.md"), "m2\n");
    fs.writeFileSync(path.join(repo, "outside.md"), "changed outside\n");
    const r = await call("commit", { body: { message: "Revise intro", paths: ["intro.md"] } });
    expect(r.ok).toBe(true);
    expect(sh(repo, "show", "--name-only", "--format=%s", "HEAD").trim().split("\n")).toEqual(["Revise intro", "", "paper/intro.md"]);
    expect((await call("status")).result.files.map((f: any) => f.path)).toEqual(["sec/methods.md"]);
    expect((await call("commit", { body: { message: "rest" } })).ok).toBe(true);
    // the repository's file outside the project was never committed
    expect(sh(repo, "status", "--porcelain")).toContain("outside.md");
    expect((await call("commit", { body: { message: "again" } })).error).toContain("Nothing to commit");
  });

  test("the orchestrator's .multiagents folder is neither listed nor committed", async () => {
    fs.mkdirSync(path.join(project, ".multiagents"));
    fs.writeFileSync(path.join(project, ".multiagents", "session.json"), "{}");
    fs.writeFileSync(path.join(project, "intro.md"), "changed\n");
    expect((await call("status")).result.files.map((f: any) => f.path)).toEqual(["intro.md"]);
    expect((await call("commit", { body: { message: "all" } })).ok).toBe(true);
    expect(sh(repo, "show", "--name-only", "--format=", "HEAD").trim()).toBe("paper/intro.md");
  });

  test("paths outside the project are refused, also through a symlink", async () => {
    fs.symlinkSync(repo, path.join(project, "up"));
    for (const p of ["../outside.md", "/etc/hosts", "up/outside.md"]) {
      const d = await call("diff", { query: { path: p } });
      expect(d.ok).toBe(false);
      const x = await call("discard", { body: { paths: [p] } });
      expect(x.ok).toBe(false);
    }
    expect(fs.readFileSync(path.join(repo, "outside.md"), "utf8")).toBe("not part of the project\n");
  });
});
