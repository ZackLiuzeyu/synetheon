/**
 * The real CLIs as one team, on their cheapest models: Claude (haiku), Codex (gpt-6-luna, low
 * effort) and Gemini through Antigravity (gemini-3.8-flash-low), through a real broker and the
 * web dashboard. A small job that needs all three: Writer (Claude) asks Scout (Gemini) for a
 * three-word motto, writes it to motto.txt, asks Checker (Codex) to verify the file, and reports
 * to the person.
 *
 * Runs only with MULTIAGENTS_LIVE_TESTS=1 (costs a little of each subscription; uses your
 * sign-ins and your proxy setting in ~/.multiagents/settings.json). Your own dashboard and
 * sessions are not touched: this runs its own broker, dashboard and database.
 */
import { test, expect, beforeAll, afterAll, describe } from "bun:test";
import * as fs from "node:fs";
import * as os from "node:os";
import * as path from "node:path";

const LIVE = process.env.MULTIAGENTS_LIVE_TESTS === "1";
const BROKER_PORT = 17971;
const DASHBOARD_PORT = 17972;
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
    await Bun.sleep(2000);
  }
  throw new Error("waitFor timed out");
}

beforeAll(async () => {
  if (!LIVE) return;
  tmpDir = fs.mkdtempSync(path.join(os.tmpdir(), "live-team-"));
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
  if (process.env.DEBUG_LIVE_TEAM) console.log(fs.readFileSync(path.join(tmpDir, "dashboard.log"), "utf-8").slice(-12000));
  dashboardProc?.kill();
  brokerProc?.kill();
  await Bun.sleep(500);
  fs.rmSync(tmpDir, { recursive: true, force: true });
});

describe.skipIf(!LIVE)("live: Claude + Codex + Gemini on their cheapest models", () => {
  test("they cooperate on a small job and report to the person", async () => {
    const dir = path.join(tmpDir, "proj");
    fs.mkdirSync(dir, { recursive: true });
    const r = await api("team/create", {
      project_dir: dir, session_name: "Live trio",
      goal: "Put a three-word team motto in motto.txt, verified by a second agent.",
      agents: [
        {
          agent_type: "claude", name: "Writer", role: "Writer", model: "haiku", effort: "low",
          initial_task: "1) Ask your teammate Scout (send_message) for a three-word motto about teamwork, then end your turn and wait for the answer. 2) When it arrives, write exactly that motto (one line) to motto.txt in the project folder. 3) Ask your teammate Checker (send_message) to verify motto.txt, and wait. 4) When Checker answers OK, send the person (to_id \"human\") the message: DONE: <the motto>. Then call signal_done. Keep everything short.",
        },
        {
          agent_type: "gemini", name: "Scout", role: "Researcher", model: "gemini-3.8-flash-low",
          initial_task: "Wait for Writer to ask you for a motto (end your turn now). When asked, reply to Writer with send_message: exactly three words, nothing else. Then end your turn.",
        },
        {
          agent_type: "codex", name: "Checker", role: "QA Engineer", model: "gpt-6-luna", effort: "low",
          initial_task: "Wait for Writer to ask you to verify motto.txt. Then read motto.txt in the project folder and reply to Writer with send_message: \"OK <the content>\" if it is exactly three words on one line, else \"BAD <why>\". Then call signal_done. Do not edit any file.",
        },
      ],
      workflow: {},
    });
    expect(r).toMatchObject({ ok: true });
    const sid = r.result.data.session_id;
    const slots = await post("/slots/list", { session_id: sid }) as any[];
    const id = (name: string) => slots.find((s) => s.display_name === name)!.id as number;

    const started = Date.now();
    const done = await waitFor(async () => {
      const log = await post("/message-log", { session_id: sid, limit: 300 }) as any[];
      return log.find((m) => m.to_id === "human" && m.from_slot_id === id("Writer") && /DONE:/i.test(m.text));
    }, 12 * 60_000);
    const log = await post("/message-log", { session_id: sid, limit: 300 }) as any[];
    const summary = log.filter((m) => m.from_slot_id).map((m) => `${slots.find((s) => s.id === m.from_slot_id)?.display_name} → ${m.to_slot_id ? slots.find((s) => s.id === m.to_slot_id)?.display_name : m.to_id}: ${String(m.text).slice(0, 120)}`);
    console.log(`Finished in ${Math.round((Date.now() - started) / 1000)}s\n` + summary.join("\n"));

    // Each vendor did its part, through the team channel
    expect(log.some((m) => m.from_slot_id === id("Scout") && m.to_slot_id === id("Writer"))).toBe(true);
    expect(log.some((m) => m.from_slot_id === id("Checker") && m.to_slot_id === id("Writer") && /OK/.test(m.text))).toBe(true);
    const motto = fs.readFileSync(path.join(dir, "motto.txt"), "utf-8").trim();
    expect(motto.split(/\s+/).length).toBe(3);
    expect(done.text).toContain(motto.replace(/[.!]$/, "").split(/\s+/)[0]!);

    const usage = (await post("/slots/list", { session_id: sid }) as any[]).map((s) => `${s.display_name} (${s.agent_type}): in ${s.input_tokens}, out ${s.output_tokens}`);
    console.log(usage.join("\n"));
    await api("session/end", { session_id: sid });
  }, 15 * 60_000);
});
