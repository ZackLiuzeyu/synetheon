// ============================================================================
// Synetheon — push notifications through Apple (APNs) to the person's iPhone or Mac
// ============================================================================
// When a step waits for the person's approval, or an agent writes to them, every registered
// device gets an alert — even with the app closed. Token-based APNs: one .p8 key from the Apple
// Developer account signs a short-lived JWT (ES256); each alert is one HTTP/2 POST.
//
// ~/.multiagents/apns.json          { team_id, key_id, key (PEM of the .p8), bundle_id, production }  (0600)
// ~/.multiagents/push-devices.json  [{ token, platform, env, lang, name, added }]
// ============================================================================

import * as fs from "node:fs";
import * as os from "node:os";
import * as path from "node:path";
import * as http2 from "node:http2";
import { createSign } from "node:crypto";
import type { BrokerClient } from "./broker-client.ts";

const DIR = path.join(process.env.HOME ?? os.homedir(), ".multiagents");
const CONFIG = path.join(DIR, "apns.json");
const DEVICES = path.join(DIR, "push-devices.json");

export interface ApnsConfig {
  team_id: string;
  key_id: string;
  /** The .p8 file's PEM text */
  key: string;
  bundle_id: string;
}

export interface PushDevice {
  token: string;
  platform: "ios" | "macos";
  /** Which APNs server the app's entitlement talks to */
  env: "production" | "development";
  lang: "zh" | "en";
  name: string;
  added: number;
}

function readJson<T>(file: string, fallback: T): T {
  try { return JSON.parse(fs.readFileSync(file, "utf-8")) as T; } catch { return fallback; }
}

function writeJson(file: string, data: unknown): void {
  fs.mkdirSync(DIR, { recursive: true });
  fs.writeFileSync(file, JSON.stringify(data, null, 2), { mode: 0o600 });
  fs.chmodSync(file, 0o600);
}

export function loadConfig(): ApnsConfig | null {
  const c = readJson<Partial<ApnsConfig>>(CONFIG, {});
  return c.team_id && c.key_id && c.key && c.bundle_id ? (c as ApnsConfig) : null;
}

export function saveConfig(input: Partial<ApnsConfig>): ApnsConfig {
  const prev = readJson<Partial<ApnsConfig>>(CONFIG, {});
  const next = { ...prev, ...Object.fromEntries(Object.entries(input).filter(([, v]) => v !== undefined && v !== "")) } as Partial<ApnsConfig>;
  if (!/^[A-Z0-9]{10}$/.test(next.team_id ?? "")) throw new Error("Team ID is 10 letters and digits (Apple Developer → Membership)");
  if (!/^[A-Z0-9]{10}$/.test(next.key_id ?? "")) throw new Error("Key ID is 10 letters and digits (shown with the APNs key)");
  if (!/BEGIN PRIVATE KEY/.test(next.key ?? "")) throw new Error("The key is the text of the AuthKey_XXXXXXXXXX.p8 file");
  if (!/^[A-Za-z0-9.-]+$/.test(next.bundle_id ?? "")) throw new Error("Bundle ID such as com.punovia.synetheon");
  writeJson(CONFIG, next);
  jwtCache = null;
  return next as ApnsConfig;
}

export function loadDevices(): PushDevice[] {
  return readJson<PushDevice[]>(DEVICES, []);
}

export function registerDevice(d: Omit<PushDevice, "added">): PushDevice[] {
  if (!/^[0-9a-f]{32,200}$/i.test(d.token)) throw new Error("Not an APNs device token");
  const list = loadDevices().filter((x) => x.token !== d.token);
  list.push({ ...d, added: Date.now() });
  writeJson(DEVICES, list);
  return list;
}

export function unregisterDevice(token: string): void {
  writeJson(DEVICES, loadDevices().filter((x) => x.token !== token));
}

// --- Token auth: a JWT signed with the .p8 key, reused for up to 50 minutes ---

let jwtCache: { token: string; at: number } | null = null;

const b64url = (b: Buffer | string) => Buffer.from(b).toString("base64").replace(/=+$/, "").replace(/\+/g, "-").replace(/\//g, "_");

export function apnsJwt(c: ApnsConfig, now = Date.now()): string {
  if (jwtCache && now - jwtCache.at < 50 * 60_000) return jwtCache.token;
  const header = b64url(JSON.stringify({ alg: "ES256", kid: c.key_id }));
  const claims = b64url(JSON.stringify({ iss: c.team_id, iat: Math.floor(now / 1000) }));
  const signer = createSign("SHA256");
  signer.update(`${header}.${claims}`);
  const sig = signer.sign({ key: c.key, dsaEncoding: "ieee-p1363" });
  const token = `${header}.${claims}.${b64url(sig)}`;
  jwtCache = { token, at: now };
  return token;
}

export interface PushResult { token: string; ok: boolean; status: number; reason?: string }

/** One alert to one device. */
async function sendOne(c: ApnsConfig, d: PushDevice, alert: { title: string; body: string }, data: Record<string, unknown>): Promise<PushResult> {
  const host = process.env.MULTIAGENTS_APNS_HOST || (d.env === "development" ? "https://api.sandbox.push.apple.com" : "https://api.push.apple.com");
  const payload = JSON.stringify({ aps: { alert, sound: "default", "thread-id": String(data.session ?? "synetheon") }, ...data });
  return await new Promise<PushResult>((resolve) => {
    let settled = false;
    const done = (r: PushResult) => { if (!settled) { settled = true; client.close(); resolve(r); } };
    const client = http2.connect(host);
    client.on("error", (e) => done({ token: d.token, ok: false, status: 0, reason: e.message }));
    const req = client.request({
      ":method": "POST",
      ":path": `/3/device/${d.token}`,
      authorization: `bearer ${apnsJwt(c)}`,
      "apns-topic": c.bundle_id,
      "apns-push-type": "alert",
      "apns-priority": "10",
      "content-type": "application/json",
    });
    let status = 0;
    let body = "";
    req.on("response", (h) => { status = Number(h[":status"]); });
    req.on("data", (chunk) => { body += chunk; });
    req.on("end", () => {
      let reason: string | undefined;
      try { reason = body ? JSON.parse(body).reason : undefined; } catch { reason = body.slice(0, 120); }
      done({ token: d.token, ok: status === 200, status, reason });
    });
    req.on("error", (e) => done({ token: d.token, ok: false, status, reason: e.message }));
    req.setTimeout(15_000, () => { req.close(); done({ token: d.token, ok: false, status: 0, reason: "timeout" }); });
    req.end(payload);
  });
}

/** An alert to every registered device, in each device's language. Devices Apple says are gone are dropped. */
export async function pushToAll(text: { zh: { title: string; body: string }; en: { title: string; body: string } }, data: Record<string, unknown> = {}): Promise<PushResult[]> {
  const c = loadConfig();
  const devices = loadDevices();
  if (!c || devices.length === 0) return [];
  const results = await Promise.all(devices.map((d) => sendOne(c, d, text[d.lang] ?? text.en, data)));
  const gone = results.filter((r) => r.status === 410 || r.reason === "BadDeviceToken" || r.reason === "Unregistered").map((r) => r.token);
  if (gone.length) writeJson(DEVICES, devices.filter((d) => !gone.includes(d.token)));
  return results;
}

// --- What is worth a push: a step waiting for approval, an agent writing to the person ---

const clip = (s: string, n = 160) => { const t = s.replace(/\s+/g, " ").trim(); return t.length > n ? `${t.slice(0, n - 1)}…` : t; };

export function startPushWatcher(broker: BrokerClient, everyMs = 4000): () => void {
  const seenApprovals = new Set<number>();
  const seenMessages = new Set<number>();
  let primed = false;
  let lastCheck = Date.now();
  const tick = async () => {
    if (!loadConfig() || loadDevices().length === 0) { primed = false; return; }
    const since = lastCheck - 15_000;
    lastCheck = Date.now();
    const sessions = (await broker.listSessions().catch(() => [])).filter((s) => s.status !== "archived");
    for (const s of sessions) {
      const slots = await broker.listSlots(s.id).catch(() => []);
      const nameOf = (id: number | null) => slots.find((x) => x.id === id)?.display_name ?? (id != null ? `#${id}` : "?");
      for (const a of await broker.listApprovals(s.id, "pending").catch(() => [])) {
        if (seenApprovals.has(a.id)) continue;
        seenApprovals.add(a.id);
        if (!primed) continue;
        const who = nameOf(a.slot_id);
        await pushToAll(
          { zh: { title: `${who} 等你批准`, body: `${clip(a.title)} · ${s.name ?? s.id}` }, en: { title: `${who} is waiting for your approval`, body: `${clip(a.title)} · ${s.name ?? s.id}` } },
          { session: s.id, kind: "approval", approval: a.id },
        );
      }
      for (const m of await broker.getMessageLog(s.id, { since, limit: 100 }).catch(() => [])) {
        if (seenMessages.has(m.id)) continue;
        seenMessages.add(m.id);
        if (!primed || m.to_id !== "human" || m.from_id === "human" || m.msg_type === "system") continue;
        const who = nameOf(m.from_slot_id);
        await pushToAll(
          { zh: { title: `${who} → 你`, body: clip(m.text) }, en: { title: `${who} → you`, body: clip(m.text) } },
          { session: s.id, kind: "message", message: m.id },
        );
      }
    }
    // The first pass only learns what is already there
    primed = true;
  };
  const timer = setInterval(() => { tick().catch(() => {}); }, everyMs);
  return () => clearInterval(timer);
}
