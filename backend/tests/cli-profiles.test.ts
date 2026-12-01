/**
 * Agent CLIs (agent type "custom"): profiles, the argument template, where the team-tools
 * server is written for each CLI, and reading any CLI's output into the activity timeline.
 */
import { test, expect, describe, beforeEach, afterAll } from "bun:test";
import * as fs from "node:fs";
import * as os from "node:os";
import * as path from "node:path";

const tmp = fs.mkdtempSync(path.join(os.tmpdir(), "synetheon-clis-"));
process.env.MULTIAGENTS_CLIS_FILE = path.join(tmp, "clis.json");
process.env.MULTIAGENTS_PROVIDERS_FILE = path.join(tmp, "providers.json");

const { CLI_PRESETS, loadCliProfiles, saveCliProfile, deleteCliProfile, getCliProfile, buildCliArgv, writeCliMcpConfig } = await import("../shared/cli-profiles.ts");
const { cliActivity, TextActivity } = await import("../orchestrator/activity.ts");
const { saveProvider, claudeProviderEnv } = await import("../shared/providers.ts");

afterAll(() => fs.rmSync(tmp, { recursive: true, force: true }));
beforeEach(() => fs.rmSync(process.env.MULTIAGENTS_CLIS_FILE!, { force: true }));

const entry = { command: "/bin/bun", args: ["cli.ts", "mcp-server", "--agent-type", "custom"] };

describe("profiles", () => {
  test("presets are listed, each with a {prompt} argument", () => {
    const list = loadCliProfiles();
    expect(list.map((p) => p.id)).toEqual(expect.arrayContaining(["qwen", "kimi", "iflow", "codebuddy", "copilot", "opencode"]));
    for (const p of CLI_PRESETS) {
      expect(p.args.some((a) => a.includes("{prompt}"))).toBe(true);
      if (p.mcp.kind === "file") expect(p.args.some((a) => a.includes("{mcp_file}"))).toBe(true);
    }
    expect(list.every((p) => p.builtin)).toBe(true);
  });

  test("an edited preset replaces it; deleting the edit restores the preset", () => {
    saveCliProfile({ id: "qwen", name: "Qwen Code", command: "qwen", args: ["--prompt", "{prompt}"], mcp: { kind: "settings", path: ".qwen/settings.json" }, output: "text" });
    expect(getCliProfile("qwen")!.args).toEqual(["--prompt", "{prompt}"]);
    expect(getCliProfile("qwen")!.builtin).toBe(true);
    expect(deleteCliProfile("qwen")).toBe(true);
    expect(getCliProfile("qwen")!.args).toEqual(CLI_PRESETS.find((p) => p.id === "qwen")!.args);
    expect(deleteCliProfile("qwen")).toBe(false);
  });

  test("the person's own CLI is added under a fresh id", () => {
    const p = saveCliProfile({ name: "My Agent", command: "myagent", args: "run\n{prompt}" as unknown as string[], mcp: { kind: "none" }, output: "text" });
    expect(p.id).toBe("my-agent");
    expect(p.args).toEqual(["run", "{prompt}"]);
    expect(loadCliProfiles().find((x) => x.id === "my-agent")!.builtin).toBe(false);
  });

  test("bad profiles are refused with a reason", () => {
    expect(() => saveCliProfile({ name: "X", command: "x", args: ["go"], mcp: { kind: "none" } })).toThrow("{prompt}");
    expect(() => saveCliProfile({ name: "X", command: "x", args: ["{prompt}"], mcp: { kind: "file" } })).toThrow("{mcp_file}");
    expect(() => saveCliProfile({ name: "X", command: "x", args: ["{prompt}"], mcp: { kind: "settings", path: "../outside.json" } })).toThrow("inside the project");
    expect(() => saveCliProfile({ name: "X", command: "x y", args: ["{prompt}"], mcp: { kind: "none" } })).toThrow("one executable");
  });
});

describe("argument template", () => {
  const p = { id: "t", name: "T", command: "tool", args: ["-p", "{prompt}", "--mcp", "@{mcp_file}"], model_args: ["-m", "{model}"], mcp: { kind: "file" as const }, output: "text" as const };

  test("fills the tokens, adds model args only with a model", () => {
    expect(buildCliArgv(p, { prompt: "do it", mcpFile: "/f.json", cwd: "/p" })).toEqual(["tool", "-p", "do it", "--mcp", "@/f.json"]);
    expect(buildCliArgv(p, { prompt: "do it", model: "qwen3", mcpFile: "/f.json", cwd: "/p" })).toEqual(["tool", "-p", "do it", "--mcp", "@/f.json", "-m", "qwen3"]);
  });

  test("a flag whose value is empty is dropped with it", () => {
    const q = { ...p, args: ["-p", "{prompt}", "--model", "{model}", "--cwd", "{cwd}"] };
    expect(buildCliArgv(q, { prompt: "x", cwd: "/p" })).toEqual(["tool", "-p", "x", "--cwd", "/p"]);
  });

  test("the prompt stays one argument, whatever it contains", () => {
    const prompt = 'line one\n"quoted" --not-a-flag $HOME';
    expect(buildCliArgv(p, { prompt, mcpFile: "/f", cwd: "/p" })[2]).toBe(prompt);
  });
});

describe("team-tools server per CLI", () => {
  test("file mode: a per-agent file with the agent's identity", () => {
    const dir = fs.mkdtempSync(path.join(tmp, "proj-"));
    const file = writeCliMcpConfig(getCliProfile("kimi")!, dir, 7, { ...entry, args: [...entry.args, "--slot", "7"] }, entry)!;
    expect(file).toBe(path.join(dir, ".multiagents", "mcp", "kimi-7.json"));
    expect(JSON.parse(fs.readFileSync(file, "utf-8")).mcpServers["multiagents-peer"].args).toContain("--slot");
  });

  test("settings mode: merged into the project's settings file, other settings kept", () => {
    const dir = fs.mkdtempSync(path.join(tmp, "proj-"));
    fs.mkdirSync(path.join(dir, ".qwen"));
    fs.writeFileSync(path.join(dir, ".qwen", "settings.json"), JSON.stringify({ theme: "dark", mcpServers: { other: { command: "x" } } }));
    expect(writeCliMcpConfig(getCliProfile("qwen")!, dir, 3, entry, entry)).toBeUndefined();
    const cfg = JSON.parse(fs.readFileSync(path.join(dir, ".qwen", "settings.json"), "utf-8"));
    expect(cfg.theme).toBe("dark");
    expect(Object.keys(cfg.mcpServers).sort()).toEqual(["multiagents-peer", "other"]);
    expect(cfg.mcpServers["multiagents-peer"].args).not.toContain("--slot"); // shared by every agent of this CLI
  });

  test("opencode: its own config schema", () => {
    const dir = fs.mkdtempSync(path.join(tmp, "proj-"));
    writeCliMcpConfig(getCliProfile("opencode")!, dir, 3, entry, entry);
    const cfg = JSON.parse(fs.readFileSync(path.join(dir, "opencode.json"), "utf-8"));
    expect(cfg.mcp["multiagents-peer"]).toEqual({ type: "local", command: ["/bin/bun", ...entry.args], enabled: true });
  });
});

describe("reading any CLI's output", () => {
  test("Claude-style stream-json (Qwen Code, CodeBuddy, Cursor)", () => {
    const tools = new Map();
    const call = cliActivity({ type: "assistant", message: { content: [{ type: "tool_use", id: "t1", name: "Read", input: { file_path: "a.md" } }] } }, tools);
    expect(call[0]).toMatchObject({ kind: "tool_call" });
    expect(cliActivity({ type: "user", message: { content: [{ type: "tool_result", tool_use_id: "t1", content: "hi" }] } }, tools)[0]).toMatchObject({ kind: "tool_result", detail: "hi" });
    expect(cliActivity({ type: "result", subtype: "success", usage: {} }, tools)[0]!.kind).toBe("turn_end");
  });

  test("OpenAI-style messages (Kimi CLI)", () => {
    const tools = new Map();
    const items = cliActivity({ role: "assistant", content: "Looking.", tool_calls: [{ id: "c1", function: { name: "send_message", arguments: '{"to_id":"human","message":"done"}' } }] }, tools);
    expect(items.map((i) => i.kind)).toEqual(["text", "tool_call"]);
    expect((items[1]!.data as any).team).toBe(true);
    expect(cliActivity({ role: "tool", tool_call_id: "c1", content: "Message sent" }, tools)[0]).toMatchObject({ kind: "tool_result", detail: "Message sent" });
  });

  test("Gemini CLI events", () => {
    expect(cliActivity({ type: "message", role: "assistant", content: "Hello" }, new Map())[0]).toMatchObject({ kind: "text", detail: "Hello" });
  });

  test("unknown JSON is ignored, plain text is gathered into one entry", () => {
    expect(cliActivity({ foo: 1 }, new Map())).toEqual([]);
    const got: any[] = [];
    const t = new TextActivity((i) => got.push(i));
    t.add("\x1b[32mWorking…\x1b[0m");
    t.add("");
    t.add("Done.");
    t.flush();
    t.flush();
    expect(got).toEqual([{ kind: "text", title: "Output", detail: "Working…\nDone." }]);
  });
});

describe("Claude Code on another vendor's model", () => {
  test("every model tier maps to the chosen model, the key goes in as an auth token", () => {
    const p = saveProvider({ name: "DeepSeek", base_url: "https://api.deepseek.com", api_key: "sk-test", default_model: "deepseek-chat", anthropic_base_url: "https://api.deepseek.com/anthropic/" });
    expect(p.anthropic_base_url).toBe("https://api.deepseek.com/anthropic");
    const env = claudeProviderEnv(p);
    expect(env).toMatchObject({ ANTHROPIC_BASE_URL: "https://api.deepseek.com/anthropic", ANTHROPIC_AUTH_TOKEN: "sk-test", ANTHROPIC_MODEL: "deepseek-chat", ANTHROPIC_DEFAULT_HAIKU_MODEL: "deepseek-chat" });
    expect(claudeProviderEnv(p, "deepseek-reasoner").ANTHROPIC_DEFAULT_OPUS_MODEL).toBe("deepseek-reasoner");
  });

  test("a provider without an Anthropic-compatible URL is refused", () => {
    const p = saveProvider({ name: "Plain", base_url: "https://example.com/v1", api_key: "k" });
    expect(() => claudeProviderEnv(p)).toThrow("Anthropic-compatible");
  });
});

describe("project sandbox and CLI state folders", async () => {
  const { safeStateDir, seatbeltProfile } = await import("../orchestrator/confinement.ts");
  test("a CLI's own state folder is writable, credentials and login scripts never", () => {
    for (const ok of [".copilot", ".qwen", ".local/share/opencode", ".config/opencode"]) expect(safeStateDir(ok)).toBe(true);
    for (const bad of ["", ".", "..", "../x", "/etc", ".ssh", ".ssh/keys", ".aws", ".zshrc", ".bashrc", ".config", ".local", "Library/LaunchAgents", ".config/git", "Documents"]) expect(safeStateDir(bad)).toBe(false);
    const profile = seatbeltProfile("/tmp", [".copilot", ".ssh"]);
    expect(profile).toContain("/.copilot\"");
    expect(profile).not.toContain("/.ssh\"");
  });
});
