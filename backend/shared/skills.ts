// ============================================================================
// Synetheon — skills: folders of instructions (SKILL.md + references) a team works by
// ============================================================================
// The library is backend/skills/<name>/ (SKILL.md with name/description
// frontmatter). A session lists its skills in config.skills; each agent's folder
// gets a copy at .claude/skills/<name>/ — where Claude Code discovers skills by
// itself — and every agent, whatever its CLI, is told to read it first.
// ============================================================================

import * as fs from "node:fs";
import * as path from "node:path";
import type { Session } from "./types.ts";
import { safeJsonParse } from "./utils.ts";

export const SKILLS_DIR = path.resolve(import.meta.dir, "..", "skills");

export interface SkillInfo { name: string; description: string }

function frontmatter(text: string): Record<string, string> {
  const m = /^---\n([\s\S]*?)\n---/.exec(text);
  const out: Record<string, string> = {};
  for (const line of (m?.[1] ?? "").split("\n")) {
    const kv = /^(\w[\w-]*):\s*(.*)$/.exec(line);
    if (kv) out[kv[1]!] = kv[2]!.trim();
  }
  return out;
}

export function listSkills(dir = SKILLS_DIR): SkillInfo[] {
  if (!fs.existsSync(dir)) return [];
  return fs.readdirSync(dir, { withFileTypes: true })
    .filter((d) => d.isDirectory() && fs.existsSync(path.join(dir, d.name, "SKILL.md")))
    .map((d) => {
      const fm = frontmatter(fs.readFileSync(path.join(dir, d.name, "SKILL.md"), "utf8"));
      return { name: fm.name || d.name, description: fm.description || "" };
    });
}

/** Where a skill lives in an agent's folder (relative). */
export const skillPath = (name: string) => `.claude/skills/${name}`;

/** Folders the skills install into projects: generated, like the MCP configs. */
export function installedSkillPaths(dir = SKILLS_DIR): string[] {
  return listSkills(dir).map((s) => skillPath(s.name));
}

export function sessionSkills(session: Pick<Session, "config"> | null | undefined): string[] {
  const v = safeJsonParse<Record<string, unknown>>(session?.config ?? "{}", {}).skills;
  return Array.isArray(v) ? v.filter((x): x is string => typeof x === "string") : [];
}

/** Copy a skill into a folder (refreshing an older copy). Unknown names throw. */
export function installSkill(targetDir: string, name: string, dir = SKILLS_DIR): string {
  if (!/^[a-z0-9][a-z0-9-]*$/.test(name)) throw new Error(`"${name}" is not a skill name`);
  const src = path.join(dir, name);
  if (!fs.existsSync(path.join(src, "SKILL.md"))) throw new Error(`No skill named "${name}"`);
  const dest = path.join(targetDir, skillPath(name));
  fs.rmSync(dest, { recursive: true, force: true });
  fs.mkdirSync(path.dirname(dest), { recursive: true });
  fs.cpSync(src, dest, { recursive: true });
  return dest;
}

/** What each agent of a session with skills is told up front. */
export function skillsBriefing(names: string[]): string {
  if (!names.length) return "";
  return [
    "TEAM SKILLS:",
    ...names.map((n) => `- ${n}: read ${skillPath(n)}/SKILL.md now, before any other work, and follow it; open the files under ${skillPath(n)}/references/ when the skill points to them.`),
    "These are the team's working standard: the hard rules in a skill override your habits.",
    "Their scripts, templates and example assets (md2docx.py, assemble_figure.R, theme_pub.R, check_figure.py…) are in .claude/skills/<skill>/ inside this project (templates/, scripts/, assets/): use them from there, never search your home folder for them.",
    "Paths a SKILL.md mentions (references/…, scripts/…, assets/…) are relative to that skill's own folder, .claude/skills/<skill>/.",
  ].join("\n");
}
