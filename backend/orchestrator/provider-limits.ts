// ============================================================================
// Synetheon — an agent's own plan ran out (Codex / Claude / Gemini usage limits)
// ============================================================================
// When a CLI refuses turns because the person's subscription hit its limit, every
// retry fails the same way. Without this, the delivery loop re-sent the agent's
// messages every few seconds (hundreds of failed turns) and nobody was told. The
// runtime pauses the agent instead, tells the person and the team, and resumes it
// when the limit resets.
// ============================================================================

export interface ProviderLimit {
  /** What to tell the person, e.g. "Codex usage limit reached — resumes at 14:32" */
  message: string;
  /** When the agent can work again (epoch ms); null when the CLI did not say */
  resumeAt: number | null;
}

/** Usage-limit wording of the CLIs (not ordinary errors, which are retried as before). */
const LIMIT_RE = new RegExp([
  "usage ?limit",                 // Codex "You've hit your usage limit", usageLimitExceeded
  "hit your (?:[\\w-]+ )?limit",  // Claude "You've hit your limit · resets 3pm", "hit your 5-hour limit"
  "limit reached",                // Claude "5-hour limit reached", "Claude AI usage limit reached"
  "rate[_ ]?limit(ed)? exceeded",
  "quota (exceeded|exhausted)",   // Gemini / agy
  "resource[_ ]?exhausted",
  "exceeded your current quota",
  "insufficient[_ ]quota",
  "credit balance is too low",
].join("|"), "i");

/** When no reset time is given, try again after this long. */
export const DEFAULT_LIMIT_WAIT_MS = 30 * 60_000;

/**
 * Recognise a usage-limit error and work out when it resets. `now` is the local clock (the
 * times the CLIs print, "2:32 PM" / "3pm", are in the person's local time zone).
 */
export function providerLimitOf(text: string | null | undefined, agentLabel: string, now = new Date()): ProviderLimit | null {
  if (!text || !LIMIT_RE.test(text)) return null;
  const resumeAt = resetTime(text, now);
  const when = resumeAt === null ? "" : ` — resumes at ${clock(new Date(resumeAt), now)}`;
  return { message: `${agentLabel} usage limit reached${when}`, resumeAt };
}

function resetTime(text: string, now: Date): number | null {
  // Claude's machine form: "Claude AI usage limit reached|1764500000"
  const epoch = /limit reached\|(\d{10,13})/i.exec(text);
  if (epoch) {
    const n = Number(epoch[1]);
    return n < 1e12 ? n * 1000 : n;
  }
  // "try again in 5 minutes", "retry after 30 seconds", "in 2 hours"
  const rel = /(?:try again|retry|resets?|available)\s+(?:in|after)\s+(\d+(?:\.\d+)?)\s*(second|sec|s|minute|min|m|hour|hr|h)\w*/i.exec(text);
  if (rel) {
    const n = Number(rel[1]);
    const unit = rel[2]!.toLowerCase();
    const ms = unit.startsWith("h") ? n * 3_600_000 : unit.startsWith("m") ? n * 60_000 : n * 1000;
    return now.getTime() + ms;
  }
  // "try again at 2:32 PM", "resets 3pm", "resets at 15:00", optionally a date "Dec 1"
  const at = /(?:try again at|resets?(?: at)?|available at|until)\s+(?:([A-Z][a-z]{2,8}\.? \d{1,2}(?:st|nd|rd|th)?,?\s*(?:at\s+)?))?(\d{1,2})(?::(\d{2}))?\s*([ap]\.?m\.?)?/i.exec(text);
  if (at && (at[3] !== undefined || at[4] !== undefined)) {
    let h = Number(at[2]);
    const m = at[3] ? Number(at[3]) : 0;
    const ampm = at[4]?.toLowerCase().replace(/\./g, "");
    if (ampm === "pm" && h < 12) h += 12;
    if (ampm === "am" && h === 12) h = 0;
    if (h > 23 || m > 59) return null;
    const t = new Date(now);
    if (at[1]) {
      const d = new Date(`${at[1].replace(/(st|nd|rd|th)|,|at/g, "").trim()} ${now.getFullYear()}`);
      if (!Number.isNaN(d.getTime())) t.setFullYear(d.getFullYear(), d.getMonth(), d.getDate());
    }
    t.setHours(h, m, 0, 0);
    // A time already past today means tomorrow
    if (!at[1] && t.getTime() <= now.getTime()) t.setDate(t.getDate() + 1);
    return t.getTime();
  }
  return null;
}

function clock(d: Date, now: Date): string {
  const hm = `${String(d.getHours()).padStart(2, "0")}:${String(d.getMinutes()).padStart(2, "0")}`;
  const sameDay = d.toDateString() === now.toDateString();
  return sameDay ? hm : `${d.getMonth() + 1}/${d.getDate()} ${hm}`;
}

/** The limit to wait for: the CLI's reset time, or a default wait when it gave none. */
export function limitResumeAt(limit: ProviderLimit, now = Date.now()): number {
  return limit.resumeAt ?? now + DEFAULT_LIMIT_WAIT_MS;
}

/**
 * When the CLI's error gave no reset time: the plan windows (plan-usage.ts) say when the
 * exhausted one resets. A window at ≥ 99 % is exhausted; with several, the agent waits for the
 * last of them. Null when no window is exhausted or none has a reset time.
 */
export function resetFromWindows(windows: Array<{ usedPercent: number | null; resetsAt: number | null }>, now = Date.now()): number | null {
  const exhausted = windows.filter((w) => (w.usedPercent ?? 0) >= 99 && w.resetsAt !== null && w.resetsAt > now);
  return exhausted.length ? Math.max(...exhausted.map((w) => w.resetsAt!)) : null;
}

/** A plan window at or above this share warns the team before the limit stops an agent. */
export const PLAN_WARN_PERCENT = 90;

/**
 * Windows about to run out, worth one warning each (per reset period): the agent can save what
 * is left for its most important work and the reviewer can move other work to teammates.
 */
export function planWarnings(
  usages: Array<{ provider: string; windows: Array<{ id: string; label: string; usedPercent: number | null; resetsAt: number | null }> }>,
  providersInTeam: Set<string>,
  alreadyWarned: Set<string>,
): Array<{ key: string; provider: string; label: string; usedPercent: number; resetsAt: number | null }> {
  const out = [];
  for (const u of usages) {
    if (!providersInTeam.has(u.provider)) continue;
    for (const w of u.windows) {
      if ((w.usedPercent ?? 0) < PLAN_WARN_PERCENT || (w.usedPercent ?? 0) >= 100) continue;   // 100 %: the limit handler takes over
      // The reported reset drifts by seconds between reads (00:59 / 01:00): key on the hour
      const key = `${u.provider}:${w.id}:${w.resetsAt === null ? "" : Math.round(w.resetsAt / 3_600_000)}`;
      if (alreadyWarned.has(key)) continue;
      out.push({ key, provider: u.provider, label: w.label, usedPercent: w.usedPercent!, resetsAt: w.resetsAt });
    }
  }
  return out;
}
