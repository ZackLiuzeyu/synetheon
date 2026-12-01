/** Compute on a server: SSH hosts, the project's tools/ scripts and what agents are told. */
import { describe, expect, test } from "bun:test";
import * as fs from "node:fs";
import * as os from "node:os";
import * as path from "node:path";
import { sshHosts, validRemote, defaultRemoteDir, installRemoteTools, remoteBriefing, remoteScripts } from "../shared/remote.ts";

describe("compute on a server", () => {
  test("hosts come from ~/.ssh/config, without wildcards", () => {
    const f = path.join(fs.mkdtempSync(path.join(os.tmpdir(), "ssh-")), "config");
    fs.writeFileSync(f, "Host lab\n  HostName biotree.top\nHost lab-origin other\n  Port 22\nHost *\n  ServerAliveInterval 30\n");
    expect(sshHosts(f)).toEqual(["lab", "lab-origin", "other"]);
    expect(sshHosts("/nonexistent")).toEqual([]);
  });

  test("host and folder are checked; a default folder per project", () => {
    expect(validRemote({ host: "lab", dir: "~/synetheon/sle" })).toEqual({ host: "lab", dir: "~/synetheon/sle" });
    expect(() => validRemote({ host: "lab; rm -rf ~", dir: "~/x" })).toThrow("Host name");
    expect(() => validRemote({ host: "lab", dir: "~/x; rm -rf ~" })).toThrow("plain path");
    expect(validRemote(null)).toBeNull();
    expect(defaultRemoteDir("SLE paper", "/Users/me/synetheon-sle-paper")).toBe("~/synetheon/synetheon-sle-paper");
  });

  test("the scripts carry the lessons of the first run: no multiplexing, retries, waiting in the turn", () => {
    const s = remoteScripts({ host: "lab", dir: "~/synetheon/sle" });
    expect(s["lab.sh"]).toContain("ControlPath=none");
    expect(s["lab.sh"]).toContain("ssh -o BatchMode=yes");
    expect(s["lab.sh"]).toContain(" lab \"mkdir -p ~/synetheon/sle && cd ~/synetheon/sle");
    expect(s["lab.sh"]).toContain("[ $code -ne 255 ] && exit $code");
    expect(s["lab-push.sh"]).toContain("lab:synetheon/sle/");
    expect(s["lab-pull.sh"]).toContain("--max-size=50m");
    expect(s["lab-wait.sh"]).toContain("still running after");
  });

  test("installed as executables in tools/, and every agent is told how to use them", () => {
    const dir = fs.mkdtempSync(path.join(os.tmpdir(), "proj-"));
    const written = installRemoteTools(dir, { host: "lab", dir: "~/synetheon/sle" });
    expect(written.sort()).toEqual(["tools/lab-pull.sh", "tools/lab-push.sh", "tools/lab-wait.sh", "tools/lab.sh"]);
    expect(fs.statSync(path.join(dir, "tools", "lab.sh")).mode & 0o111).toBeTruthy();
    const b = remoteBriefing({ host: "lab", dir: "~/synetheon/sle" });
    expect(b).toContain("COMPUTE ON THE SERVER (lab)");
    expect(b).toContain("tools/lab-wait.sh");
    // An agent whose own sandbox cannot reach the server knows how to work around it with the team
    expect(b).toContain("asks a teammate who can reach the server");
    // The bash in the scripts parses
    for (const f of written) expect(Bun.spawnSync(["bash", "-n", path.join(dir, f)]).exitCode).toBe(0);
  });
});

describe("pulling results back", () => {
  test("keeps local files that are newer than the server's (seen live: a pull overwrote an audit edited locally)", () => {
    const s = remoteScripts({ host: "lab", dir: "~/synetheon/sle" });
    expect(s["lab-pull.sh"]!.match(/rsync -azu /g)?.length).toBe(2);
  });
});
