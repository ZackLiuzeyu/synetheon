/**
 * The real Antigravity CLI (`agy`) as a team member, through a real broker and the web dashboard:
 * it reports to the person through the team tools, ends its turn, gets the person's question as
 * its next turn and answers it in the same conversation.
 *
 * Runs only with MULTIAGENTS_LIVE_TESTS=1 (costs Antigravity quota; uses your agy sign-in).
 * MULTIAGENTS_ANTIGRAVITY_MODEL picks the model (default: the cheapest, gemini-3.8-flash-low).
 */
import { test, expect, beforeAll, afterAll, describe } from "bun:test";
import * as fs from "node:fs";
import * as os from "node:os";
import * as path from "node:path";

const LIVE = process.env.MULTIAGENTS_LIVE_TESTS === "1";
const BROKER_PORT = 17961;
const DASHBOARD_PORT = 17962;
const BROKER_URL = `http://127.0.0.1:${BROKER_PORT}`;
const DASHBOARD_URL = `http://127.0.0.1:${DASHBOARD_PORT}`;

let brokerProc: import("bun").Subprocess | null = null;
let dashboardProc: import("bun").Subprocess | null = null;
let tmpDir = "";

async function post(p: string, body: unknown): Promise<any> {
  return (await fetch(`${BROKER_URL}${p}`, { method: "POST", headers: { "Content-Type": "application/json" }, body: JSON.stringify(body) })).json();
}
async function api(action: string, body?: unknown): Promise<{ status: number; ok: boolean; result?: any; error?: string }> {
  const res = await fetch(`${DASHBOARD_URL}/api/${action}`, body === undefined ? {} : { method: "POST", headers: { "Content-Type": "application/json" }, body: JSON.stringify(body) });
  return { status: res.status, ...(await res.json()) as any };
}
async function waitFor<T>(fn: () => Promise<T | null | undefined | false>, timeoutMs: number): Promise<T> {
  const deadline = Date.now() + timeoutMs;
  while (Date.now() < deadline) {
    const v = await fn();
    if (v) return v;
    await Bun.sleep(1000);
  }
  throw new Error("waitFor timed out");
}
const toHuman = async (sid: string, slotId: number) =>
  ((await post("/message-log", { session_id: sid, limit: 200 })) as any[]).filter((m) => m.to_id === "human" && m.from_slot_id === slotId).map((m) => String(m.text));

beforeAll(async () => {
  if (!LIVE) return;
  // The real HOME: agy needs its sign-in. The broker and dashboard run on their own ports and DB.
  tmpDir = fs.mkdtempSync(path.join(os.tmpdir(), "live-gemini-"));
  const env = { ...process.env, MULTIAGENTS_PORT: String(BROKER_PORT), MULTIAGENTS_DB: path.join(tmpDir, "peers.db") };
  brokerProc = Bun.spawn(["bun", new URL("../broker.ts", import.meta.url).pathname], { env, stdout: "ignore", stderr: "ignore" });
  await waitFor(async () => (await fetch(`${BROKER_URL}/health`).catch(() => null))?.ok, 15_000);
  dashboardProc = Bun.spawn(["bun", new URL("../dashboard/server.ts", import.meta.url).pathname], {
    env: { ...env, MULTIAGENTS_WEB_PORT: String(DASHBOARD_PORT), MULTIAGENTS_NO_OPEN: "1", MULTIAGENTS_NO_DASHBOARD: "1" },
    stdout: "ignore", stderr: Bun.file(path.join(tmpDir, "dashboard.log")),
  });
  await waitFor(async () => (await fetch(DASHBOARD_URL).catch(() => null))?.ok, 15_000);
}, 40_000);

afterAll(async () => {
  if (!LIVE) return;
  if (process.env.DEBUG_LIVE_GEMINI) console.log(fs.readFileSync(path.join(tmpDir, "dashboard.log"), "utf-8").slice(-8000));
  dashboardProc?.kill();
  brokerProc?.kill();
  await Bun.sleep(300);
  fs.rmSync(tmpDir, { recursive: true, force: true });
});

describe.skipIf(!LIVE)("live: Antigravity (agy) in a team", () => {
  test("reports through the team tools, sleeps, is woken by a question and answers it in the same conversation", async () => {
    const dir = path.join(tmpDir, "proj");
    fs.mkdirSync(dir, { recursive: true });
    const r = await api("team/create", {
      project_dir: dir, session_name: "Live Gemini",
      agents: [{
        agent_type: "gemini", name: "Scout", role: "Researcher", model: process.env.MULTIAGENTS_ANTIGRAVITY_MODEL ?? "gemini-3.8-flash-low",
        initial_task: "This is a connectivity check, no project work. Send the person (to_id \"human\") exactly the message: READY. Then end your turn and wait; the person will ask you a question.",
      }],
      workflow: {},
    });
    expect(r).toMatchObject({ ok: true });
    const sid = r.result.data.session_id;
    const [slot] = await post("/slots/list", { session_id: sid });

    await waitFor(async () => (await toHuman(sid, slot.id)).some((t) => /READY/i.test(t)), 240_000);
    const conversation = await waitFor(async () => JSON.parse((await post("/slots/get", { id: slot.id })).context_snapshot ?? "{}").gemini_conversation_id as string, 30_000);

    // Its turn ends instead of polling: the live view goes idle
    await waitFor(async () => {
      const live = await (await fetch(`${DASHBOARD_URL}/api/live?session_id=${encodeURIComponent(sid)}`)).json().catch(() => null) as any;
      return !live?.result?.[slot.id]?.busy;
    }, 180_000);

    const sent = await api("messages/send", { session_id: sid, slot_id: slot.id, text: "Question: what is 6 times 7? Reply to me (to_id \"human\") with just the number." });
    expect(sent).toMatchObject({ ok: true });
    await waitFor(async () => (await toHuman(sid, slot.id)).some((t) => /\b42\b/.test(t)), 240_000);

    // The wake-up continued the same conversation, and its tokens were counted
    const after = await post("/slots/get", { id: slot.id });
    expect(JSON.parse(after.context_snapshot ?? "{}").gemini_conversation_id).toBe(conversation);
    expect(after.input_tokens).toBeGreaterThan(0);
    await api("session/end", { session_id: sid });
  }, 600_000);
});
