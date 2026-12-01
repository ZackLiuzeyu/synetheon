import { test, expect, beforeAll, afterAll } from "bun:test";
import * as fs from "node:fs";
import * as os from "node:os";
import * as path from "node:path";
import { termOpen, termMessage, termClose, type TermData } from "../dashboard/terminal.ts";

let dir: string;
let server: ReturnType<typeof Bun.serve>;
const procs: TermData[] = [];

beforeAll(() => {
  dir = fs.realpathSync(fs.mkdtempSync(path.join(os.tmpdir(), "synetheon-term-")));
  process.env.SHELL = "/bin/sh"; // quick, no personal profile
  server = Bun.serve({
    port: 0,
    fetch(req, srv) {
      const data: TermData = { kind: "term", cwd: dir, cols: 80, rows: 24 };
      procs.push(data);
      return srv.upgrade(req, { data } as any) ? undefined : new Response("no", { status: 400 });
    },
    websocket: {
      open: (ws) => termOpen(ws as any),
      message: (ws, m) => termMessage(ws as any, m as any),
      close: (ws) => termClose(ws as any),
    },
  });
});

afterAll(() => {
  server.stop(true);
  fs.rmSync(dir, { recursive: true, force: true });
});

/** Open a terminal; collect its output as text. */
function connect() {
  const ws = new WebSocket(`ws://127.0.0.1:${server.port}/`);
  ws.binaryType = "arraybuffer";
  const state = { out: "", exit: null as null | number, closed: false };
  const dec = new TextDecoder();
  ws.onmessage = (e) => {
    if (typeof e.data === "string") { const m = JSON.parse(e.data); if (m.t === "exit") state.exit = m.code; }
    else state.out += dec.decode(new Uint8Array(e.data as ArrayBuffer), { stream: true });
  };
  ws.onclose = () => { state.closed = true; };
  const opened = new Promise((r) => (ws.onopen = r));
  const until = async (pred: () => boolean, ms = 8000) => {
    const t0 = Date.now();
    while (!pred()) { if (Date.now() - t0 > ms) throw new Error(`timeout; output so far: ${JSON.stringify(state.out.slice(-300))}`); await Bun.sleep(30); }
  };
  const type = (s: string) => ws.send(JSON.stringify({ t: "i", d: s }));
  return { ws, state, opened, until, type };
}

test("a shell in the folder: commands run and their output streams back", async () => {
  const t = connect();
  await t.opened;
  t.type("pwd; echo marker_$((40+2))\r");
  await t.until(() => t.state.out.includes("marker_42"));
  expect(t.state.out).toContain(dir);
  t.ws.close();
});

test("resize reaches the terminal", async () => {
  const t = connect();
  await t.opened;
  t.ws.send(JSON.stringify({ t: "r", c: 123, r: 41 }));
  await Bun.sleep(100);
  t.type("stty size\r");
  await t.until(() => t.state.out.includes("41 123"));
  t.ws.close();
});

test("exiting the shell reports it and closes the socket", async () => {
  const t = connect();
  await t.opened;
  t.type("exit 3\r");
  await t.until(() => t.state.closed);
  expect(t.state.exit).toBe(3);
});

test("closing the socket ends the shell", async () => {
  const t = connect();
  await t.opened;
  t.type("echo ready\r");
  await t.until(() => t.state.out.includes("ready"));
  const data = procs.at(-1)!;
  t.ws.close();
  const t0 = Date.now();
  while (data.proc!.exitCode === null && data.proc!.signalCode === null && Date.now() - t0 < 5000) await Bun.sleep(50);
  expect(data.proc!.exitCode !== null || data.proc!.signalCode !== null).toBe(true);
});
