import { describe, expect, test } from "bun:test";
import {
  vendorOf,
  aggregateReviews,
  decisionKey,
  formatReview,
  pickReviewers,
  replyKey,
  requestKey,
  statusOf,
  verdictKey,
  type Party,
  type ReviewRequest,
  type VerdictEntry,
} from "../shared/reviews.ts";
import { findJournal, journalGuide, listJournals } from "../shared/journals.ts";
import type { KnowledgeEntry, Slot } from "../shared/types.ts";

const A: Party = { slot: 1, name: "Writer", type: "claude" };
const B: Party = { slot: 2, name: "Stats", type: "codex" };
const C: Party = { slot: 3, name: "Lit", type: "gemini" };
const v = (p: Party, verdict: VerdictEntry["verdict"], round = 1): VerdictEntry => ({ ...p, verdict, points: `${p.name} points`, round, at: p.slot });

let t = 0;
const entry = (key: string, value: unknown): KnowledgeEntry =>
  ({ id: ++t, session_id: "s", key, value: JSON.stringify(value), category: "review", created_by_slot: null, created_by_name: null, created_at: t, updated_at: t }) as KnowledgeEntry;
const req = (round = 1): ReviewRequest => ({ id: "R1", title: "DEG analysis", kind: "analysis", artifact: "analysis/deg.R", requested_by: A, reviewers: [B, C], round, created_at: 1 });

describe("statusOf", () => {
  test("pending until every reviewer has a verdict", () => {
    expect(statusOf([B, C], [v(B, "accept")], null, null).status).toBe("pending");
  });
  test("all pass → agreed; all fail → revise", () => {
    expect(statusOf([B, C], [v(B, "accept"), v(C, "minor")], null, null).status).toBe("agreed");
    expect(statusOf([B, C], [v(B, "major"), v(C, "reject")], null, null).status).toBe("revise");
  });
  test("pass vs fail → disputed, naming who said what", () => {
    const s = statusOf([B, C], [v(B, "accept"), v(C, "major")], null, null);
    expect(s.status).toBe("disputed");
    expect(s.dispute).toContain("Stats (accept)");
    expect(s.dispute).toContain("Lit (major)");
  });
  test("an author's dispute escalates; a ruling settles it", () => {
    const vs = [v(B, "major"), v(C, "major")];
    expect(statusOf([B, C], vs, { stance: "dispute", text: "x", round: 1, at: 5 }, null).status).toBe("disputed");
    expect(statusOf([B, C], vs, { stance: "accept", text: "x", round: 1, at: 5 }, null).status).toBe("revise");
    expect(statusOf([B, C], vs, null, { ruling: "accept", text: "", round: 1, at: 6 }).status).toBe("decided");
  });
});

describe("aggregateReviews", () => {
  test("reads the request, verdicts, reply and ruling of the current round only", () => {
    const entries = [
      entry(requestKey("R1"), req(2)),
      entry(verdictKey("R1", 1, 2), v(B, "major", 1)),
      entry(verdictKey("R1", 2, 2), v(B, "accept", 2)),
      entry(verdictKey("R1", 2, 3), v(C, "reject", 2)),
      entry(verdictKey("R1", 2, 9), v({ slot: 9, name: "Stranger", type: "api" }, "accept", 2)),
      entry(replyKey("R1", 2), { stance: "accept", text: "ok", round: 2, at: 1 }),
      entry("unrelated", "x"),
    ];
    const [r] = aggregateReviews(entries);
    expect(r!.round).toBe(2);
    expect(r!.verdicts.map((x) => x.name)).toEqual(["Stats", "Lit"]); // not round 1, not a non-reviewer
    expect(r!.status).toBe("disputed");
    expect(r!.waiting_for).toEqual([]);
    entries.push(entry(decisionKey("R1", 2), { ruling: "revise", text: "Lit is right", round: 2, at: 9 }));
    expect(aggregateReviews(entries)[0]!.status).toBe("decided");
  });

  test("a reviewer who has not submitted cannot see the others' verdicts", () => {
    const [r] = aggregateReviews([entry(requestKey("R1"), req()), entry(verdictKey("R1", 1, 2), v(B, "accept"))]);
    expect(formatReview(r!, C.slot)).not.toContain("Stats points");
    expect(formatReview(r!, C.slot)).toContain("hidden");
    expect(formatReview(r!, B.slot)).toContain("Stats points");
    expect(formatReview(r!)).toContain("Stats points");
  });
});

describe("pickReviewers", () => {
  const slot = (id: number, agent_type: string, role = "", status = "connected") =>
    ({ id, agent_type, role, display_name: `a${id}`, status, paused: false }) as unknown as Slot;
  test("one teammate per other vendor, reviewer roles first, standby agents included", () => {
    const team = [slot(1, "claude"), slot(2, "codex"), slot(3, "codex", "Methods reviewer"), slot(4, "gemini", "", "disconnected"), slot(5, "claude")];
    expect(pickReviewers(team[0]!, team).map((s) => s.id)).toEqual([3, 4]);
  });
  test("single-vendor team falls back to other teammates", () => {
    const team = [slot(1, "claude"), slot(2, "claude"), slot(3, "claude")];
    expect(pickReviewers(team[0]!, team).map((s) => s.id)).toEqual([2, 3]);
  });
  test("the vendor is whose model runs: provider for API and Claude-on-another-API, the CLI for other CLIs", () => {
    const snap = (s: Slot, o: Record<string, string>) => ({ ...s, context_snapshot: JSON.stringify(o) }) as Slot;
    const team = [
      slot(1, "claude"),
      snap(slot(2, "claude"), { provider_id: "deepseek" }),
      snap(slot(3, "api"), { provider_id: "deepseek" }),
      snap(slot(4, "custom"), { cli_id: "qwen" }),
      snap(slot(5, "custom"), { cli_id: "kimi" }),
    ];
    // Claude-on-DeepSeek and the DeepSeek API agent are one vendor; Qwen Code and Kimi are two
    expect(pickReviewers(team[0]!, team).map((s) => s.id)).toEqual([2, 4, 5]);
    expect(pickReviewers(team[2]!, team).map((s) => s.id)).toEqual([1, 4, 5]);
    expect(vendorOf(team[3]!)).toBe("cli:qwen");
  });
});

describe("journal library", () => {
  test("every journal has a guidelines link and a known publisher", () => {
    const all = listJournals();
    expect(all.length).toBeGreaterThan(50);
    for (const j of all) {
      expect(j.guidelines).toMatch(/^https:\/\//);
      expect(j.publisher).not.toBe("");
      expect(["verified", "publisher-wide", "unverified"]).toContain(j.status);
    }
  });
  test("finds journals by name, abbreviation and word prefixes", () => {
    expect(findJournal("PLOS Comp Biol").journal?.name).toBe("PLOS Computational Biology");
    expect(findJournal("J Transl Med").journal?.name).toBe("Journal of Translational Medicine");
    expect(findJournal("frontiers").candidates.length).toBeGreaterThan(3);
    expect(findJournal("Journal of Nothing").journal).toBeNull();
  });
  test("overrides replace publisher rules; figures are inherited", () => {
    const g = journalGuide("PLOS Computational Biology");
    expect(g).toContain("Author Summary");
    expect(g).toContain("Arial, Times or Symbol");
    expect(journalGuide("Frontiers in Immunology")).toContain("85 mm");
  });
});
