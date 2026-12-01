// ============================================================================
// Synetheon — watch from anywhere: the app's own web build, on the LAN or through a tunnel
// ============================================================================
// GET  /app/…            the Flutter web build (same UI as the desktop app); it connects back to
//                        this server with the token from its link (?token=…)
// POST /api/share/status what can be shared: LAN address, tunnel state, cloudflared installed
// POST /api/share/start  open a Cloudflare quick tunnel (https://….trycloudflare.com) to this
//                        server — only with an access token set, since the API can run agents
// POST /api/share/stop   close it
// ============================================================================

import * as fs from "node:fs";
import * as os from "node:os";
import * as path from "node:path";
import { ENRICHED_PATH, whichCommand } from "../orchestrator/launcher.ts";

const PORT = parseInt(process.env.MULTIAGENTS_WEB_PORT ?? "7900", 10);
const HOST = process.env.MULTIAGENTS_WEB_HOST || "127.0.0.1";
const TOKEN = process.env.MULTIAGENTS_WEB_TOKEN || "";

/** Where the web build is: next to the backend in the app bundle, or the Flutter build in a checkout. */
export function webAppDir(): string | null {
  const here = path.dirname(new URL(import.meta.url).pathname.replace(/^\/([A-Za-z]:)/, "$1"));
  const candidates = [
    process.env.MULTIAGENTS_WEB_APP_DIR,
    path.resolve(here, "..", "..", "web"),             // Synetheon.app/Contents/Resources/web
    path.resolve(here, "..", "..", "app", "build", "web"), // repo checkout
  ].filter(Boolean) as string[];
  return candidates.find((d) => fs.existsSync(path.join(d, "index.html"))) ?? null;
}

const TYPES: Record<string, string> = {
  ".html": "text/html; charset=utf-8", ".js": "text/javascript", ".mjs": "text/javascript", ".json": "application/json",
  ".css": "text/css", ".wasm": "application/wasm", ".png": "image/png", ".ico": "image/x-icon", ".svg": "image/svg+xml",
  ".otf": "font/otf", ".ttf": "font/ttf", ".woff": "font/woff", ".woff2": "font/woff2", ".frag": "text/plain",
};

/** A file of the web build for /app/<rest>, or index.html for app routes. Null: no web build here. */
export function serveWebApp(pathname: string): Response | null {
  const dir = webAppDir();
  if (!dir) return null;
  const rel = decodeURIComponent(pathname.replace(/^\/app\/?/, "")) || "index.html";
  let file = path.resolve(dir, rel);
  if (!file.startsWith(dir + path.sep) && file !== dir) return new Response("Not found", { status: 404 });
  if (!fs.existsSync(file) || fs.statSync(file).isDirectory()) file = path.join(dir, "index.html");
  const type = TYPES[path.extname(file).toLowerCase()] ?? "application/octet-stream";
  return new Response(Bun.file(file), {
    headers: {
      "Content-Type": type,
      "Cache-Control": file.endsWith("index.html") ? "no-cache" : "public, max-age=3600",
      "X-Content-Type-Options": "nosniff",
    },
  });
}

function lanAddress(): string | null {
  for (const list of Object.values(os.networkInterfaces())) {
    for (const a of list ?? []) {
      if (a.family === "IPv4" && !a.internal && !a.address.startsWith("169.254.")) return a.address;
    }
  }
  return null;
}

let tunnel: { proc: ReturnType<typeof Bun.spawn>; url: string | null; error: string | null; started: number } | null = null;

const link = (base: string) => `${base.replace(/\/$/, "")}/app/${TOKEN ? `?token=${encodeURIComponent(TOKEN)}` : ""}`;

export function shareStatus() {
  const lanOn = !["127.0.0.1", "localhost", "::1"].includes(HOST);
  const ip = lanOn ? lanAddress() : null;
  const cf = whichCommand("cloudflared");
  return {
    web_ready: webAppDir() !== null,
    token_set: TOKEN.length > 0,
    local: link(`http://127.0.0.1:${PORT}`),
    lan: lanOn && ip ? link(`http://${ip}:${PORT}`) : null,
    tunnel: tunnel ? { running: tunnel.proc.exitCode === null, url: tunnel.url ? link(tunnel.url) : null, error: tunnel.error } : null,
    cloudflared: {
      installed: !!cf,
      install: process.platform === "darwin" ? "brew install cloudflared" : process.platform === "win32" ? "winget install --id Cloudflare.cloudflared" : "https://developers.cloudflare.com/cloudflare-one/connections/connect-networks/downloads/",
    },
  };
}

/** Open a quick tunnel; resolves once its public URL is known (or it failed). */
export async function shareStart(): Promise<ReturnType<typeof shareStatus>> {
  if (!TOKEN) throw new Error("Set an access token first: anyone with the link could otherwise control this computer's agents");
  if (!webAppDir()) throw new Error("This build has no web version of the app");
  if (tunnel && tunnel.proc.exitCode === null && tunnel.url) return shareStatus();
  const cf = whichCommand("cloudflared");
  if (!cf) throw new Error("cloudflared is not installed");
  shareStop();
  // HTTP/2 over TCP 443: QUIC (UDP 7844, the default) is blocked on many networks, and the tunnel
  // then gets an address but never connects (Cloudflare error 1033) — seen live
  const proc = Bun.spawn([cf, "tunnel", "--no-autoupdate", "--protocol", "http2", "--url", `http://127.0.0.1:${PORT}`], {
    env: { ...(process.env as Record<string, string>), PATH: ENRICHED_PATH },
    stdout: "pipe",
    stderr: "pipe",
    stdin: "ignore",
  });
  const t = { proc, url: null as string | null, error: null as string | null, started: Date.now() };
  tunnel = t;
  let address: string | null = null;
  const found = new Promise<void>((resolve) => {
    const read = async (stream: ReadableStream<Uint8Array>) => {
      const dec = new TextDecoder();
      let buf = "";
      for await (const chunk of stream) {
        buf = (buf + dec.decode(chunk)).slice(-8000);
        const m = /https:\/\/[a-z0-9-]+\.trycloudflare\.com/.exec(buf);
        if (m && !address) address = m[0];
        // The address works only once a connection to Cloudflare's edge is registered
        if (address && !t.url && /Registered tunnel connection/.test(buf)) {
          t.url = address;
          resolve();
        }
        if (/failed to request quick tunnel|error/i.test(buf) && !t.url) t.error = buf.split("\n").filter((l) => /ERR|error/i.test(l)).pop()?.slice(0, 300) ?? null;
      }
    };
    void read(proc.stdout as ReadableStream<Uint8Array>);
    void read(proc.stderr as ReadableStream<Uint8Array>);
    void proc.exited.then(() => resolve());
    setTimeout(resolve, 30_000);
  });
  await found;
  // A fresh trycloudflare name needs a few seconds before it resolves: hand the link out only
  // once it answers from the outside
  if (t.url) {
    // Asking too early caches "no such name" in the system resolver for a while, so wait first
    await Bun.sleep(10_000);
    const deadline = Date.now() + 40_000;
    let reachable = false;
    while (!reachable && Date.now() < deadline && proc.exitCode === null) {
      try {
        const r = await fetch(`${t.url}/app/`, { signal: AbortSignal.timeout(6_000) });
        reachable = r.ok;
      } catch { /* not yet */ }
      if (!reachable) await Bun.sleep(2_000);
    }
    if (!reachable) t.error = "The link exists but does not answer yet — try it again in a minute";
  }
  if (!t.url && !t.error) {
    t.error = proc.exitCode !== null
      ? `cloudflared exited (${proc.exitCode})`
      : address
      ? "The tunnel got an address but could not connect to Cloudflare within 30 s (a firewall or proxy may block outgoing port 443 to Cloudflare)"
      : "Cloudflare did not hand out a tunnel address within 30 s (check the internet connection, or try again in a minute)";
  }
  return shareStatus();
}

export function shareStop(): void {
  if (tunnel && tunnel.proc.exitCode === null) tunnel.proc.kill();
  tunnel = null;
}

process.on("exit", () => shareStop());
