/**
 * An agent's subscription ran out: the error is recognised and its reset time read, so the
 * runtime pauses the agent until then instead of retrying every few seconds.
 */
import { describe, expect, test } from "bun:test";
import { providerLimitOf, limitResumeAt, DEFAULT_LIMIT_WAIT_MS, resetFromWindows } from "../orchestrator/provider-limits.ts";

const now = new Date(2026, 10, 30, 12, 10, 0); // 30 Nov 2026, 12:10 local
const at = (h: number, m = 0, day = 30) => new Date(2026, 10, day, h, m, 0).getTime();

describe("usage limits", () => {
  test("Codex: the message seen live, with its reset time", () => {
    const l = providerLimitOf("You’ve hit your usage limit. Upgrade to Pro (https://chatgpt.com/explore/pro), visit https://chatgpt.com/settings/usage to purchase more credits or try again at 2:32 PM.", "Codex", now);
    expect(l).toEqual({ message: "Codex usage limit reached — resumes at 14:32", resumeAt: at(14, 32) });
  });

  test("Claude: 'resets 3pm', the epoch form, and a time already past today means tomorrow", () => {
    expect(providerLimitOf("You've hit your limit · resets 3pm (Asia/Shanghai)", "Claude", now)!.resumeAt).toBe(at(15));
    expect(providerLimitOf("5-hour limit reached ∙ resets 9am", "Claude", now)!.resumeAt).toBe(new Date(2026, 11, 1, 9, 0, 0).getTime());
    expect(providerLimitOf("Claude AI usage limit reached|1796100000", "Claude", now)!.resumeAt).toBe(1796100000 * 1000);
  });

  test("relative waits and Gemini quota errors", () => {
    expect(providerLimitOf("Rate limit exceeded, try again in 5 minutes", "Claude", now)!.resumeAt).toBe(now.getTime() + 5 * 60_000);
    const g = providerLimitOf("[API Error: RESOURCE_EXHAUSTED: Quota exceeded for quota metric]", "Gemini", now)!;
    expect(g.resumeAt).toBeNull();
    expect(g.message).toBe("Gemini usage limit reached");
    expect(limitResumeAt(g, now.getTime())).toBe(now.getTime() + DEFAULT_LIMIT_WAIT_MS);
  });

  test("Claude's 5-hour limit as seen live (a normal reply)", () => {
    expect(providerLimitOf("You've hit your 5-hour limit · resets 2:10pm (Asia/Shanghai)", "Claude", now)).toEqual({ message: "Claude usage limit reached — resumes at 14:10", resumeAt: at(14, 10) });
  });

  test("ordinary errors are not limits", () => {
    for (const e of ["Turn failed: tool exited with code 1", "ENOENT: no such file", "stream disconnected before completion", "model not found", null, ""]) {
      expect(providerLimitOf(e, "Codex", now)).toBeNull();
    }
  });
});

describe("reset time from the plan windows", () => {
  test("the exhausted window's reset; with two exhausted, the later one; none exhausted → unknown", () => {
    const t = now.getTime();
    expect(resetFromWindows([{ usedPercent: 100, resetsAt: t + 3600_000 }, { usedPercent: 40, resetsAt: t + 99 * 3600_000 }], t)).toBe(t + 3600_000);
    expect(resetFromWindows([{ usedPercent: 100, resetsAt: t + 3600_000 }, { usedPercent: 99.5, resetsAt: t + 5 * 3600_000 }], t)).toBe(t + 5 * 3600_000);
    expect(resetFromWindows([{ usedPercent: 60, resetsAt: t + 3600_000 }], t)).toBeNull();
    expect(resetFromWindows([{ usedPercent: 100, resetsAt: null }], t)).toBeNull();
  });
});

describe("warning before a plan runs out", () => {
  const { planWarnings } = require("../orchestrator/provider-limits.ts");
  const usages = [
    { provider: "claude", windows: [{ id: "seven_day", label: "Weekly · all models", usedPercent: 92, resetsAt: 5 }, { id: "five_hour", label: "5-hour window", usedPercent: 85, resetsAt: 6 }] },
    { provider: "codex", windows: [{ id: "codex:primary", label: "5-hour window", usedPercent: 100, resetsAt: 7 }] },
    { provider: "gemini", windows: [{ id: "g", label: "Weekly", usedPercent: 95, resetsAt: 8 }] },
  ];
  test("only windows ≥ 90 % and < 100 %, of CLIs the team uses, once per reset period", () => {
    const w = planWarnings(usages, new Set(["claude", "codex"]), new Set());
    expect(w.map((x: any) => x.key)).toEqual(["claude:seven_day:0"]);
    expect(planWarnings(usages, new Set(["claude"]), new Set(["claude:seven_day:0"]))).toEqual([]);
  });
  test("a reset time that drifts by a minute between reads is the same period (seen live: warned every 10 min)", () => {
    const h = 1796230800000;
    const a = planWarnings([{ provider: "claude", windows: [{ id: "seven_day", label: "W", usedPercent: 95, resetsAt: h }] }], new Set(["claude"]), new Set());
    const b = planWarnings([{ provider: "claude", windows: [{ id: "seven_day", label: "W", usedPercent: 95, resetsAt: h - 40_000 }] }], new Set(["claude"]), new Set([a[0].key]));
    expect(b).toEqual([]);
  });
});

describe("an approval nobody answers", () => {
  test("reminds once, then is declined with a note telling the agent to find another way", async () => {
    process.env.MULTIAGENTS_APPROVAL_REMIND_MS = "30";
    process.env.MULTIAGENTS_APPROVAL_EXPIRE_MS = "120";
    // Fresh module copy so the env knobs apply
    const { awaitApproval, APPROVAL_EXPIRED_NOTE } = await import(`../orchestrator/activity.ts?t=${Date.now()}`);
    const decided: any[] = [];
    const broker: any = {
      createApproval: async () => ({ id: 7 }),
      getApproval: async () => ({ status: "pending" }),
      decideApproval: async (r: any) => { decided.push(r); return r; },
    };
    let reminders = 0;
    const out = await awaitApproval(broker, { sessionId: "s", slotId: 1, tool: "Bash", title: "x", input: {} }, () => true, 10, () => reminders++);
    expect(out).toEqual({ allowed: false, always: false, note: APPROVAL_EXPIRED_NOTE });
    expect(reminders).toBe(1);
    expect(decided[0]).toMatchObject({ id: 7, decision: "deny" });
    delete process.env.MULTIAGENTS_APPROVAL_REMIND_MS; delete process.env.MULTIAGENTS_APPROVAL_EXPIRE_MS;
  });
});
