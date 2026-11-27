/**
 * AgyDriver (orchestrator/agy-driver.ts): Gemini as a long-lived agy stream session.
 * The translator is fed output recorded from the real agy; the driver runs against a minimal
 * scripted agy (one turn per stdin line, cumulative usage, --conversation honoured).
 */
import { test, expect, describe, afterAll } from "bun:test";
import * as fs from "node:fs";
import * as os from "node:os";
import * as path from "node:path";
import { AgyDriver, AgyTranslator, agyStreamArgs, agyUserLine } from "../orchestrator/agy-driver.ts";
import { claudeActivity } from "../orchestrator/activity.ts";

const dir = fs.mkdtempSync(path.join(os.tmpdir(), "agy-driver-"));
afterAll(() => fs.rmSync(dir, { recursive: true, force: true }));

describe("agy command line and input", () => {
  test("stream session flags; the prompts come from stdin", () => {
    expect(agyStreamArgs({})).toEqual(["--dangerously-skip-permissions", "--input-format", "stream-json", "--output-format", "stream-json", "-p="]);
    const a = agyStreamArgs({ model: "gemini-3.8-flash-low", conversation: "abc-123" });
    expect(a.slice(-5)).toEqual(["--model", "gemini-3.8-flash-low", "--conversation", "abc-123", "-p="]);
  });
  test("a turn is an event:user line", () => {
    expect(JSON.parse(agyUserLine("hi\nthere"))).toEqual({ event: "user", message: { role: "user", content: "hi\nthere" } });
    expect(agyUserLine("x").endsWith("\n")).toBe(true);
  });
});

describe("AgyTranslator (recorded agy output)", () => {
  const conv = "04b9286c-73f8-4def-b126-4572178254bf";
  const recorded = [
    { event: "init", conversation_id: conv, init: { cwd: "/tmp/p", tools: ["call_mcp_tool"] } },
    { event: "step_update", step_update: { conversation_id: conv, step_index: 0, state: "DONE", step_type: "user_input" } },
    { event: "step_update", step_update: { conversation_id: conv, step_index: 1, state: "ACTIVE", step_type: "tool", tool_name: "call_mcp_tool", tool_info: { name: "call_mcp_tool", parameters: { ServerName: "multiagents-peer", ToolName: "send_message", Arguments: { to_id: "human", message: "hi" } } } } },
    { event: "step_update", step_update: { conversation_id: conv, step_index: 1, state: "DONE", step_type: "tool", tool_name: "call_mcp_tool", tool_info: { name: "call_mcp_tool", output: "Message sent" } } },
    { event: "step_update", step_update: { conversation_id: conv, step_index: 2, state: "ACTIVE", step_type: "tool", tool_name: "run_command", tool_info: { parameters: { CommandLine: "ls" } } } },
    { event: "step_update", step_update: { conversation_id: conv, step_index: 2, state: "DONE", step_type: "tool", tool_name: "run_command", status: "ERROR", tool_info: { output: "denied" } } },
    { event: "step_update", step_update: { conversation_id: conv, step_index: 3, state: "ACTIVE", step_type: "agent_response", text_delta: "ONE" } },
    { event: "step_update", step_update: { conversation_id: conv, step_index: 3, state: "DONE", step_type: "agent_response", text_delta: "\n", usage: { input_tokens: 32996, output_tokens: 1 } } },
    { event: "result", result: { conversation_id: conv, status: "SUCCESS", response: "ONE\n", num_turns: 1, usage: { input_tokens: 32996, output_tokens: 1, cache_read_tokens: 0 } } },
    // second turn: agy's usage is cumulative for the process
    { event: "result", result: { conversation_id: conv, status: "SUCCESS", response: "ONE TWO\n", num_turns: 2, usage: { input_tokens: 35133, output_tokens: 3, cache_read_tokens: 30941 } } },
  ];

  const t = new AgyTranslator("gemini-3.8-flash-low");
  const events = recorded.flatMap((e) => t.translate(e));
  const tools = new Map<string, { name: string; title: string }>();
  const items = events.flatMap((e) => claudeActivity(e as any, tools));

  test("init names the session with the conversation id", () => {
    expect(events[0]).toMatchObject({ type: "system", subtype: "init", session_id: conv, model: "gemini-3.8-flash-low" });
    expect(t.conversation).toBe(conv);
  });

  test("team tools appear under Claude's MCP names, local tools under Claude's names, with results", () => {
    expect(items.filter((i) => i.kind === "tool_call").map((i) => [i.title, (i.data as { team?: boolean } | undefined)?.team])).toEqual([
      ["Team: send_message", true],
      [expect.stringContaining("ls"), false],
    ]);
    const results = items.filter((i) => i.kind === "tool_result");
    expect(results[0]).toMatchObject({ detail: "Message sent", data: { is_error: false } });
    expect(results[1]).toMatchObject({ data: { is_error: true } });
  });

  test("the reply streams as deltas and lands as one text block", () => {
    const deltas = events.filter((e) => e.type === "stream_event" && (e as any).event.type === "content_block_delta").map((e) => (e as any).event.delta.text);
    expect(deltas).toEqual(["ONE", "\n"]);
    expect(items.find((i) => i.kind === "text")?.detail).toBe("ONE\n");
  });

  test("each result carries that turn's own usage, not agy's running total", () => {
    const results = events.filter((e) => e.type === "result") as any[];
    expect(results[0].usage).toEqual({ input_tokens: 32996, output_tokens: 1, cache_read_input_tokens: 0 });
    expect(results[1].usage).toEqual({ input_tokens: 2137, output_tokens: 2, cache_read_input_tokens: 30941 });
    expect(results.every((r) => r.is_error === false)).toBe(true);
  });

  test("a failed turn says why", () => {
    const out = new AgyTranslator(undefined).translate({ event: "result", result: { status: "ERROR", error: "model x is not recognized" } });
    expect(out.map((e) => e.type)).toEqual(["assistant", "result"]);
    expect((out[1] as any).is_error).toBe(true);
    expect(claudeActivity(out[0] as any, new Map())[0]?.detail).toContain("model x is not recognized");
  });
});

// A minimal agy: one turn per stdin line (SLOW<ms> makes it slow), cumulative usage, logs every start and turn
const SCRIPT = path.join(dir, "mini-agy.ts");
const LOG = path.join(dir, "mini.log");
fs.writeFileSync(SCRIPT, `
const argv = process.argv.slice(2);
const flag = (n) => { const i = argv.indexOf(n); return i >= 0 ? argv[i + 1] : undefined; };
const conv = flag("--conversation") ?? "conv-" + crypto.randomUUID();
const fs = require("node:fs");
const log = (e) => fs.appendFileSync(${JSON.stringify(LOG)}, JSON.stringify(e) + "\\n");
log({ start: true, argv, conv });
const out = (e) => process.stdout.write(JSON.stringify(e) + "\\n");
out({ event: "init", conversation_id: conv, init: {} });
let n = 0, buf = "";
for await (const chunk of Bun.stdin.stream()) {
  buf += new TextDecoder().decode(chunk);
  const lines = buf.split("\\n"); buf = lines.pop();
  for (const line of lines) {
    if (!line.trim()) continue;
    const text = JSON.parse(line).message.content;
    n++;
    log({ turn: text, conv });
    out({ event: "step_update", step_update: { conversation_id: conv, step_index: 0, state: "DONE", step_type: "user_input" } });
    const slow = /SLOW(\\d+)/.exec(text); if (slow) await Bun.sleep(Number(slow[1]));
    out({ event: "step_update", step_update: { conversation_id: conv, step_index: 1, state: "DONE", step_type: "agent_response", text_delta: "re: " + text } });
    out({ event: "result", result: { conversation_id: conv, status: "SUCCESS", response: "re: " + text, usage: { input_tokens: 10 * n, output_tokens: n } } });
  }
}
`);
const miniLog = () => (fs.existsSync(LOG) ? fs.readFileSync(LOG, "utf-8").trim().split("\n").map((l) => JSON.parse(l)) : []);

async function until(cond: () => boolean, ms = 8000) {
  const end = Date.now() + ms;
  while (!cond()) {
    if (Date.now() > end) throw new Error("timeout");
    await Bun.sleep(25);
  }
}

describe("AgyDriver against a scripted agy", () => {
  const spawn = (opts: { model?: string } = {}) => {
    fs.rmSync(LOG, { force: true });
    const seen: string[] = [];
    return AgyDriver.spawn({ command: "bun", cwd: dir, env: process.env, model: opts.model, wrap: (argv) => ["bun", SCRIPT, ...argv.slice(1)], onConversation: (id) => seen.push(id) })
      .then((d) => ({ d, seen }));
  };

  test("turns run in order in one process; busy until the last one ends; the conversation is reported", async () => {
    const { d, seen } = await spawn();
    const results: any[] = [];
    d.onEvent((e) => { if (e.type === "result") results.push(e); });
    expect(await d.send("one")).toBe(true);
    expect(await d.send("two")).toBe(true);
    expect(d.busy).toBe(true);
    await until(() => results.length === 2);
    expect(d.busy).toBe(false);
    expect(results.map((r) => r.result)).toEqual(["re: one", "re: two"]);
    expect(results[1].usage.input_tokens).toBe(10); // 20 cumulative − 10
    expect(miniLog().filter((e) => e.start).length).toBe(1);
    expect(seen).toEqual([d.conversation!]);
    expect(await d.close()).toBe(0);
    expect(d.alive).toBe(false);
    expect(await d.send("late")).toBe(false);
  });

  test("an interrupt restarts agy on the same conversation and replays the messages queued behind the running turn", async () => {
    const { d } = await spawn();
    const results: any[] = [];
    d.onEvent((e) => { if (e.type === "result") results.push(e.result); });
    let exited = false;
    d.onExit(() => { exited = true; });
    await d.send("SLOW10000 long");
    await until(() => miniLog().some((e) => e.turn));
    const conv = miniLog()[0].conv;
    await d.send("queued behind it");
    await d.interrupt();
    await until(() => results.includes("re: queued behind it"));
    expect(results).not.toContain("re: SLOW10000 long");
    const starts = miniLog().filter((e) => e.start);
    expect(starts.length).toBe(2);
    expect(starts[1].argv).toEqual(expect.arrayContaining(["--conversation", conv]));
    expect(exited).toBe(false); // the runtime still sees one live driver
    expect(d.alive).toBe(true);
    await d.close();
  });

  test("a model change while idle restarts with the new model on the same conversation; while busy it waits for the turn", async () => {
    const { d } = await spawn({ model: "gemini-3.8-flash-low" });
    const results: string[] = [];
    d.onEvent((e) => { if (e.type === "result") results.push((e as any).result); });
    await d.send("hello");
    await until(() => results.length === 1);
    const conv = d.conversation!;
    await d.setModel("gemini-4-neon-high");
    await until(() => miniLog().filter((e) => e.start).length === 2);
    expect(miniLog().filter((e) => e.start)[1].argv).toEqual(expect.arrayContaining(["--model", "gemini-4-neon-high", "--conversation", conv]));

    await d.send("SLOW600 busy");
    await d.setModel("gemini-3.8-flash-low"); // busy: applied after the turn
    expect(miniLog().filter((e) => e.start).length).toBe(2);
    await until(() => miniLog().filter((e) => e.start).length === 3);
    expect(results).toContain("re: SLOW600 busy");
    await d.close();
  });

  test("a crash ends the driver (the runtime then relaunches the agent)", async () => {
    const { d } = await spawn();
    let code: number | null = null;
    d.onExit((c) => { code = c; });
    await until(() => miniLog().some((e) => e.start));
    d.process.kill("SIGKILL");
    await until(() => code !== null);
    expect(d.alive).toBe(false);
  });
});
