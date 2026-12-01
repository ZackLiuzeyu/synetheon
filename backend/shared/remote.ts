// ============================================================================
// Synetheon — compute on a server (a team's data and analysis run over SSH)
// ============================================================================
// A session with config.remote = { host, dir } gets four scripts in the project's
// tools/ folder, and every agent is told to use them: data downloads and analyses
// run on the server (cores, memory, network access the laptop lacks); scripts are
// written locally and kept in git; results and figures come back for the manuscript.
//
// Lessons from the first real run, built in: the project sandbox cannot write
// ~/.ssh, so connections are not multiplexed (a reused connection also hung for
// good after the link dropped); dropped connections are retried; and a job left
// running in the background wakes nobody, so lab-wait.sh keeps the agent in its
// turn until the job ends.
// ============================================================================

import * as fs from "node:fs";
import * as path from "node:path";
import { homedir } from "node:os";

export interface RemoteConfig {
  /** A Host from ~/.ssh/config (key-based login), e.g. "lab" */
  host: string;
  /** The project's folder on the server, e.g. "~/synetheon/sle-paper" */
  dir: string;
}

/** Hosts the person can pick: the Host entries of ~/.ssh/config (no wildcards). */
export function sshHosts(configPath = path.join(process.env.HOME ?? homedir(), ".ssh", "config")): string[] {
  let text = "";
  try { text = fs.readFileSync(configPath, "utf-8"); } catch { return []; }
  const hosts = new Set<string>();
  for (const line of text.split("\n")) {
    const m = /^\s*Host\s+(.+)$/i.exec(line);
    if (!m) continue;
    for (const h of m[1]!.trim().split(/\s+/)) if (!/[*?!]/.test(h)) hosts.add(h);
  }
  return [...hosts];
}

export function validRemote(r: unknown): RemoteConfig | null {
  if (!r || typeof r !== "object") return null;
  const host = String((r as RemoteConfig).host ?? "").trim();
  const dir = String((r as RemoteConfig).dir ?? "").trim();
  if (!/^[A-Za-z0-9._-]+$/.test(host)) throw new Error("The SSH host is a Host name from ~/.ssh/config (letters, digits, . _ -)");
  if (!dir || /['"`$\\;|&<>\s]/.test(dir.replace(/^~\//, ""))) throw new Error("The server folder is a plain path such as ~/synetheon/my-project");
  return { host, dir };
}

/** A default server folder for a session. */
export function defaultRemoteDir(sessionName: string, projectDir: string): string {
  const slug = (path.basename(projectDir) || sessionName).toLowerCase().replace(/[^a-z0-9._-]+/g, "-").replace(/^-|-$/g, "") || "project";
  return `~/synetheon/${slug}`;
}

const SSH_OPTS = "-o BatchMode=yes -o ServerAliveInterval=15 -o ServerAliveCountMax=3 -o ConnectTimeout=20 -o ControlPath=none";

/** The scripts, with the host and folder filled in. */
export function remoteScripts(r: RemoteConfig): Record<string, string> {
  const dir = r.dir.replace(/^~\//, "");   // relative to the remote home, for ssh and rsync
  const remoteCd = `cd ~/${dir}`;
  return {
    "lab.sh": `#!/bin/bash
# Run a command on the server (${r.host}), inside the project's copy there (~/${dir}).
#   tools/lab.sh 'Rscript analysis/01_download.R'
#   tools/lab.sh 'nohup Rscript analysis/02_qc.R > logs/02_qc.log 2>&1 &'   # long jobs: background + log,
#   then tools/lab-wait.sh logs/02_qc.log                                    # and wait in the same turn
# Data downloads and analyses run on the server, not on this computer (written by Synetheon).
# Each call opens its own connection; a dropped connection (exit 255) is retried 3 times.
for try in 1 2 3; do
  ssh ${SSH_OPTS} ${r.host} "mkdir -p ~/${dir} && ${remoteCd} && mkdir -p logs && $*"
  code=$?
  [ $code -ne 255 ] && exit $code
  echo "lab.sh: connection failed (try $try/3), retrying in 10 s" >&2
  sleep 10
done
exit 255
`,
    "lab-push.sh": `#!/bin/bash
# Copy the project's scripts and small inputs to the server (not data/, results/, figures/: those live there).
here="$(cd "$(dirname "$0")/.." && pwd)"
"$here/tools/lab.sh" true >/dev/null || exit $?
rsync -az -e "ssh ${SSH_OPTS}" --exclude '.git' --exclude '.multiagents' --exclude '.claude' --exclude '.agents' --exclude '.codex' \\
  --exclude 'data/' --exclude 'results/' --exclude 'figures/' --exclude '*.docx' "$here/" ${r.host}:${dir}/
echo "pushed scripts to ${r.host}:~/${dir}"
`,
    "lab-pull.sh": `#!/bin/bash
# Bring results back from the server: results/, figures/ and logs/ (raw data stays there).
# A local file newer than the server's copy (edited here since) is kept, not overwritten.
# Or name paths: tools/lab-pull.sh results/summary.md figures/panels
here="$(cd "$(dirname "$0")/.." && pwd)"
SSH="ssh ${SSH_OPTS}"
if [ $# -gt 0 ]; then
  for p in "$@"; do mkdir -p "$here/$(dirname "$p")"; rsync -azu -e "$SSH" "${r.host}:${dir}/$p" "$here/$p"; done
else
  for d in results figures logs; do rsync -azu -e "$SSH" --exclude '*.rds' --exclude '*.RData' --max-size=50m "${r.host}:${dir}/$d/" "$here/$d/" 2>/dev/null || true; done
fi
echo "pulled from ${r.host}:~/${dir}"
`,
    "lab-wait.sh": `#!/bin/bash
# Wait for a background job on the server, then show the end of its log.
#   tools/lab-wait.sh logs/02_qc.log [pattern] [minutes]
# Returns when the log matches the pattern (default: DONE|Error|Execution halted|Traceback), when the job
# no longer runs, or after <minutes> (default 9; call it again to keep waiting).
here="$(cd "$(dirname "$0")/.." && pwd)"
log="$1"; pat="\${2:-DONE|Error|ERROR|Execution halted|Traceback}"; mins="\${3:-9}"
[ -z "$log" ] && { echo "usage: tools/lab-wait.sh <log> [pattern] [minutes]" >&2; exit 2; }
end=$(( $(date +%s) + mins * 60 ))
while :; do
  out=$("$here/tools/lab.sh" "if grep -qE '$pat' '$log' 2>/dev/null; then echo __MATCH__; elif ! fuser '$log' >/dev/null 2>&1 && ! pgrep -u \\$USER -f \\"\\$(basename '$log' .log)\\" >/dev/null; then echo __ENDED__; else echo __RUNNING__; fi" 2>/dev/null | tail -1)
  case "$out" in
    __MATCH__) echo "== $log: pattern found"; break ;;
    __ENDED__) echo "== $log: job no longer running"; break ;;
  esac
  if [ "$(date +%s)" -ge "$end" ]; then echo "== $log: still running after $mins min (call again to keep waiting)"; break; fi
  sleep 30
done
"$here/tools/lab.sh" "tail -n 25 '$log'"
`,
  };
}

/** Write the scripts into the project's tools/ folder (overwriting Synetheon's own earlier copies). */
export function installRemoteTools(projectDir: string, r: RemoteConfig): string[] {
  const dir = path.join(projectDir, "tools");
  fs.mkdirSync(dir, { recursive: true });
  const written: string[] = [];
  for (const [name, body] of Object.entries(remoteScripts(r))) {
    const file = path.join(dir, name);
    fs.writeFileSync(file, body, { mode: 0o755 });
    fs.chmodSync(file, 0o755);
    written.push(path.join("tools", name));
  }
  return written;
}

/** What every agent of such a session is told up front. */
export function remoteBriefing(r: RemoteConfig): string {
  return [
    `COMPUTE ON THE SERVER (${r.host}): download data and run every analysis on the server, not on this computer.`,
    `- tools/lab.sh '<command>' runs in the project's copy there (${r.dir}); long jobs: tools/lab.sh 'nohup Rscript analysis/x.R > logs/x.log 2>&1 &', then tools/lab-wait.sh logs/x.log (repeat until it says the job ended) — never end your turn with a job still running, nobody will tell you when it finishes.`,
    "- Write scripts locally under analysis/ (kept in git), tools/lab-push.sh them, run them there; tools/lab-pull.sh brings results/, figures/ and logs/ back. Numbers and figures in the manuscript come from the pulled files.",
    "- Figure assembly (assemble_figure.R) and md2docx run locally. The connection drops now and then: the tools retry; if a command keeps failing, say so instead of working around it on this computer.",
    ...(process.platform === "win32"
      ? ["- On Windows these are bash scripts: run them as bash tools/lab.sh '<command>' (Git Bash, which Git for Windows installs)."]
      : []),
    "- Some agents' own command sandbox cannot reach the server (e.g. \"Could not resolve hostname\"): such an agent reviews the pulled files locally and asks a teammate who can reach the server to run or pull what it needs (an independent recomputation goes to a teammate of another vendor).",
  ].join("\n");
}
