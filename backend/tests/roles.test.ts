/**
 * Roles decide what an agent is told to do and how the team treats it: the practices
 * and completion criteria it gets (adapters/role-practices.ts) and whether it is a
 * reviewer that approves others (shared/roles.ts).
 */
import { describe, expect, test } from "bun:test";
import { keywordIn, matchRolePractices } from "../adapters/role-practices.ts";
import { isReviewerRole } from "../shared/roles.ts";

const cats = (role: string, desc = "") => matchRolePractices(role, desc).map((p) => p.category);

describe("role practices", () => {
  test("Latin keywords match whole words only", () => {
    expect(keywordIn("clinical cohort study", "cli")).toBe(false);
    expect(keywordIn("a cli tool", "cli")).toBe(true);
    expect(keywordIn("conflict of interest", "rest")).toBe(false);
    expect(keywordIn("leading cause of death", "lead")).toBe(false);
    expect(keywordIn("code reviewer (senior)", "reviewer")).toBe(true);
    expect(keywordIn("负责文献检索", "文献")).toBe(true);
  });

  test("the research template roles (app/lib/core/templates.dart) get their research practices", () => {
    expect(cats("Lead Writer & Literature Researcher")).toEqual(["research-lead", "literature"]);
    expect(cats("Statistician")).toEqual(["analysis"]);
    expect(cats("Meta-analysis Statistician")).toEqual(["analysis"]);
    expect(cats("Methods Reviewer")).toEqual(["research-review"]);
    expect(cats("Grant Reviewer")).toEqual(["research-review"]);
  });

  test("each research template role gets its research practice", () => {
    expect(cats("Lead Writer")).toEqual(["research-lead"]);
    expect(cats("Literature Researcher")).toEqual(["literature"]);
    expect(cats("Bioinformatics Analyst")).toEqual(["analysis"]);
    expect(cats("Chief Editor (Reviewer)")).toEqual(["research-review"]);
    expect(cats("文献调研")).toEqual(["literature"]);
    expect(cats("主编")).toEqual(["research-review"]);
  });

  test("research roles never pick up software practices from their wording", () => {
    // "Methods Reviewer" is a manuscript reviewer, not a code reviewer; "clinical"/"design" are not CLI/UI work
    expect(cats("Methods Reviewer", "clinical study design and statistics")).not.toContain("reviewer");
    expect(cats("Methods Reviewer", "clinical study design and statistics")).not.toContain("cli");
    expect(cats("Methods Reviewer", "clinical study design and statistics")).not.toContain("designer");
  });

  test("software roles keep working as before", () => {
    expect(cats("Software Engineer")).toEqual(["engineer"]);
    expect(cats("Android QA Engineer")).toEqual(expect.arrayContaining(["engineer", "qa", "android"]));
    expect(cats("Code Reviewer")).toEqual(["reviewer"]);
  });
});

describe("reviewer roles", () => {
  test("English and Chinese reviewer-like roles approve others; workers do not", () => {
    for (const r of ["Code Reviewer", "QA Engineer", "Tech Lead", "Chief Editor", "主编", "审稿专家", "审核", "评审专家", "Scientific Reviewer"]) {
      expect(isReviewerRole(r)).toBe(true);
    }
    for (const r of ["Software Engineer", "Literature Researcher", "Bioinformatics Analyst", "Lead Writer", "Lead Writer & Literature Researcher", "Statistician", "文献调研", "数据分析", "", null]) {
      expect(isReviewerRole(r)).toBe(false);
    }
  });
});

describe("team language", async () => {
  const { languageRule, workflowInstructions } = await import("../dashboard/control.ts");
  const { SHORT_PROTOCOL } = await import("../adapters/protocol-text.ts");
  test("a Chinese goal makes the team work in Chinese; an English one adds nothing", () => {
    expect(languageRule("研究性别与总生存的关系")).toContain("简体中文");
    expect(languageRule("Study sex and overall survival")).toBeNull();
    expect(workflowInstructions("研究性别与总生存", {}).startsWith("LANGUAGE:")).toBe(true);
    expect(workflowInstructions("Study survival", {})).not.toContain("LANGUAGE");
  });
  test("every agent's protocol says to follow the person's language", () => {
    expect(SHORT_PROTOCOL).toContain("language the person uses");
  });
});
