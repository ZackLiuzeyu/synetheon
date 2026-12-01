/**
 * APNs push: the JWT Apple checks, the request it receives, and devices Apple says are gone.
 * A local HTTP/2 server stands in for api.push.apple.com.
 */
import { describe, expect, test, afterAll } from "bun:test";
import * as http2 from "node:http2";
import { generateKeyPairSync, createVerify } from "node:crypto";
import { apnsJwt, saveConfig, registerDevice, loadDevices, pushToAll } from "../shared/push.ts";

const { privateKey, publicKey } = generateKeyPairSync("ec", { namedCurve: "P-256" });
const pem = privateKey.export({ type: "pkcs8", format: "pem" }).toString();
const seen: Array<{ path: string; headers: http2.IncomingHttpHeaders; body: string }> = [];
const server = http2.createServer((req, res) => {
  let body = "";
  req.on("data", (c) => { body += c; });
  req.on("end", () => {
    seen.push({ path: String(req.headers[":path"]), headers: req.headers, body });
    const gone = String(req.headers[":path"]).includes("dead");
    res.writeHead(gone ? 410 : 200, { "content-type": "application/json" });
    res.end(gone ? JSON.stringify({ reason: "Unregistered" }) : "");
  });
});
await new Promise<void>((r) => server.listen(0, "127.0.0.1", () => r()));
process.env.MULTIAGENTS_APNS_HOST = `http://127.0.0.1:${(server.address() as { port: number }).port}`;
afterAll(() => server.close());

describe("APNs", () => {
  test("the JWT is ES256, names the key and team, and verifies with the key's public half", () => {
    const c = saveConfig({ team_id: "M2TQK4C32H", key_id: "ABCDE12345", key: pem, bundle_id: "com.punovia.synetheon" });
    const jwt = apnsJwt(c, 1_800_000_000_000);
    const [h, p, sig] = jwt.split(".");
    const dec = (x: string) => JSON.parse(Buffer.from(x.replace(/-/g, "+").replace(/_/g, "/"), "base64").toString());
    expect(dec(h!)).toEqual({ alg: "ES256", kid: "ABCDE12345" });
    expect(dec(p!)).toEqual({ iss: "M2TQK4C32H", iat: 1_800_000_000 });
    const v = createVerify("SHA256");
    v.update(`${h}.${p}`);
    expect(v.verify({ key: publicKey, dsaEncoding: "ieee-p1363" }, Buffer.from(sig!.replace(/-/g, "+").replace(/_/g, "/"), "base64"))).toBe(true);
  });

  test("a bad key or ids are refused with a reason", () => {
    expect(() => saveConfig({ team_id: "x", key_id: "ABCDE12345", key: pem, bundle_id: "a.b" })).toThrow(/Team ID/);
  });

  test("an alert reaches every device in its language; a device Apple says is gone is dropped", async () => {
    const alive = "a".repeat(64), dead = "dead".padEnd(64, "0");
    registerDevice({ token: alive, platform: "ios", env: "production", lang: "zh", name: "iPhone" });
    registerDevice({ token: dead, platform: "macos", env: "production", lang: "en", name: "Mac" });
    const r = await pushToAll({ zh: { title: "分析员 等你批准", body: "rm -rf build" }, en: { title: "Analyst is waiting for your approval", body: "rm -rf build" } }, { session: "s1", kind: "approval" });
    expect(r.map((x) => x.ok).sort()).toEqual([false, true]);
    const zh = seen.find((x) => x.path === `/3/device/${alive}`)!;
    expect(zh.headers["apns-topic"]).toBe("com.punovia.synetheon");
    expect(zh.headers["apns-push-type"]).toBe("alert");
    expect(String(zh.headers.authorization)).toStartWith("bearer ");
    expect(JSON.parse(zh.body)).toMatchObject({ aps: { alert: { title: "分析员 等你批准" }, "thread-id": "s1" }, kind: "approval" });
    expect(loadDevices().map((d) => d.token)).toEqual([alive]);
  });
});
