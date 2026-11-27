// ============================================================================
// multiagents — Agent driver for the Antigravity CLI (Gemini, `agy`)
// ============================================================================
// One long-lived `agy -p= --input-format stream-json --output-format stream-json`
// session per agent. Each `{"event":"user","message":{…}}` line on stdin runs a
// turn; agy reads the next line only when the current turn has ended (it has
// no mid-turn input and no control channel). Verified against agy, Nov 2026:
//   init        {event:"init", conversation_id, init:{cwd, tools}}
//   step_update {event:"step_update", step_update:{step_index, state: ACTIVE|DONE,
//                step_type: user_input|tool|agent_response|…, tool_name, tool_info,
//                text_delta, usage}}
//   result      {event:"result", result:{status: SUCCESS|ERROR, response, error,
//                usage}} — usage is CUMULATIVE for the process, so a turn's own
//                usage is the difference from the previous result
//
// The driver emits Claude stream-json events (system/init, stream_event deltas,
// assistant blocks, tool results, result with per-turn usage), so it is a
// ClaudeSession and every Claude path works for it: delivery, activity, live
// view, token accounting, interrupts. An interrupt or a model change restarts
// agy on the same conversation (`--conversation <id>`); the runtime keeps
// seeing one driver.
// ============================================================================

import { log } from "../shared/utils.ts";
import { geminiToolName } from "./activity.ts";
import type {
  ClaudeEvent, ClaudeEventListener, ClaudePermissionHandler, ClaudeSession, PipedSubprocess,
} from "./claude-driver.ts";

const LOG_PREFIX = "agy-driver";
const HISTORY_LIMIT = 400;

export interface AgyDriverOptions {
  /** The agy binary (or a stand-in in tests) */
  command: string;
  cwd: string;
  env: Record<string, string | undefined>;
  model?: string;
  /** Continue this agy conversation instead of starting a new one */
  conversation?: string;
  /** Wraps the command line (project confinement: the macOS sandbox) */
  wrap?: (argv: string[]) => string[];
  /** Told the conversation id whenever agy names it (to resume it after a restart of the whole agent) */
  onConversation?: (id: string) => void;
}

/** The agy command line for a stream session. */
export function agyStreamArgs(opts: { model?: string; conversation?: string }): string[] {
  const args = ["--dangerously-skip-permissions", "--input-format", "stream-json", "--output-format", "stream-json"];
  if (opts.model) args.push("--model", opts.model);
  if (opts.conversation) args.push("--conversation", opts.conversation);
  // Print mode with the prompts coming from stdin: -p needs a value, and "-p=" is an empty one
  args.push("-p=");
  return args;
}

/** One stdin line that runs a turn. */
export function agyUserLine(text: string): string {
  return JSON.stringify({ event: "user", message: { role: "user", content: text } }) + "\n";
}

interface Usage { input: number; output: number; cacheRead: number }

/**
 * Turns agy stream events into Claude stream-json events. Kept separate from the process so it
 * can be tested on recorded output.
 */
export class AgyTranslator {
  private text = new Map<number, string>();
  private toolIds = new Map<number, string>();
  private last: Usage = { input: 0, output: 0, cacheRead: 0 };
  conversation: string | null = null;

  constructor(private model: string | undefined) {}

  /** A new agy process starts counting from zero again. */
  resetUsage(): void {
    this.last = { input: 0, output: 0, cacheRead: 0 };
  }

  translate(e: Record<string, any>): ClaudeEvent[] {
    if (typeof e.conversation_id === "string" && e.conversation_id) this.conversation = e.conversation_id;
    switch (e.event) {
      case "init":
        return [{ type: "system", subtype: "init", session_id: this.conversation, model: this.model ?? "antigravity", permissionMode: "bypassPermissions", cwd: e.init?.cwd }];
      case "step_update":
        return this.step(e.step_update ?? {});
      case "result":
        return this.result(e.result ?? {});
      default:
        return [];
    }
  }

  private step(s: Record<string, any>): ClaudeEvent[] {
    const idx = Number(s.step_index ?? -1);
    const id = `agy_${this.conversation ?? "c"}_${idx}`;
    if (s.step_type === "tool") {
      const raw = String(s.tool_name ?? s.tool_info?.name ?? "tool");
      const params = (s.tool_info?.parameters ?? s.parameters ?? {}) as Record<string, any>;
      // agy reaches MCP servers through call_mcp_tool; show those under Claude's MCP names
      const name = raw === "call_mcp_tool" && params.ServerName && params.ToolName
        ? `mcp__${params.ServerName}__${params.ToolName}`
        : geminiToolName(raw);
      const input = raw === "call_mcp_tool" ? (params.Arguments ?? {}) : params;
      if (s.state === "ACTIVE") {
        this.toolIds.set(idx, id);
        return [
          { type: "stream_event", event: { type: "content_block_start", content_block: { type: "tool_use", name } } },
          { type: "assistant", message: { id, role: "assistant", content: [{ type: "tool_use", id, name, input }] } },
        ];
      }
      if (s.state === "DONE") {
        const toolId = this.toolIds.get(idx) ?? id;
        this.toolIds.delete(idx);
        const isError = s.is_error === true || /error/i.test(String(s.status ?? ""));
        const output = s.tool_info?.output ?? s.output ?? s.error?.message ?? "";
        return [{ type: "user", message: { role: "user", content: [{ type: "tool_result", tool_use_id: toolId, content: typeof output === "string" ? output : JSON.stringify(output), is_error: isError }] } }];
      }
      return [];
    }
    if (s.step_type === "agent_response" || /thinking|thought/.test(String(s.step_type ?? ""))) {
      const thinking = s.step_type !== "agent_response";
      const delta = typeof s.text_delta === "string" ? s.text_delta : "";
      const before = this.text.get(idx);
      const events: ClaudeEvent[] = [];
      if (before === undefined) events.push({ type: "stream_event", event: { type: "content_block_start", content_block: { type: thinking ? "thinking" : "text" } } });
      if (delta) events.push({ type: "stream_event", event: { type: "content_block_delta", delta: thinking ? { type: "thinking_delta", thinking: delta } : { type: "text_delta", text: delta } } });
      const full = (before ?? "") + delta;
      if (s.state === "DONE") {
        this.text.delete(idx);
        if (full.trim()) {
          events.push({ type: "assistant", message: { id: `agy_msg_${this.conversation ?? "c"}_${idx}`, role: "assistant", content: [thinking ? { type: "thinking", thinking: full } : { type: "text", text: full }] } });
        }
      } else {
        this.text.set(idx, full);
      }
      return events;
    }
    return [];
  }

  private result(r: Record<string, any>): ClaudeEvent[] {
    const u = r.usage ?? {};
    const now: Usage = { input: Number(u.input_tokens ?? 0), output: Number(u.output_tokens ?? 0), cacheRead: Number(u.cache_read_tokens ?? 0) };
    // Cumulative per process: this turn is the difference (a smaller total means agy restarted)
    const cumulative = now.input >= this.last.input && now.output >= this.last.output && now.cacheRead >= this.last.cacheRead;
    const turn = cumulative ? { input: now.input - this.last.input, output: now.output - this.last.output, cacheRead: now.cacheRead - this.last.cacheRead } : now;
    this.last = now;
    const ok = r.status === "SUCCESS";
    const events: ClaudeEvent[] = [];
    if (!ok && typeof r.error === "string" && r.error.trim()) {
      events.push({ type: "assistant", message: { id: `agy_err_${Date.now()}`, role: "assistant", content: [{ type: "text", text: `Error: ${r.error}` }] } });
    }
    events.push({
      type: "result",
      subtype: ok ? "success" : "error_during_execution",
      is_error: !ok,
      result: r.response ?? r.error ?? "",
      session_id: this.conversation,
      num_turns: r.num_turns,
      usage: { input_tokens: turn.input, output_tokens: turn.output, cache_read_input_tokens: turn.cacheRead },
    });
    return events;
  }
}

export class AgyDriver implements ClaudeSession {
  private proc!: PipedSubprocess;
  private translator: AgyTranslator;
  private model: string | undefined;
  private pendingModel: string | undefined | null = null;
  private listeners: ClaudeEventListener[] = [];
  private exitListeners: Array<(code: number) => void> = [];
  private history: ClaudeEvent[] = [];
  private _alive = true;
  private _busy = false;
  private _lastActivity = Date.now();
  private _exitCode: number | null = null;
  /** Texts written but whose turn has not finished, oldest (the running one) first */
  private inbox: string[] = [];
  /** A restart of agy in progress: its exit is not the driver's */
  private restarting = false;
  private closing = false;

  private constructor(private opts: AgyDriverOptions) {
    this.model = opts.model;
    this.translator = new AgyTranslator(opts.model);
  }

  static async spawn(opts: AgyDriverOptions): Promise<AgyDriver> {
    const d = new AgyDriver(opts);
    d.start(opts.conversation);
    return d;
  }

  get alive(): boolean { return this._alive; }
  get busy(): boolean { return this._busy; }
  get pid(): number { return this.proc.pid; }
  get process(): PipedSubprocess { return this.proc; }
  get sessionId(): string | null { return this.translator.conversation; }
  get lastActivity(): number { return this._lastActivity; }
  get conversation(): string | null { return this.translator.conversation; }

  onExit(cb: (code: number) => void): void {
    if (!this._alive) { cb(this._exitCode ?? -1); return; }
    this.exitListeners.push(cb);
  }

  onEvent(cb: ClaudeEventListener, opts: { replay?: boolean } = {}): void {
    if (opts.replay) for (const e of this.history) { try { cb(e); } catch { /* keep going */ } }
    this.listeners.push(cb);
  }

  /** agy has no approval channel in print mode (Gemini runs with --dangerously-skip-permissions) */
  onPermissionRequest(_handler: ClaudePermissionHandler): void {}

  /** Handed over once written: agy reads it as its next turn, after the current one. */
  async send(text: string): Promise<boolean> {
    if (!this._alive) return false;
    try {
      this.proc.stdin.write(agyUserLine(text));
      this.proc.stdin.flush();
    } catch {
      return false;
    }
    this.inbox.push(text);
    this._busy = true;
    this._lastActivity = Date.now();
    return true;
  }

  /**
   * No control channel: stop the running turn by restarting agy on the same conversation. Messages
   * written after it (already handed over, so already acked) are written again to the new process.
   */
  async interrupt(): Promise<void> {
    if (!this._busy || !this._alive) return;
    log(LOG_PREFIX, `Interrupting agy (pid ${this.pid}): restarting it on conversation ${this.conversation}`);
    await this.restart(this.inbox.slice(1));
  }

  /** Applies at once when idle, otherwise after the current turn (agy picks its model at start). */
  async setModel(model: string | undefined): Promise<void> {
    if ((model || undefined) === this.model) return;
    if (this._busy) { this.pendingModel = model; return; }
    this.model = model || undefined;
    await this.restart();
  }

  async setPermissionMode(_mode: string): Promise<void> {}

  async close(timeoutMs = 5_000): Promise<number> {
    if (!this._alive) return this._exitCode ?? -1;
    this.closing = true;
    try { this.proc.stdin.end(); } catch { /* closed */ }
    const code = await Promise.race([this.proc.exited, Bun.sleep(timeoutMs).then(() => null)]);
    if (code === null) {
      this.proc.kill("SIGKILL");
      return await this.proc.exited;
    }
    return code;
  }

  async kill(): Promise<void> {
    this.closing = true;
    try { this.proc.kill("SIGKILL"); } catch { /* gone */ }
    await this.proc.exited.catch(() => {});
  }

  // --- process ---

  private start(conversation: string | undefined): void {
    const argv = [this.opts.command, ...agyStreamArgs({ model: this.model, conversation })];
    this.proc = Bun.spawn(this.opts.wrap ? this.opts.wrap(argv) : argv, {
      cwd: this.opts.cwd,
      env: this.opts.env,
      stdin: "pipe",
      stdout: "pipe",
      stderr: "pipe",
    }) as unknown as PipedSubprocess;
    this.translator.resetUsage();
    const proc = this.proc;
    void this.readStdout(proc);
    void this.readStderr(proc);
    proc.exited.then((code) => this.exited(proc, code));
  }

  private async restart(carry: string[] = this.inbox.slice()): Promise<void> {
    const old = this.proc;
    this.restarting = true;
    try { old.kill("SIGTERM"); } catch { /* gone */ }
    await Promise.race([old.exited, Bun.sleep(5_000)]);
    try { old.kill("SIGKILL"); } catch { /* gone */ }
    this.inbox = [];
    this._busy = false;
    this.restarting = false;
    if (!this._alive || this.closing) return;
    this.start(this.conversation ?? undefined);
    for (const text of carry) await this.send(text);
  }

  private exited(proc: PipedSubprocess, code: number): void {
    if (proc !== this.proc || this.restarting) return; // a replaced process
    this._alive = false;
    this._busy = false;
    this._exitCode = code;
    for (const cb of this.exitListeners.splice(0)) { try { cb(code); } catch { /* keep going */ } }
  }

  private emit(e: ClaudeEvent): void {
    this._lastActivity = Date.now();
    if (e.type !== "stream_event") {
      this.history.push(e);
      if (this.history.length > HISTORY_LIMIT) this.history.splice(0, this.history.length - HISTORY_LIMIT);
    }
    for (const cb of this.listeners) { try { cb(e); } catch { /* a listener must not stop the stream */ } }
  }

  private handle(raw: Record<string, any>): void {
    const before = this.translator.conversation;
    for (const e of this.translator.translate(raw)) {
      if (e.type === "result") {
        this.inbox.shift();
        this._busy = this.inbox.length > 0;
      } else if (raw.event === "step_update") {
        this._busy = true;
      }
      this.emit(e);
    }
    const now = this.translator.conversation;
    if (now && now !== before) {
      try { this.opts.onConversation?.(now); } catch { /* best effort */ }
    }
    if (raw.event === "result" && !this._busy && this.pendingModel !== null) {
      const next = this.pendingModel;
      this.pendingModel = null;
      void this.setModel(next);
    }
  }

  private async readStdout(proc: PipedSubprocess): Promise<void> {
    const decoder = new TextDecoder();
    let buffer = "";
    try {
      const reader = proc.stdout.getReader();
      while (true) {
        const { done, value } = await reader.read();
        if (done) break;
        buffer += decoder.decode(value, { stream: true });
        const lines = buffer.split("\n");
        buffer = lines.pop() ?? "";
        for (const line of lines) {
          if (!line.trim()) continue;
          let parsed: Record<string, any>;
          try { parsed = JSON.parse(line); } catch { continue; }
          if (proc === this.proc) this.handle(parsed);
        }
      }
    } catch { /* process gone */ }
  }

  private async readStderr(proc: PipedSubprocess): Promise<void> {
    const decoder = new TextDecoder();
    try {
      const reader = proc.stderr.getReader();
      while (true) {
        const { done, value } = await reader.read();
        if (done) break;
        const text = decoder.decode(value).trim();
        if (text) log(LOG_PREFIX, `agy: ${text.slice(0, 300)}`);
      }
    } catch { /* process gone */ }
  }
}
