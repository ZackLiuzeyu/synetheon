// ============================================================================
// Synetheon — built-in terminal: a login shell in a pseudo-terminal, over WebSocket
// ============================================================================
//   ws /ws/term?session_id=&slot_id=&cols=&rows=
// The shell starts in the session's project folder, or with slot_id in that
// agent's workspace. Frames:
//   server → client  binary: terminal output;  text JSON {t:"exit", code}
//   client → server  text JSON {t:"i", d:"<input>"} | {t:"r", c:<cols>, r:<rows>}
// Closing the socket ends the shell (SIGHUP, then SIGKILL). The shell is the
// person's own: it runs outside the project sandbox, with the person's rights,
// which is why the endpoint sits behind the same token as the rest of the API.
// ============================================================================

import * as fs from "node:fs";
import type { Subprocess } from "bun";
import type { BrokerClient } from "../shared/broker-client.ts";
import { rootFor } from "./git.ts";

export interface TermData {
  kind: "term";
  cwd: string;
  cols: number;
  rows: number;
  proc?: Subprocess;
  terminal?: InstanceType<typeof Bun.Terminal>;
}

const clamp = (v: unknown, lo: number, hi: number, dflt: number) => {
  const n = Math.round(Number(v));
  return Number.isFinite(n) ? Math.min(hi, Math.max(lo, n)) : dflt;
};

/** Resolve the folder for a terminal request (throws ApiError for a bad session/slot). */
export async function termRequest(broker: BrokerClient, url: URL): Promise<TermData> {
  const cwd = await rootFor(broker, url.searchParams.get("session_id"), url.searchParams.get("slot_id"));
  return {
    kind: "term",
    cwd,
    cols: clamp(url.searchParams.get("cols"), 10, 500, 100),
    rows: clamp(url.searchParams.get("rows"), 4, 200, 30),
  };
}

function shell(): string[] {
  const sh = process.env.SHELL && fs.existsSync(process.env.SHELL) ? process.env.SHELL : fs.existsSync("/bin/zsh") ? "/bin/zsh" : "/bin/bash";
  return [sh, "-l"];
}

type TermSocket = { data: TermData; send(d: string | Uint8Array): unknown; sendBinary?(d: Uint8Array): unknown; close(code?: number, reason?: string): void };

export function termOpen(ws: TermSocket): void {
  const d = ws.data;
  const env: Record<string, string | undefined> = { ...process.env, TERM: "xterm-256color", COLORTERM: "truecolor", SYNETHEON_TERMINAL: "1" };
  // The dashboard's own settings are no business of the person's shell
  delete env.MULTIAGENTS_WEB_TOKEN;
  // Inherited from Terminal.app it would make macOS's zshrc save and "restore" Terminal sessions
  for (const k of ["TERM_PROGRAM", "TERM_PROGRAM_VERSION", "TERM_SESSION_ID", "SHELL_SESSION_HISTORY"]) delete env[k];
  env.TERM_PROGRAM = "Synetheon";
  if (process.platform === "win32") {
    // Bun's pseudo-terminal is POSIX-only
    ws.send(JSON.stringify({ t: "exit", code: -1, error: "The built-in terminal is not available on Windows yet." }));
    ws.close(1011, "unsupported");
    return;
  }
  try {
    d.proc = Bun.spawn(shell(), {
      cwd: d.cwd,
      env,
      terminal: {
        cols: d.cols,
        rows: d.rows,
        data: (_t, chunk) => {
          try { ws.send(chunk); } catch { /* socket gone */ }
        },
      },
    });
    d.terminal = d.proc.terminal as InstanceType<typeof Bun.Terminal>;
  } catch (e) {
    ws.send(JSON.stringify({ t: "exit", code: -1, error: e instanceof Error ? e.message : String(e) }));
    ws.close(1011, "spawn failed");
    return;
  }
  void d.proc.exited.then((code) => {
    try {
      ws.send(JSON.stringify({ t: "exit", code }));
      ws.close(1000, "shell exited");
    } catch { /* already closed */ }
  });
}

export function termMessage(ws: TermSocket, msg: string | Buffer): void {
  const t = ws.data.terminal;
  if (!t || t.closed) return;
  if (typeof msg !== "string") { t.write(msg); return; }
  let m: { t?: string; d?: unknown; c?: unknown; r?: unknown };
  try { m = JSON.parse(msg); } catch { t.write(msg); return; }
  if (m.t === "i" && typeof m.d === "string") t.write(m.d);
  else if (m.t === "r") t.resize(clamp(m.c, 10, 500, ws.data.cols), clamp(m.r, 4, 200, ws.data.rows));
}

export function termClose(ws: TermSocket): void {
  const { proc, terminal } = ws.data;
  if (proc && proc.exitCode === null) {
    try { proc.kill("SIGHUP"); } catch { /* gone */ }
    setTimeout(() => { if (proc.exitCode === null) { try { proc.kill("SIGKILL"); } catch { /* gone */ } } }, 2_000);
  }
  try { terminal?.close(); } catch { /* closed */ }
}
