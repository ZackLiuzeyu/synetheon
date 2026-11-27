/** Backend settings (shared/settings.ts): the network proxy for agents. */
import { test, expect, beforeEach, afterAll, describe } from "bun:test";
import * as fs from "node:fs";
import * as os from "node:os";
import * as path from "node:path";
import { loadSettings, saveProxySettings, proxyEnv, proxyUrl, portListening, validPort } from "../shared/settings.ts";

const dir = fs.mkdtempSync(path.join(os.tmpdir(), "settings-"));
const file = path.join(dir, "nested", "settings.json");
const saved = process.env.MULTIAGENTS_SETTINGS_FILE;
process.env.MULTIAGENTS_SETTINGS_FILE = file;

beforeEach(() => fs.rmSync(path.join(dir, "nested"), { recursive: true, force: true }));
afterAll(() => {
  if (saved === undefined) delete process.env.MULTIAGENTS_SETTINGS_FILE;
  else process.env.MULTIAGENTS_SETTINGS_FILE = saved;
  fs.rmSync(dir, { recursive: true, force: true });
});

describe("proxy setting", () => {
  test("is off by default, and off means no proxy variables at all", () => {
    expect(loadSettings().proxy.enabled).toBe(false);
    expect(proxyEnv()).toEqual({});
    expect(proxyUrl()).toBeNull();
  });

  test("on: every proxy variable points at the local port, loopback stays direct", () => {
    saveProxySettings({ enabled: true, port: 3067 });
    const env = proxyEnv();
    for (const k of ["http_proxy", "https_proxy", "HTTP_PROXY", "HTTPS_PROXY"]) expect(env[k]).toBe("http://127.0.0.1:3067");
    expect(env.ALL_PROXY).toBe("socks5://127.0.0.1:3067");
    expect(env.NO_PROXY).toBe("localhost,127.0.0.1,::1");
    expect(env.no_proxy).toBe(env.NO_PROXY);
    expect(proxyUrl()).toBe("http://127.0.0.1:3067");
  });

  test("saving keeps other keys in the file and survives a reload", () => {
    fs.mkdirSync(path.dirname(file), { recursive: true });
    fs.writeFileSync(file, JSON.stringify({ other: 1 }));
    saveProxySettings({ enabled: false, port: 1080 });
    expect(JSON.parse(fs.readFileSync(file, "utf-8"))).toEqual({ other: 1, proxy: { enabled: false, port: 1080 } });
    expect(loadSettings().proxy).toEqual({ enabled: false, port: 1080 });
  });

  test("rejects bad ports; a broken or hand-edited file falls back to defaults", () => {
    for (const p of [0, 65536, 80.5, NaN]) expect(() => saveProxySettings({ enabled: true, port: p })).toThrow(/1 to 65535/);
    expect(validPort("3067")).toBe(false);
    fs.mkdirSync(path.dirname(file), { recursive: true });
    fs.writeFileSync(file, "{not json");
    expect(loadSettings().proxy).toEqual({ enabled: false, port: 7890 });
    fs.writeFileSync(file, JSON.stringify({ proxy: { enabled: "yes", port: "3067" } }));
    expect(loadSettings().proxy).toEqual({ enabled: false, port: 7890 });
  });

  test("portListening tells an open port from a closed one", async () => {
    const server = Bun.listen({ hostname: "127.0.0.1", port: 0, socket: { data() {} } });
    try {
      expect(await portListening(server.port)).toBe(true);
    } finally {
      server.stop(true);
    }
    expect(await portListening(server.port, 500)).toBe(false);
  });
});
