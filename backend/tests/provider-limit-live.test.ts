/**
 * End to end: a Codex agent whose plan runs out (fake app-server) is paused once instead of
 * failing turn after turn; the person and the team are told; its reset time is recorded.
 */
import { test, expect, beforeAll, afterAll } from "bun:test";
import * as fs from "node:fs";
import * as os from "node:os";
import * as path from "node:path";

const BROKER_PORT = 17951;
const DASHBOARD_PORT = 17952;
const BROKER_URL = `http://127.0.0.1:${BROKER_PORT}`;
const DASHBOARD_URL = `http://127.0.0.1:${DASHBOARD_PORT}`;
const FAKE_CODEX = new URL("./fakes/fake-codex-app-server.ts", import.meta.url).pathname;
const FAKE_CLAUDE = new URL("./fakes/fake-claude.ts", import.meta.url).pathname;

let brokerProc: import("bun").Subprocess | null = null;
let dashboardProc: import("bun").Subprocess | null = null;
let tmpDir = "";

const broker = async (p: string, body: unknown): Promise<any> =>
  (await fetch(`${BROKER_URL}${p}`, { method: "POST", headers: { "Content-Type": "application/json" }, body: JSON.stringify(body) })).json();
const api = async (action: string, body: unknown): Promise<any> =>
  (await fetch(`${DASHBOARD_URL}/api/${action}`, { method: "POST", headers: { "Content-Type": "application/json" }, body: JSON.stringify(body) })).json();
async function waitFor<T>(fn: () => Promise<T | null | undefined | false>, timeoutMs = 20_000): Promise<T> {
  const deadline = Date.now() + timeoutMs;
  while (Date.now() < deadline) {
    const v = await fn().catch(() => null);
    if (v) return v;
    await Bun.sleep(150);
  }
  throw new Error("waitFor timed out");
}

beforeAll(async () => {
  tmpDir = fs.mkdtempSync(path.join(os.tmpdir(), "provider-limit-"));
  fs.mkdirSync(path.join(tmpDir, "proj"));
  const env = { ...process.env, HOME: tmpDir, MULTIAGENTS_PORT: String(BROKER_PORT), MULTIAGENTS_DB: path.join(tmpDir, "peers.db") };
  brokerProc = Bun.spawn(["bun", new URL("../broker.ts", import.meta.url).pathname], { env, stdout: "ignore", stderr: "ignore" });
  await waitFor(async () => (await fetch(`${BROKER_URL}/health`).catch(() => null))?.ok);
  dashboardProc = Bun.spawn(["bun", new URL("../dashboard/server.ts", import.meta.url).pathname], {
    env: {
      ...env,
      MULTIAGENTS_WEB_PORT: String(DASHBOARD_PORT),
      MULTIAGENTS_NO_OPEN: "1",
      MULTIAGENTS_NO_DASHBOARD: "1",
      MULTIAGENTS_CODEX_COMMAND: `bun ${FAKE_CODEX}`,
      MULTIAGENTS_CLAUDE_COMMAND: `bun ${FAKE_CLAUDE}`,
      MULTIAGENTS_STUCK_TOOL_MS: "3000",
    },
    stdout: "ignore",
    stderr: "ignore",
  });
  await waitFor(async () => (await fetch(DASHBOARD_URL).catch(() => null))?.ok);
}, 40_000);

afterAll(() => {
  dashboardProc?.kill();
  brokerProc?.kill();
  fs.rmSync(tmpDir, { recursive: true, force: true });
});

test("a Codex agent out of plan is paused once, the person and the team are told, and its reset time is kept", async () => {
  const r = await api("team/create", {
    project_dir: path.join(tmpDir, "proj"), session_name: "Limits", workflow: { confine: false },
    agents: [
      { agent_type: "codex", name: "Writer", role: "Lead Writer", initial_task: "Write the draft. SCENARIO:usagelimit" },
      { agent_type: "claude", name: "Editor", role: "Chief Editor (Reviewer)", initial_task: "Review the draft." },
    ],
  });
  expect(r.ok).toBe(true);
  const sid = r.result.data.session_id;
  const writer = await waitFor(async () => {
    const slots = await broker("/slots/list", { session_id: sid });
    const w = slots.find((s: any) => s.display_name === "Writer");
    const snap = JSON.parse(w?.context_snapshot ?? "{}");
    return snap.provider_limit ? { ...w, snap } : null;
  }, 30_000);
  expect(writer.paused === true || writer.paused === 1).toBe(true);
  // "14:32" today, or "<month>/<day> 14:32" once that time has passed
  expect(writer.snap.provider_limit).toMatch(/^Codex usage limit reached — resumes at (\d+\/\d+ )?14:32$/);
  // (bun test runs in UTC; the dashboard computed the reset in its local time, as the message shows)
  expect(writer.snap.provider_limit_until).toBeGreaterThan(Date.now());

  const log = await broker("/message-log", { session_id: sid, limit: 100 });
  expect(log.some((m: any) => m.to_id === "human" && /Writer is paused: Codex usage limit/.test(m.text))).toBe(true);
  expect(log.some((m: any) => m.to_slot_id !== writer.id && m.from_id === "orchestrator" && /Writer is paused/.test(m.text))).toBe(true);

  // No retry storm: messages sent to the paused agent do not start new failing turns
  await api("messages/send", { session_id: sid, slot_id: writer.id, text: "Any progress?" });
  await Bun.sleep(4000);
  const items = ((await (await fetch(`${DASHBOARD_URL}/api/activity?session_id=${encodeURIComponent(sid)}&slot_id=${writer.id}&limit=500`)).json()) as any).result
    .filter((i: any) => i.slot_id === writer.id && i.title === "Turn failed");
  expect(items.length).toBeLessThanOrEqual(1);
}, 60_000);

test("a Claude agent whose 5-hour limit is reached (a 'successful' one-line reply) is paused too", async () => {
  const r = await api("team/create", {
    project_dir: path.join(tmpDir, "proj"), session_name: "Claude limit", workflow: { confine: false },
    agents: [{ agent_type: "claude", name: "Editor2", role: "Chief Editor (Reviewer)", initial_task: "Review. SCENARIO:claudelimit" }],
  });
  expect(r.ok).toBe(true);
  const sid = r.result.data.session_id;
  const ed = await waitFor(async () => {
    const slots = await broker("/slots/list", { session_id: sid });
    const e = slots.find((s: any) => s.display_name === "Editor2");
    const snap = JSON.parse(e?.context_snapshot ?? "{}");
    return snap.provider_limit ? { ...e, snap } : null;
  }, 30_000);
  expect(ed.paused === true || ed.paused === 1).toBe(true);
  expect(ed.snap.provider_limit).toMatch(/^Claude usage limit reached — resumes at (\d+\/\d+ )?14:10$/);
  const log = await broker("/message-log", { session_id: sid, limit: 50 });
  expect(log.some((m: any) => m.to_id === "human" && /Editor2 is paused: Claude usage limit/.test(m.text))).toBe(true);
}, 60_000);

test("a message to a fully paused team is held for every agent, not refused", async () => {
  const r = await api("team/create", {
    project_dir: path.join(tmpDir, "proj"), session_name: "Paused team", workflow: { confine: false },
    agents: [{ agent_type: "claude", name: "P1", role: "Lead Writer", initial_task: "Write." }, { agent_type: "claude", name: "P2", role: "Chief Editor (Reviewer)", initial_task: "Review." }],
  });
  const sid = r.result.data.session_id;
  expect((await api("session/control", { session_id: sid, action: "pause" })).ok).toBe(true);
  const sent = await api("messages/send", { session_id: sid, slot_id: "all", text: "Use the lab server from now on" });
  expect(sent.ok).toBe(true);
  const log = await broker("/message-log", { session_id: sid, limit: 50 });
  const held = log.filter((m: any) => m.text === "Use the lab server from now on");
  expect(held.length).toBe(2);
  expect(held.every((m: any) => m.held === 1 || m.held === true)).toBe(true);
}, 60_000);

test("an agent stuck in one tool call is interrupted and told why, so it can change course itself", async () => {
  const r = await api("team/create", {
    project_dir: path.join(tmpDir, "proj"), session_name: "Stuck", workflow: { confine: false },
    agents: [{ agent_type: "codex", name: "Runner", role: "Bioinformatics Analyst", initial_task: "Run the job. SCENARIO:slow:600000" }],
  });
  const sid = r.result.data.session_id;
  const told = await waitFor(async () => {
    const log = await broker("/message-log", { session_id: sid, limit: 50 });
    return log.find((m: any) => m.from_id === "orchestrator" && /without returning and your turn was interrupted/.test(m.text));
  }, 90_000);
  expect(told.text).toContain("tools/lab-wait.sh");
  // The timeline is written in batches: wait for the entry
  const entry = await waitFor(async () => {
    const items = ((await (await fetch(`${DASHBOARD_URL}/api/activity?session_id=${encodeURIComponent(sid)}&limit=500`)).json()) as any).result;
    return items.find((i: any) => /Interrupted: a tool call ran/.test(i.title));
  }, 10_000);
  expect(entry.detail).toContain("sleep");
}, 120_000);
