// Cross-review: a deliverable (proposal, analysis, figure, manuscript section, code) is
// reviewed independently by teammates from other vendors (Claude / Codex / Gemini / API),
// and only disagreements reach the person.
//
// Stored as knowledge entries (category "review") so it needs no broker schema change and
// reaches every dashboard through the existing state push:
//   review:<id>                     the request (title, artifact, reviewers, round)
//   review:<id>:r<round>:v:<slot>   one reviewer's verdict for that round
//   review:<id>:r<round>:reply      the author's answer (accept the points, or dispute them)
//   review:<id>:r<round>:decision   the person's ruling
import { isReviewerRole } from "./roles.ts";
import type { KnowledgeEntry, Slot } from "./types.ts";

export const REVIEW_CATEGORY = "review" as const;
export const VERDICTS = ["accept", "minor", "major", "reject"] as const;
export type Verdict = (typeof VERDICTS)[number];
export type ReviewStatus = "pending" | "agreed" | "revise" | "disputed" | "decided";

export interface Party {
  slot: number;
  name: string;
  type: string;
}
export interface ReviewRequest {
  id: string;
  title: string;
  kind: string;
  artifact: string;
  notes?: string;
  requested_by: Party;
  reviewers: Party[];
  round: number;
  created_at: number;
}
export interface VerdictEntry extends Party {
  verdict: Verdict;
  points: string;
  round: number;
  at: number;
}
export interface Reply {
  stance: "accept" | "dispute";
  text: string;
  round: number;
  at: number;
}
export interface Decision {
  ruling: string;
  text: string;
  round: number;
  at: number;
}
export interface Review extends ReviewRequest {
  status: ReviewStatus;
  verdicts: VerdictEntry[];
  waiting_for: Party[];
  reply: Reply | null;
  decision: Decision | null;
  /** Why it went to the person (disputed reviews only). */
  dispute: string | null;
  updated_at: number;
}

export const requestKey = (id: string) => `review:${id}`;
export const verdictKey = (id: string, round: number, slot: number) => `review:${id}:r${round}:v:${slot}`;
export const replyKey = (id: string, round: number) => `review:${id}:r${round}:reply`;
export const decisionKey = (id: string, round: number) => `review:${id}:r${round}:decision`;
export const isReviewEntry = (e: Pick<KnowledgeEntry, "key" | "category">) =>
  e.category === REVIEW_CATEGORY || e.key.startsWith("review:");

const PASS = new Set<Verdict>(["accept", "minor"]);

function parse<T>(v: string): T | null {
  try {
    return JSON.parse(v) as T;
  } catch {
    return null;
  }
}

/** Status of one round from its verdicts, the author's reply and the person's ruling. */
export function statusOf(
  reviewers: Party[],
  verdicts: VerdictEntry[],
  reply: Reply | null,
  decision: Decision | null,
): { status: ReviewStatus; dispute: string | null } {
  if (decision) return { status: "decided", dispute: null };
  const missing = reviewers.filter((r) => !verdicts.some((v) => v.slot === r.slot));
  if (missing.length) return { status: "pending", dispute: null };
  const pass = verdicts.filter((v) => PASS.has(v.verdict));
  const fail = verdicts.filter((v) => !PASS.has(v.verdict));
  if (pass.length && fail.length) {
    const names = (xs: VerdictEntry[]) => xs.map((v) => `${v.name} (${v.verdict})`).join(", ");
    return { status: "disputed", dispute: `Reviewers disagree: ${names(pass)} vs ${names(fail)}` };
  }
  if (reply?.stance === "dispute") return { status: "disputed", dispute: "The author disputes the reviewers' points" };
  return { status: fail.length ? "revise" : "agreed", dispute: null };
}

/** Every review of a session, newest first, from its knowledge entries. */
export function aggregateReviews(entries: KnowledgeEntry[]): Review[] {
  const reqs = new Map<string, { req: ReviewRequest; updated: number }>();
  for (const e of entries) {
    const m = /^review:([^:]+)$/.exec(e.key);
    const req = m ? parse<ReviewRequest>(e.value) : null;
    if (req && m) reqs.set(m[1]!, { req: { ...req, id: m[1]! }, updated: e.updated_at });
  }
  const out: Review[] = [];
  for (const [id, { req, updated }] of reqs) {
    const prefix = `review:${id}:r${req.round}:`;
    let updated_at = updated;
    const verdicts: VerdictEntry[] = [];
    let reply: Reply | null = null;
    let decision: Decision | null = null;
    for (const e of entries) {
      if (!e.key.startsWith(prefix)) continue;
      updated_at = Math.max(updated_at, e.updated_at);
      const rest = e.key.slice(prefix.length);
      if (rest.startsWith("v:")) {
        const v = parse<VerdictEntry>(e.value);
        if (v && req.reviewers.some((r) => r.slot === v.slot)) verdicts.push(v);
      } else if (rest === "reply") reply = parse<Reply>(e.value);
      else if (rest === "decision") decision = parse<Decision>(e.value);
    }
    verdicts.sort((a, b) => a.at - b.at);
    const { status, dispute } = statusOf(req.reviewers, verdicts, reply, decision);
    out.push({
      ...req,
      status,
      dispute,
      verdicts,
      reply,
      decision,
      waiting_for: req.reviewers.filter((r) => !verdicts.some((v) => v.slot === r.slot)),
      updated_at,
    });
  }
  return out.sort((a, b) => b.updated_at - a.updated_at);
}

/**
 * Default reviewers for an author: one teammate per other vendor (an agent from a different
 * CLI catches different mistakes), preferring reviewer/QA roles; if the team has only one
 * vendor, the other teammates. At most `max`.
 */
/**
 * Whose model an agent runs on, for "a different vendor": the provider for API agents and for
 * Claude Code on another vendor's API (DeepSeek through Claude Code and through the API are the
 * same models), the CLI for other agent CLIs, otherwise the agent type.
 */
export function vendorOf(s: Pick<Slot, "agent_type"> & Partial<Pick<Slot, "context_snapshot">>): string {
  let snap: Record<string, unknown> = {};
  try { snap = JSON.parse(s.context_snapshot ?? "{}") ?? {}; } catch { /* none */ }
  const provider = typeof snap.provider_id === "string" && snap.provider_id ? snap.provider_id : "";
  if ((s.agent_type === "api" || s.agent_type === "claude") && provider) return `provider:${provider}`;
  if (s.agent_type === "custom" && typeof snap.cli_id === "string" && snap.cli_id) return `cli:${snap.cli_id}`;
  return s.agent_type;
}

export function pickReviewers(author: Pick<Slot, "id" | "agent_type"> & Partial<Pick<Slot, "context_snapshot">>, team: Slot[], max = 3): Slot[] {
  // Disconnected agents stay eligible: a one-shot CLI (Gemini) sits disconnected in standby
  // and is woken by the request message. Released agents are done for good.
  const pool = team.filter((s) => s.id !== author.id && s.task_state !== "released");
  const score = (s: Slot) =>
    (isReviewerRole(s.role) || /check|statist|method|审|核/i.test(`${s.role ?? ""} ${s.display_name ?? ""}`) ? 0 : 2) + (s.status === "connected" ? 0 : 1);
  const sorted = [...pool].sort((a, b) => score(a) - score(b) || a.id - b.id);
  const byVendor = new Map<string, Slot>();
  const mine = vendorOf(author);
  for (const s of sorted) {
    const v = vendorOf(s);
    if (v !== mine && !byVendor.has(v)) byVendor.set(v, s);
  }
  const picked = [...byVendor.values()];
  if (picked.length === 0) return sorted.slice(0, Math.min(max, 2));
  return picked.slice(0, max);
}

export const party = (s: Pick<Slot, "id" | "display_name" | "agent_type">): Party => ({
  slot: s.id,
  name: s.display_name ?? `slot ${s.id}`,
  type: s.agent_type,
});

const clip = (s: string, n: number) => (s.length > n ? s.slice(0, n) + "…" : s);

/** The message a reviewer receives. */
export function reviewRequestMessage(r: ReviewRequest): string {
  return [
    `REVIEW REQUEST ${r.id} (round ${r.round}) from ${r.requested_by.name} [${r.requested_by.type}] — ${r.kind}: ${r.title}`,
    `What to review: ${r.artifact}`,
    r.notes ? `Author's notes: ${r.notes}` : "",
    "",
    "Review it independently: read the artifact itself (files, code, numbers, references), re-run or recompute what you can, and do not rely on the author's summary. Other reviewers' verdicts stay hidden until you submit.",
    "Then call submit_review with review_id, a verdict (accept / minor / major / reject) and numbered points, each with its location and the fix — mark [BLOCKING] the ones that must change.",
  ]
    .filter(Boolean)
    .join("\n");
}

/** One review as text for the tools (reviewers who haven't submitted see no other verdicts). */
export function formatReview(r: Review, viewerSlot?: number): string {
  const blind = viewerSlot != null && r.reviewers.some((x) => x.slot === viewerSlot) && !r.verdicts.some((v) => v.slot === viewerSlot);
  const lines = [
    `Review ${r.id} · round ${r.round} · ${r.status.toUpperCase()}${r.dispute ? ` — ${r.dispute}` : ""}`,
    `${r.kind}: ${r.title} — by ${r.requested_by.name} [${r.requested_by.type}]`,
    `Artifact: ${r.artifact}`,
    r.notes ? `Notes: ${r.notes}` : "",
    `Reviewers: ${r.reviewers.map((x) => `${x.name} [${x.type}]`).join(", ")}`,
    r.waiting_for.length ? `Waiting for: ${r.waiting_for.map((x) => x.name).join(", ")}` : "",
  ];
  if (blind) lines.push("(Other verdicts are hidden until you submit yours.)");
  else
    for (const v of r.verdicts) lines.push("", `— ${v.name} [${v.type}]: ${v.verdict.toUpperCase()}`, v.points);
  if (r.reply) lines.push("", `Author (${r.reply.stance}): ${r.reply.text}`);
  if (r.decision) lines.push("", `Person's ruling (${r.decision.ruling}): ${r.decision.text}`);
  return lines.filter((l) => l !== "").join("\n").replace(/\n— /g, "\n\n— ");
}

/** Summary sent to the author (and to the person when disputed) once every verdict is in. */
export function outcomeMessage(r: Review): string {
  const head = {
    agreed: "All reviewers pass it — apply any minor points, then carry on.",
    revise: "All reviewers ask for changes — fix every [BLOCKING] point and call request_review again with the same review_id for the next round.",
    disputed: "The reviewers disagree, so this goes to the person to decide. Wait for their ruling; do not resolve it yourselves.",
    pending: "",
    decided: "",
  }[r.status];
  return `REVIEW ${r.id} ${r.status.toUpperCase()}: ${r.title}\n${head}\n\n${clip(formatReview(r), 6000)}`;
}
