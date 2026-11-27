/**
 * Gemini (Antigravity `agy`) end to end, through a real broker and the web dashboard, with
 * tests/fakes/fake-agy.ts standing in for the CLI (its output shapes are recorded from agy).
 *
 * Default — a long-lived agy stream session (AgyDriver):
 *   - one process for the whole conversation; messages from the person or teammates are written
 *     to it as turns (no relaunch); its tokens are counted per turn (agy reports cumulative ones)
 *   - an interrupt or a model change restarts agy on the SAME conversation; so does a crash
 *   - it reaches the team through the project's .agents/mcp_config.json → the real team-tools
 *     server in driver mode; its prompt says to end its turn to wait and to use call_mcp_tool
 *   - with the proxy setting on, it gets the proxy but reaches the broker directly
 *   - a model agy rejects shows its reason in the activity timeline
 * One-shot fallback (MULTIAGENTS_AGY_ONESHOT=1) — one agy process per turn:
 *   - a finished turn is standby, not a crash; a message wakes it into the same conversation
 */
import { test, expect, beforeAll, afterAll, describe } from "bun:test";
import * as fs from "node:fs";
import * as os from "node:os";
import * as path from "node:path";

const FAKE_AGY = new URL("./fakes/fake-agy.ts", import.meta.url).pathname;

type AgyLog =
  | { kind: "start"; argv: string[]; resumed: string | null; conversation: string; proxy: string | null; stream: boolean }
  | { kind: "turn"; conversation: string; prompt: string };

async function waitFor<T>(fn: () => Promise<T | null | undefined | false>, timeoutMs = 15_000): Promise<T> {
  const deadline = Date.now() + timeoutMs;
  while (Date.now() < deadline) {
    const v = await fn();
    if (v) return v;
    await Bun.sleep(200);
  }
  throw new Error("waitFor timed out");
}

/** A broker + dashboard pair with fake agy, in a throwaway HOME. */
function stack(brokerPort: number, dashboardPort: number, extraEnv: Record<string, string> = {}) {
  const BROKER_URL = `http://127.0.0.1:${brokerPort}`;
  const DASHBOARD_URL = `http://127.0.0.1:${dashboardPort}`;
  const s = {
    tmpDir: "",
    agyLog: "",
    brokerPort,
    brokerProc: null as import("bun").Subprocess | null,
    dashboardProc: null as import("bun").Subprocess | null,
    entries: (): AgyLog[] => (fs.existsSync(s.agyLog) ? fs.readFileSync(s.agyLog, "utf-8").trim().split("\n").filter(Boolean).map((l) => JSON.parse(l)) : []),
    starts: () => s.entries().filter((e): e is Extract<AgyLog, { kind: "start" }> => e.kind === "start"),
    turns: () => s.entries().filter((e): e is Extract<AgyLog, { kind: "turn" }> => e.kind === "turn"),
    post: async (p: string, body: unknown): Promise<any> =>
      (await fetch(`${BROKER_URL}${p}`, { method: "POST", headers: { "Content-Type": "application/json" }, body: JSON.stringify(body) })).json(),
    api: async (action: string, body?: unknown): Promise<{ status: number; ok: boolean; result?: any; error?: string }> => {
      const res = await fetch(`${DASHBOARD_URL}/api/${action}`, body === undefined ? {} : { method: "POST", headers: { "Content-Type": "application/json" }, body: JSON.stringify(body) });
      return { status: res.status, ...(await res.json()) as any };
    },
    activity: async (sid: string) => ((await (await fetch(`${DASHBOARD_URL}/api/activity?session_id=${encodeURIComponent(sid)}`)).json()) as any).result as any[],
    toHuman: async (sid: string, slotId: number) =>
      ((await s.post("/message-log", { session_id: sid, limit: 200 })) as any[]).filter((m) => m.to_id === "human" && m.from_slot_id === slotId).map((m) => m.text as string),
    slot: async (slotId: number) => s.post("/slots/get", { id: slotId }),
    snapshot: async (slotId: number) => JSON.parse((await s.post("/slots/get", { id: slotId })).context_snapshot ?? "{}"),
    /** Creates a session with one Gemini agent and returns its ids */
    team: async (name: string, task: string, extra: Record<string, unknown> = {}) => {
      const dir = path.join(s.tmpDir, name.replace(/\W+/g, "-").toLowerCase());
      fs.mkdirSync(dir, { recursive: true });
      const r = await s.api("team/create", {
        project_dir: dir, session_name: name,
        agents: [{ agent_type: "gemini", name: "Scout", role: "Researcher", initial_task: task, ...extra }],
        workflow: {},
      });
      expect(r).toMatchObject({ ok: true });
      const sid = r.result.data.session_id as string;
      const [slot] = await s.post("/slots/list", { session_id: sid });
      return { sid, slotId: slot.id as number, dir };
    },
    async start() {
      s.tmpDir = fs.mkdtempSync(path.join(os.tmpdir(), "gemini-agent-"));
      // Like the real agy, the fake keeps its state under ~/.gemini: the project sandbox lets it write there
      const agyHome = path.join(s.tmpDir, ".gemini", "fake-agy");
      fs.mkdirSync(agyHome, { recursive: true });
      s.agyLog = path.join(agyHome, "agy.log");
      fs.chmodSync(FAKE_AGY, 0o755);
      const env = {
        ...process.env,
        HOME: s.tmpDir,
        MULTIAGENTS_PORT: String(brokerPort),
        MULTIAGENTS_DB: path.join(s.tmpDir, "peers.db"),
        MULTIAGENTS_ANTIGRAVITY_PATH: FAKE_AGY,
        FAKE_AGY_LOG: s.agyLog,
        FAKE_AGY_LINGER_MS: "1500",
        FAKE_AGY_STATE: path.join(agyHome, "conversations"),
        // Sweep dead peers quickly: once agy exits its peer disappears, as it does in real use
        MULTIAGENTS_CLEANUP_INTERVAL_MS: "500",
        ...extraEnv,
      };
      s.brokerProc = Bun.spawn(["bun", new URL("../broker.ts", import.meta.url).pathname], { env, stdout: "ignore", stderr: "ignore" });
      await waitFor(async () => (await fetch(`${BROKER_URL}/health`).catch(() => null))?.ok);
      s.dashboardProc = Bun.spawn(["bun", new URL("../dashboard/server.ts", import.meta.url).pathname], {
        env: { ...env, MULTIAGENTS_WEB_PORT: String(dashboardPort), MULTIAGENTS_NO_OPEN: "1", MULTIAGENTS_NO_DASHBOARD: "1" },
        stdout: "ignore", stderr: Bun.file(path.join(s.tmpDir, "dashboard.log")),
      });
      await waitFor(async () => (await fetch(DASHBOARD_URL).catch(() => null))?.ok);
    },
    async stop() {
      if (process.env.DEBUG_GEMINI_AGENT) {
        console.log(fs.readFileSync(path.join(s.tmpDir, "dashboard.log"), "utf-8").slice(-6000));
        for (const ext of [".err", ".tools"]) {
          if (fs.existsSync(`${s.agyLog}${ext}`)) console.log(`fake agy ${ext}:\n` + fs.readFileSync(`${s.agyLog}${ext}`, "utf-8").slice(-4000));
        }
      }
      s.dashboardProc?.kill();
      s.brokerProc?.kill();
      await Bun.sleep(200);
      fs.rmSync(s.tmpDir, { recursive: true, force: true });
    },
  };
  return s;
}

describe("Gemini as an agy stream session (default)", () => {
  const s = stack(17951, 17952);
  beforeAll(() => s.start(), 30_000);
  afterAll(() => s.stop());

  let sid = "";
  let slotId = 0;
  let conv = "";

  test("starts one agy session, works through the team tools and waits idle", async () => {
    ({ sid, slotId } = await s.team("Stream Team", "FAKE_GREET find three papers"));
    await waitFor(async () => (await s.toHuman(sid, slotId)).includes("hello from gemini"), 40_000);

    const [start] = s.starts();
    expect(start!.stream).toBe(true);
    expect(start!.resumed).toBeNull();
    expect(start!.argv).toEqual(expect.arrayContaining(["--dangerously-skip-permissions", "--input-format", "stream-json", "-p="]));
    // The prompt fits how agy works: end the turn to wait, team tools via call_mcp_tool
    const [first] = s.turns();
    expect(first!.prompt).toContain("END YOUR TURN");
    expect(first!.prompt).toContain("arrive as your next turn");
    expect(first!.prompt).toContain('call_mcp_tool (ServerName "multiagents-peer")');
    expect(first!.prompt).not.toContain("call check_messages every 10 seconds");

    conv = await waitFor(async () => (await s.snapshot(slotId)).gemini_conversation_id as string | undefined);
    expect(conv).toBe(start!.conversation);

    // Team-tool steps and the reply appear in the activity timeline; the turn ends
    const steps = await waitFor(async () => {
      const list = await s.activity(sid);
      return list.some((e) => e.kind === "turn_end" && e.slot_id === slotId) ? list : null;
    });
    const titles = steps.filter((e) => e.kind === "tool_call").map((e) => e.title);
    expect(titles).toEqual(expect.arrayContaining(["Team: set_summary", "Team: send_message"]));
    expect(steps.some((e) => e.kind === "text" && /Turn done/.test(e.detail ?? ""))).toBe(true);

    // Idle, not restarted, still connected
    await Bun.sleep(3_000);
    expect(s.starts().length).toBe(1);
    expect((await s.slot(slotId)).status).toBe("connected");
    const tokens = await waitFor(async () => {
      const sl = await s.slot(slotId);
      return sl.output_tokens >= 10 ? sl : null;
    });
    expect(tokens.input_tokens).toBe(100);
  }, 60_000);

  test("the person's message becomes its next turn in the same session; tokens are counted per turn", async () => {
    expect(await s.api("messages/send", { session_id: sid, slot_id: slotId, text: "MEMORY? and PING" })).toMatchObject({ ok: true });
    const replies = await waitFor(async () => {
      const t = await s.toHuman(sid, slotId);
      return t.some((x) => x.startsWith("PONG ")) && t.some((x) => x.startsWith("REMEMBER")) ? t : null;
    }, 30_000);
    expect(replies).toContain(`PONG ${conv}`);
    expect(replies).toContain("REMEMBER first-task");
    expect(s.starts().length).toBe(1); // no relaunch
    expect(s.turns().at(-1)!.prompt).toContain("[Teammate messages]");
    // agy reports cumulative usage (200 after two turns): counted once each, not 100 + 200
    await waitFor(async () => (await s.slot(slotId)).output_tokens >= 20);
    expect((await s.slot(slotId)).input_tokens).toBe(200);
  }, 45_000);

  test("messages sent while it is mid-turn are answered after that turn, not lost", async () => {
    await s.api("messages/send", { session_id: sid, slot_id: slotId, text: "PING-A" });
    await Bun.sleep(400);
    await s.api("messages/send", { session_id: sid, slot_id: slotId, text: "PING-B" });
    const t0 = Date.now();
    await waitFor(async () => {
      const t = await s.toHuman(sid, slotId);
      return t.some((x) => x.startsWith("PONG-A")) && t.some((x) => x.startsWith("PONG-B"));
    }, 30_000);
    expect(Date.now() - t0).toBeLessThan(20_000);
    expect(s.starts().length).toBe(1);
  }, 45_000);

  test("an interrupt stops the running turn by restarting agy on the same conversation", async () => {
    await Bun.sleep(2_000);
    const before = s.starts().length;
    await s.api("messages/send", { session_id: sid, slot_id: slotId, text: "SLOW20000 PING-long" });
    await Bun.sleep(4_000); // that turn is running (20s)
    expect((await s.api("messages/send", { session_id: sid, slot_id: slotId, text: "PING-urgent", interrupt: true })).ok).toBe(true);
    const t0 = Date.now();
    await waitFor(async () => (await s.toHuman(sid, slotId)).includes(`PONG-urgent ${conv}`), 30_000);
    expect(Date.now() - t0).toBeLessThan(15_000); // not after the 20s turn
    const restarted = s.starts().slice(before);
    expect(restarted.length).toBe(1);
    expect(restarted[0]!.resumed).toBe(conv);
  }, 45_000);

  test("a teammate's message reaches it within seconds and it answers the teammate", async () => {
    const mate = await s.post("/slots/create", { session_id: sid, agent_type: "claude", display_name: "Lead", role: "Tech Lead" });
    const sleeper = Bun.spawn(["sleep", "600"], { stdout: "ignore", stderr: "ignore" });
    try {
      const peer = await s.post("/register", { agent_type: "claude", pid: sleeper.pid, cwd: s.tmpDir, git_root: null, tty: null, summary: "", session_id: sid, slot_id: mate.id });
      await s.post("/send-message", { from_id: peer.id, to_slot_id: slotId, text: "PING-mate", msg_type: "chat", session_id: sid });
      const sentAt = Date.now();
      const reply = await waitFor(async () => {
        const log = (await s.post("/message-log", { session_id: sid, limit: 300 })) as any[];
        return log.find((m) => m.from_slot_id === slotId && m.to_id === peer.id && String(m.text).startsWith("PONG-mate"));
      }, 30_000);
      expect(reply.text).toBe(`PONG-mate ${conv}`);
      expect(Date.now() - sentAt).toBeLessThan(15_000);
    } finally {
      sleeper.kill();
    }
  }, 45_000);

  test("a model change restarts agy on the same conversation with the new model", async () => {
    await Bun.sleep(2_000); // let the previous turn finish: the model is switched while it is idle
    expect((await s.api("agents/settings", { session_id: sid, slot_id: slotId, model: "gemini-3.8-flash-low" })).ok).toBe(true);
    const restarted = await waitFor(async () => s.starts().find((e) => e.argv.includes("gemini-3.8-flash-low")), 20_000);
    expect(restarted.resumed).toBe(conv);
    expect(restarted.conversation).toBe(conv);
    // and it still answers, in that conversation
    await s.api("messages/send", { session_id: sid, slot_id: slotId, text: "PING-model" });
    await waitFor(async () => (await s.toHuman(sid, slotId)).includes(`PONG-model ${conv}`), 30_000);
  }, 60_000);

  test("if agy dies it is brought back into the same conversation", async () => {
    const before = s.starts().length;
    // The running agy: the fake with this conversation on its command line (it was restarted with --conversation)
    const ps = Bun.spawnSync(["pgrep", "-f", `fake-agy.ts.*--conversation ${conv}`]).stdout.toString().trim();
    const agyPids = ps.split("\n").filter(Boolean).map(Number);
    expect(agyPids.length).toBeGreaterThan(0);
    for (const p of agyPids) process.kill(p, "SIGKILL");
    await s.api("messages/send", { session_id: sid, slot_id: slotId, text: "PING-back" });
    await waitFor(async () => (await s.toHuman(sid, slotId)).includes(`PONG-back ${conv}`), 45_000);
    const again = s.starts().slice(before);
    expect(again.length).toBeGreaterThanOrEqual(1);
    expect(again.every((e) => e.resumed === conv)).toBe(true);
  }, 60_000);

  test("with the proxy on, agents get it but still reach the team on 127.0.0.1 directly", async () => {
    // Any listening port will do as the "proxy" (the fake does not use it); the broker's is open
    const on = await s.api("proxy/save", { enabled: true, port: s.brokerPort });
    expect(on.result).toMatchObject({ enabled: true, port: s.brokerPort, listening: true });
    expect((await s.api("proxy/get")).result).toEqual({ enabled: true, port: s.brokerPort });

    const before = s.starts().length;
    const t = await s.team("Proxy", "FAKE_GREET");
    await waitFor(async () => (await s.toHuman(t.sid, t.slotId)).includes("hello from gemini"), 40_000);
    expect(s.starts()[before]!.proxy).toBe(`http://127.0.0.1:${s.brokerPort}`);

    const closed = await s.api("proxy/save", { enabled: true, port: 1 });
    expect(closed.result).toMatchObject({ listening: false, warning: expect.stringContaining("Nothing is listening") });
    expect((await s.api("proxy/save", { enabled: true, port: 70000 })).status).toBe(400);
    const off = await s.api("proxy/save", { enabled: false, port: 3067 });
    expect(off.result).toMatchObject({ enabled: false, listening: null });
  }, 60_000);

  test("a model agy rejects shows why in the activity timeline", async () => {
    const t = await s.team("Bad model", "anything", { model: "gemini-2.5-pro" });
    const err = await waitFor(async () => (await s.activity(t.sid)).find((e) => /not recognized/.test(e.detail ?? "")), 30_000);
    expect(err.detail).toContain("gemini-2.5-pro is not recognized");
  }, 45_000);
});

describe("Gemini one turn per process (MULTIAGENTS_AGY_ONESHOT=1)", () => {
  const s = stack(17953, 17954, { MULTIAGENTS_AGY_ONESHOT: "1" });
  beforeAll(() => s.start(), 30_000);
  afterAll(() => s.stop());

  test("a finished turn is standby; a message wakes it into the same conversation", async () => {
    const { sid, slotId } = await s.team("Oneshot", "FAKE_GREET start");
    await waitFor(async () => (await s.toHuman(sid, slotId)).includes("hello from gemini"), 40_000);
    const conv = await waitFor(async () => (await s.snapshot(slotId)).gemini_conversation_id as string | undefined);
    expect(s.turns()[0]!.prompt).toContain("You are restarted automatically, in this same conversation");

    // Exiting 0 after its turn is not a reason to restart it
    await Bun.sleep(4_000);
    expect(s.starts().length).toBe(1);

    expect(await s.api("messages/send", { session_id: sid, slot_id: slotId, text: "MEMORY? and PING" })).toMatchObject({ ok: true });
    await waitFor(async () => {
      const t = await s.toHuman(sid, slotId);
      return t.includes(`PONG ${conv}`) && t.includes("REMEMBER first-task");
    }, 45_000);
    expect(s.starts()[1]!.resumed).toBe(conv);
    expect(s.starts()[1]!.stream).toBe(false);
  }, 90_000);
});
