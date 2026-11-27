#!/usr/bin/env bun
/**
 * Stand-in for the Antigravity CLI (`agy`), for tests. Output shapes are recorded from agy (Nov 2026).
 *
 * Two modes, like the real CLI:
 *   - one-shot: `agy -p <prompt> --output-format stream-json` runs ONE turn and exits
 *   - stream:   `agy --input-format stream-json --output-format stream-json -p=` runs a turn for each
 *     `{"event":"user","message":{"content":…}}` line on stdin and exits at end of input; the
 *     `result` usage is CUMULATIVE for the process, as agy reports it
 * Both: `init` / `step_update` / `result` events carry a `conversation_id`; `--conversation <id>`
 * continues that conversation (an unknown id just starts a new one); an unknown `--model` ends with
 * a `result` of status ERROR and the reason, exit 1; team tools are reached over MCP from the
 * project's `.agents/mcp_config.json` and show up as `call_mcp_tool` steps.
 *
 * Behaviour is scripted by the turn's prompt and the messages it reads (in the prompt — pushed by
 * the orchestrator — or from check_messages):
 *   prompt contains FAKE_GREET   → send "hello from gemini" to the person
 *   a message contains PING<tag> → reply "PONG<tag> <conversation id>" to the sender
 *   a message contains MEMORY?   → reply whether this conversation's first prompt had FAKE_GREET
 *   prompt contains SLOW<ms>     → the turn takes that long first
 * $FAKE_AGY_LOG gets one line per process start ({kind:"start", argv, resumed, proxy}) and per turn
 * ({kind:"turn", conversation, prompt}).
 */
import * as fs from "node:fs";
import * as path from "node:path";
import { McpStdioClient } from "../helpers/mcp-stdio-client.ts";

const LOG = process.env.FAKE_AGY_LOG;
// Failures go to $FAKE_AGY_LOG.err as well: the orchestrator only surfaces some stderr lines
const fail = (e: unknown) => {
  if (LOG) fs.appendFileSync(`${LOG}.err`, `${(e as Error)?.stack ?? e}\n`);
  process.stderr.write(`${(e as Error)?.stack ?? e}\n`);
  process.exit(1);
};
process.on("uncaughtException", fail);
process.on("unhandledRejection", fail);

const argv = process.argv.slice(2);
if (argv.includes("--version")) {
  console.log("1.0.0-fake");
  process.exit(0);
}
const flag = (name: string) => {
  const i = argv.indexOf(name);
  return i >= 0 ? argv[i + 1] : undefined;
};
const stream = flag("--input-format") === "stream-json";
const model = flag("--model");
const resumed = flag("--conversation");
const KNOWN_MODELS = ["gemini-4-neon-high", "gemini-4-carbon-high", "gemini-3.8-flash-medium", "gemini-3.8-flash-low"];
const log = (entry: Record<string, unknown>) => { if (LOG) fs.appendFileSync(LOG, JSON.stringify(entry) + "\n"); };

const emit = (e: unknown) => process.stdout.write(JSON.stringify(e) + "\n");
const memoryDir = process.env.FAKE_AGY_STATE ?? path.join(process.cwd(), ".fake-agy");
fs.mkdirSync(memoryDir, { recursive: true });

if (model && !KNOWN_MODELS.includes(model)) {
  const error = `invalid model selection (--model "${model}" --effort ""): model ${model} is not recognized as a known model or custom model in settings`;
  process.stderr.write(`Error: ${error}\n`);
  emit({ event: "result", result: { conversation_id: "", status: "ERROR", response: "", error } });
  process.exit(1);
}

// A conversation remembers the first prompt it saw, the way a real one keeps its history
const memoryFile = (id: string) => path.join(memoryDir, `${id}.json`);
let conversation = resumed && fs.existsSync(memoryFile(resumed)) ? resumed : undefined;
if (resumed && !conversation) process.stderr.write(`warning: conversation "${resumed}" not found\n`);
conversation ??= `conv-${crypto.randomUUID()}`;
const remember = (prompt: string) => {
  if (!fs.existsSync(memoryFile(conversation!))) fs.writeFileSync(memoryFile(conversation!), JSON.stringify({ first: prompt }));
  return JSON.parse(fs.readFileSync(memoryFile(conversation!), "utf-8")) as { first: string };
};

log({ kind: "start", argv, resumed: resumed ?? null, conversation, proxy: process.env.HTTPS_PROXY ?? null, stream });
emit({ event: "init", conversation_id: conversation, init: { cwd: process.cwd(), tools: ["call_mcp_tool", "send_message", "wait"], permission_mode: "request-review" } });
let step = 0;
const stepUpdate = (u: Record<string, unknown>) => emit({ event: "step_update", step_update: { conversation_id: conversation, step_index: step++, ...u } });

const config = JSON.parse(fs.readFileSync(path.join(process.cwd(), ".agents", "mcp_config.json"), "utf-8"));
const server = config.mcpServers["multiagents-peer"] as { command: string; args: string[]; env?: Record<string, string> };
const client = await McpStdioClient.spawn([server.command, ...server.args], {
  cwd: process.cwd(),
  env: { ...process.env, ...(server.env ?? {}) },
  stderrLog: LOG ? `${LOG}.mcp.log` : undefined,
});

async function team(tool: string, args: Record<string, unknown> = {}): Promise<string> {
  const parameters = { ServerName: "multiagents-peer", ToolName: tool, Arguments: args };
  const index = step;
  stepUpdate({ state: "ACTIVE", step_type: "tool", tool_name: "call_mcp_tool", tool_info: { name: "call_mcp_tool", parameters } });
  const r = await client.callTool(tool, args, 20_000);
  if (LOG) fs.appendFileSync(`${LOG}.tools`, `${tool} ${JSON.stringify(args)} → ${r.isError ? "ERROR " : ""}${r.text.slice(0, 600)}\n`);
  emit({ event: "step_update", step_update: { conversation_id: conversation, step_index: index, state: "DONE", step_type: "tool", tool_name: "call_mcp_tool", tool_info: { name: "call_mcp_tool", parameters, output: r.text } } });
  return r.text;
}

/** Answer PING / MEMORY? lines; each names its sender (the person as to_id="human", a teammate as [id …]). */
async function answer(text: string, memory: { first: string }): Promise<void> {
  for (const line of text.split("\n")) {
    const from = line.includes('to_id="human"') ? "human" : /\[id ([^\]]+)\]/.exec(line)?.[1];
    if (!from) continue;
    const ping = /PING(\S*)/.exec(line);
    if (ping) await team("send_message", { to_id: from, message: `PONG${ping[1]} ${conversation}` });
    if (line.includes("MEMORY?")) await team("send_message", { to_id: from, message: `REMEMBER ${memory.first.includes("FAKE_GREET") ? "first-task" : "nothing"}` });
  }
}

let turns = 0;
async function turn(prompt: string): Promise<void> {
  turns++;
  log({ kind: "turn", conversation, prompt });
  const memory = remember(prompt);
  stepUpdate({ state: "DONE", step_type: "user_input" });
  await team("set_summary", { summary: "fake agy turn" });
  if (prompt.includes("FAKE_GREET")) await team("send_message", { to_id: "human", message: "hello from gemini" });
  // SLOW<ms> in a prompt: a long turn (to interrupt it)
  const slow = /SLOW(\d+)/.exec(prompt);
  if (slow) await Bun.sleep(Number(slow[1]));
  await answer(prompt, memory);
  await answer(await team("check_messages"), memory);
  // A model takes a moment to finish its reply; what arrives meanwhile waits for the next turn
  await Bun.sleep(Number(process.env.FAKE_AGY_LINGER_MS ?? 0));
  // Like agy: the reply streams as ACTIVE deltas and ends with DONE, all under one step_index
  const reply = step++;
  emit({ event: "step_update", step_update: { conversation_id: conversation, step_index: reply, state: "ACTIVE", step_type: "agent_response", text_delta: "Turn " } });
  emit({ event: "step_update", step_update: { conversation_id: conversation, step_index: reply, state: "DONE", step_type: "agent_response", text_delta: "done.\n", usage: { input_tokens: 100, output_tokens: 10 } } });
  emit({ event: "result", result: { conversation_id: conversation, status: "SUCCESS", response: "Turn done.\n", num_turns: turns, usage: { input_tokens: 100 * turns, output_tokens: 10 * turns, cache_read_tokens: 0, total_tokens: 110 * turns } } });
}

try {
  if (!stream) {
    await turn(flag("-p") ?? flag("--print") ?? "");
  } else {
    // One turn per stdin line, in order; end of input ends the session
    const decoder = new TextDecoder();
    let buffer = "";
    for await (const chunk of Bun.stdin.stream()) {
      buffer += decoder.decode(chunk, { stream: true });
      const lines = buffer.split("\n");
      buffer = lines.pop() ?? "";
      for (const line of lines) {
        if (!line.trim()) continue;
        const msg = JSON.parse(line);
        if (msg.event !== "user") { process.stderr.write(`warning: ignoring unsupported stream input message event "${msg.event}"\n`); continue; }
        const c = msg.message?.content;
        await turn(typeof c === "string" ? c : Array.isArray(c) ? c.map((b: any) => b.text ?? "").join("") : "");
      }
    }
  }
} finally {
  client.proc.kill();
}
process.exit(0);
