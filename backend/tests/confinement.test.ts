import { test, expect, describe, beforeAll, afterAll } from "bun:test";
import * as fs from "node:fs";
import * as os from "node:os";
import * as path from "node:path";
import {
  confineEnabled, isInsideProject, outsideTargets, outsideApprovalKey, UNSANDBOXED_SHELL,
  claudeModeFor, codexPolicyFor, claudeSandboxSettings, confineCommand, seatbeltProfile,
} from "../orchestrator/confinement.ts";
import { buildClaudeArgs } from "../orchestrator/claude-driver.ts";

let root: string;
let project: string;
let outsideDir: string;

beforeAll(() => {
  // Under the home folder (the Seatbelt profile guards writes there), not in a tool state dir
  const base = path.join(os.homedir(), "Library");
  fs.mkdirSync(base, { recursive: true }); // a fresh HOME (CI, Linux) has no ~/Library
  root = fs.mkdtempSync(path.join(base, "ma-confine-test-"));
  project = path.join(root, "project");
  outsideDir = path.join(root, "elsewhere");
  fs.mkdirSync(path.join(project, "src"), { recursive: true });
  fs.mkdirSync(outsideDir);
  fs.symlinkSync(outsideDir, path.join(project, "escape"));
});

afterAll(() => fs.rmSync(root, { recursive: true, force: true }));

describe("confineEnabled", () => {
  test("on by default, off only when the session says so", () => {
    expect(confineEnabled(null)).toBe(true);
    expect(confineEnabled({ config: "{}" })).toBe(true);
    expect(confineEnabled({ config: '{"confine":true}' })).toBe(true);
    expect(confineEnabled({ config: '{"confine":false}' })).toBe(false);
    expect(confineEnabled({ config: "not json" })).toBe(true);
  });
});

describe("isInsideProject", () => {
  test("relative and absolute paths inside", () => {
    expect(isInsideProject(project, "src/a.ts")).toBe(true);
    expect(isInsideProject(project, path.join(project, "new/dir/file.md"))).toBe(true);
    expect(isInsideProject(project, ".")).toBe(true);
  });
  test("parent traversal, absolute outside, home and symlinks are outside", () => {
    expect(isInsideProject(project, "../elsewhere/x")).toBe(false);
    expect(isInsideProject(project, "/etc/hosts")).toBe(false);
    expect(isInsideProject(project, "~/Desktop/x.txt")).toBe(false);
    expect(isInsideProject(project, "escape/x.txt")).toBe(false);
  });
  test("a sibling with the same prefix is outside", () => {
    expect(isInsideProject(project, `${project}-other/file`)).toBe(false);
  });
});

describe("outsideTargets", () => {
  test("file tools", () => {
    expect(outsideTargets("Edit", { file_path: "src/a.ts" }, project)).toEqual([]);
    expect(outsideTargets("Write", { file_path: "/etc/x" }, project)).toEqual([path.join(fs.realpathSync("/etc"), "x")]);
    expect(outsideTargets("Read", { file_path: "escape/secret.txt" }, project)).toEqual([path.join(fs.realpathSync(outsideDir), "secret.txt")]);
    expect(outsideTargets("Grep", { pattern: "x", path: "/" }, project)).toEqual(["/"]);
    expect(outsideTargets("Glob", { pattern: "**/*" }, project)).toEqual([]);
    expect(outsideTargets("NotebookEdit", { notebook_path: "../n.ipynb" }, project)).toHaveLength(1);
  });
  test("shell commands only when they ask to leave the sandbox", () => {
    expect(outsideTargets("Bash", { command: "rm -rf ~/x" }, project)).toEqual([]);
    expect(outsideTargets("Bash", { command: "ls ~", dangerouslyDisableSandbox: true }, project)).toEqual([UNSANDBOXED_SHELL]);
  });
  test("other tools are not path-checked", () => {
    expect(outsideTargets("WebFetch", { url: "https://x" }, project)).toEqual([]);
    expect(outsideTargets("mcp__multiagents-peer__send_message", { to_id: "x" }, project)).toEqual([]);
  });
  test("always-allow keys group a folder", () => {
    expect(outsideApprovalKey("/a/b/c.txt")).toBe("outside:/a/b");
    expect(outsideApprovalKey(UNSANDBOXED_SHELL)).toBe(`outside:${UNSANDBOXED_SHELL}`);
  });
});

describe("modes", () => {
  test("fully autonomous asks the host under confinement, never otherwise", () => {
    expect(claudeModeFor("bypass", true)).toBe("default");
    expect(claudeModeFor("bypass", false)).toBe("bypassPermissions");
    expect(claudeModeFor("accept_edits", true)).toBe("acceptEdits");
    expect(claudeModeFor("ask", true)).toBe("default");
    expect(codexPolicyFor("bypass", true)).toBe("on-request");
    expect(codexPolicyFor("bypass", false)).toBe("never");
    expect(codexPolicyFor("ask", true)).toBe("untrusted");
  });
  test("Claude gets its sandbox settings on the command line", () => {
    const args = buildClaudeArgs({ mcpConfig: {}, permissionMode: "default", settings: claudeSandboxSettings() });
    const i = args.indexOf("--settings");
    expect(i).toBeGreaterThan(-1);
    expect(JSON.parse(args[i + 1]!).sandbox).toEqual({ enabled: true, autoAllowBashIfSandboxed: true, allowUnsandboxedCommands: true });
    expect(args).not.toContain("--dangerously-skip-permissions");
  });
});

describe.skipIf(process.platform !== "darwin")("Seatbelt profile (macOS kernel)", () => {
  const run = (script: string) => {
    const r = Bun.spawnSync(confineCommand(["/bin/sh", "-c", script], project), { cwd: project });
    return { code: r.exitCode, err: r.stderr.toString() };
  };

  test("wraps with sandbox-exec", () => {
    expect(confineCommand(["x"], project).slice(0, 2)).toEqual(["/usr/bin/sandbox-exec", "-p"]);
    expect(seatbeltProfile(project)).toContain(fs.realpathSync(project));
  });
  test("writes inside the project work", () => {
    expect(run("echo ok > src/inside.txt").code).toBe(0);
    expect(fs.readFileSync(path.join(project, "src/inside.txt"), "utf8")).toBe("ok\n");
  });
  test("writes outside the project fail, also through a symlink", () => {
    expect(run(`echo no > ${JSON.stringify(path.join(outsideDir, "a.txt"))}`).code).not.toBe(0);
    expect(run("echo no > escape/b.txt").code).not.toBe(0);
    expect(fs.existsSync(path.join(outsideDir, "a.txt"))).toBe(false);
    expect(fs.existsSync(path.join(outsideDir, "b.txt"))).toBe(false);
  });
  test("dotfiles such as ~/.zshrc or ~/.ssh cannot be written", () => {
    const probe = path.join(os.homedir(), ".ma-confine-probe-rc");
    expect(run(`echo x > ${JSON.stringify(probe)}`).code).not.toBe(0);
    expect(fs.existsSync(probe)).toBe(false);
  });
  test("tool state stays writable", () => {
    expect(run(`mkdir -p ~/.multiagents && echo x > ~/.multiagents/.confine-probe`).code).toBe(0);
    fs.rmSync(path.join(os.homedir(), ".multiagents", ".confine-probe"), { force: true });
  });
  test("reading outside and temp files still work", () => {
    expect(run("cat /etc/hosts > /dev/null && echo t > \"${TMPDIR:-/tmp}/ma-confine-probe\"").code).toBe(0);
  });
});
