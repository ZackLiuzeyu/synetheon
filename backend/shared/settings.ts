/**
 * Machine-wide backend settings, kept in ~/.multiagents/settings.json (MULTIAGENTS_SETTINGS_FILE
 * overrides the path). Read at every agent launch, so a change applies to the next agent started
 * without restarting anything.
 *
 * proxy: a local proxy (Clash, v2ray, … on 127.0.0.1:<port>) for networks where the agents'
 * services are blocked. Off unless turned on: agents then inherit the backend's own environment.
 */
import * as fs from "node:fs";
import * as path from "node:path";
import { homedir } from "node:os";

export interface ProxySettings {
  enabled: boolean;
  port: number;
}

export interface BackendSettings {
  proxy: ProxySettings;
}

const DEFAULTS: BackendSettings = { proxy: { enabled: false, port: 7890 } };

export function settingsPath(): string {
  return process.env.MULTIAGENTS_SETTINGS_FILE ?? path.join(process.env.HOME ?? homedir(), ".multiagents", "settings.json");
}

export function validPort(v: unknown): v is number {
  return typeof v === "number" && Number.isInteger(v) && v >= 1 && v <= 65535;
}

/** The saved settings; anything missing or malformed falls back to the default. */
export function loadSettings(): BackendSettings {
  let raw: any = {};
  try {
    raw = JSON.parse(fs.readFileSync(settingsPath(), "utf-8")) ?? {};
  } catch { /* none saved yet */ }
  const p = raw.proxy ?? {};
  return {
    proxy: {
      enabled: p.enabled === true,
      port: validPort(p.port) ? p.port : DEFAULTS.proxy.port,
    },
  };
}

export function saveProxySettings(proxy: ProxySettings): BackendSettings {
  if (!validPort(proxy.port)) throw new Error("Proxy port must be a whole number from 1 to 65535");
  let raw: Record<string, unknown> = {};
  try {
    raw = JSON.parse(fs.readFileSync(settingsPath(), "utf-8")) ?? {};
  } catch { /* first save */ }
  raw.proxy = { enabled: proxy.enabled === true, port: proxy.port };
  fs.mkdirSync(path.dirname(settingsPath()), { recursive: true });
  fs.writeFileSync(settingsPath(), JSON.stringify(raw, null, 2) + "\n");
  return loadSettings();
}

/** The local proxy URL when the proxy is on, else null. */
export function proxyUrl(settings: BackendSettings = loadSettings()): string | null {
  return settings.proxy.enabled ? `http://127.0.0.1:${settings.proxy.port}` : null;
}

/**
 * Environment that routes a child process through the proxy (empty when it is off). Local
 * proxies such as Clash serve HTTP and SOCKS5 on one "mixed" port, so ALL_PROXY uses it too.
 * Loopback stays direct: agents must reach the broker on 127.0.0.1.
 */
export function proxyEnv(settings: BackendSettings = loadSettings()): Record<string, string> {
  if (!settings.proxy.enabled) return {};
  const http = `http://127.0.0.1:${settings.proxy.port}`;
  const socks = `socks5://127.0.0.1:${settings.proxy.port}`;
  const direct = "localhost,127.0.0.1,::1";
  return {
    http_proxy: http, https_proxy: http, HTTP_PROXY: http, HTTPS_PROXY: http,
    all_proxy: socks, ALL_PROXY: socks,
    no_proxy: direct, NO_PROXY: direct,
  };
}

/** Whether something accepts connections on 127.0.0.1:<port> (a quick check before saving). */
export async function portListening(port: number, timeoutMs = 1500): Promise<boolean> {
  return new Promise((resolve) => {
    let done = false;
    const finish = (ok: boolean, sock?: { end(): void }) => {
      if (done) return;
      done = true;
      try { sock?.end(); } catch { /* closed */ }
      resolve(ok);
    };
    setTimeout(() => finish(false), timeoutMs);
    Bun.connect({
      hostname: "127.0.0.1",
      port,
      socket: { open: (s) => finish(true, s), error: () => finish(false), data() {}, connectError: () => finish(false) },
    }).catch(() => finish(false));
  });
}
