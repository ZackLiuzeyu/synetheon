/** Install commands follow the OS: no bash pipelines on Windows, uv's own installer per shell. */
import { describe, expect, test } from "bun:test";
import { installFor } from "../shared/setup.ts";
import { CLI_PRESETS } from "../shared/cli-profiles.ts";

const preset = (id: string) => CLI_PRESETS.find((p) => p.id === id)!;

describe("install commands per OS", () => {
  test("a curl | bash installer is not offered on Windows", () => {
    expect(installFor(preset("cursor"), "darwin").join("\n")).toContain("| bash");
    expect(installFor(preset("cursor"), "win32")).toEqual([]);
  });
  test("uv-based tools say how to get uv in this OS's shell", () => {
    expect(installFor(preset("kimi"), "win32")[0]).toContain("install.ps1");
    expect(installFor(preset("kimi"), "darwin")[0]).toContain("install.sh");
  });
  test("no preset shows a macOS-only command on Windows", () => {
    for (const p of CLI_PRESETS) {
      for (const line of installFor(p, "win32")) expect(line).not.toMatch(/\bbrew\b|\| *(ba|z)?sh\b|xcode-select/);
    }
  });
});
