import { test, expect } from "bun:test";
import * as fs from "node:fs";
import * as os from "node:os";
import * as path from "node:path";
import { listSkills, installSkill, skillsBriefing, sessionSkills, skillPath } from "../shared/skills.ts";
import { GENERATED } from "../orchestrator/workspace.ts";
import { gitStatus } from "../dashboard/git.ts";

test("the library has the medical-paper skill, with Claude Code frontmatter", () => {
  const s = listSkills().find((x) => x.name === "medical-paper");
  expect(s).toBeDefined();
  expect(s!.description).toContain("reporting guideline");
  // Claude Code: lowercase-hyphen name, a description it can match on
  expect(s!.name).toMatch(/^[a-z0-9-]+$/);
  expect(s!.description.length).toBeLessThan(1024);
});

test("installing copies SKILL.md, references and templates; bad names are refused", () => {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), "synetheon-skill-"));
  try {
    const dest = installSkill(dir, "medical-paper");
    expect(dest).toBe(path.join(dir, ".claude/skills/medical-paper"));
    for (const f of ["SKILL.md", "references/reporting-guidelines.md", "references/statistics.md", "references/citations.md", "templates/response-to-reviewers.md"]) {
      expect(fs.existsSync(path.join(dest, f))).toBe(true);
    }
    // every file SKILL.md points to exists
    const skill = fs.readFileSync(path.join(dest, "SKILL.md"), "utf8");
    for (const ref of skill.match(/`((?:references|templates)\/[\w.-]+\.md)`/g) ?? []) {
      expect(fs.existsSync(path.join(dest, ref.replace(/`/g, "")))).toBe(true);
    }
    expect(() => installSkill(dir, "../etc")).toThrow();
    expect(() => installSkill(dir, "no-such-skill")).toThrow();
  } finally {
    fs.rmSync(dir, { recursive: true, force: true });
  }
});

test("briefing and session config", () => {
  expect(skillsBriefing([])).toBe("");
  expect(skillsBriefing(["medical-paper"])).toContain(".claude/skills/medical-paper/SKILL.md");
  expect(sessionSkills({ config: '{"skills":["medical-paper"]}' })).toEqual(["medical-paper"]);
  expect(sessionSkills({ config: "{}" })).toEqual([]);
});

test("an installed skill is not a change of the project", async () => {
  expect(GENERATED).toContain(skillPath("medical-paper"));
  const repo = fs.realpathSync(fs.mkdtempSync(path.join(os.tmpdir(), "synetheon-skill-git-")));
  try {
    Bun.spawnSync(["git", "init", "-q"], { cwd: repo });
    installSkill(repo, "medical-paper");
    fs.writeFileSync(path.join(repo, "paper.md"), "x\n");
    const st = await gitStatus(repo);
    expect(st.repo && st.files.map((f) => f.path)).toEqual(["paper.md"]);
  } finally {
    fs.rmSync(repo, { recursive: true, force: true });
  }
});

test("the bundled academic-figure-skill installs with its references, scripts, assets and license", () => {
  const s = listSkills().find((x) => x.name === "academic-figure-skill");
  expect(s).toBeDefined();
  expect(s!.description).toContain("scientific figure");
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), "afs-"));
  try {
    const dest = installSkill(dir, "academic-figure-skill");
    for (const f of ["SKILL.md", "LICENSE", "references/directory-map.md", "scripts/check_figure.py", "assets/figures"]) {
      expect(fs.existsSync(path.join(dest, f))).toBe(true);
    }
    // Example renders are kept small: every agent folder gets a copy
    const size = (p: string): number => fs.statSync(p).isDirectory() ? fs.readdirSync(p).reduce((n, e) => n + size(path.join(p, e)), 0) : fs.statSync(p).size;
    expect(size(dest)).toBeLessThan(15 * 1024 * 1024);
    expect(skillsBriefing(["academic-figure-skill"])).toContain("relative to that skill's own folder");
  } finally {
    fs.rmSync(dir, { recursive: true, force: true });
  }
});
