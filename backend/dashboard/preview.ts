// ============================================================================
// Synetheon — previews for files the client cannot show by itself
// ============================================================================
// GET /api/fs/image?path=&max=   → a PNG of any image the system can read (TIFF, HEIC, PSD,
//                                  EPS, JPEG 2000, camera RAW, EXR, ICNS…), or of the first page
//                                  of a document (Keynote, Pages, Numbers, old Office) through
//                                  Quick Look. Converted once per file version, cached.
// GET /api/fs/html?path=         → HTML for documents and containers: Word/RTF/ODT (textutil),
//                                  spreadsheets (xlsx/ods), slides (pptx), Jupyter notebooks,
//                                  archive listings (zip/tar).
// Converters: sips and qlmanage (macOS), ImageMagick (`magick` / `convert`) anywhere it is installed.
// ============================================================================

import * as fs from "node:fs";
import * as os from "node:os";
import * as path from "node:path";
import { createHash } from "node:crypto";
import { spawnSync } from "node:child_process";
import { readZipEntry } from "./files.ts";

/** Documents whose first page Quick Look can draw (macOS) */
export const QUICKLOOK_DOCS = new Set(["key", "pages", "numbers", "xls", "ppt", "pps", "pot", "dot", "xlt", "sketch", "graffle", "vsd", "vsdx", "pub", "odp", "odg", "epub", "mobi", "usdz", "stl", "obj"]);

const CACHE = path.join(os.homedir(), ".multiagents", "preview-cache");
const isMac = process.platform === "darwin";

function which(cmd: string): string | null {
  return Bun.which(cmd) ?? (isMac && fs.existsSync(`/usr/bin/${cmd}`) ? `/usr/bin/${cmd}` : null);
}

function run(cmd: string, args: string[], timeoutMs = 60_000): { ok: boolean; out: string; err: string } {
  const r = spawnSync(cmd, args, { timeout: timeoutMs, maxBuffer: 64 * 1024 * 1024 });
  return { ok: r.status === 0, out: r.stdout?.toString("utf8") ?? "", err: (r.stderr?.toString("utf8") ?? "") + (r.error ? String(r.error) : "") };
}

function cacheKey(abs: string, tag: string): string {
  const st = fs.statSync(abs);
  return createHash("sha1").update(`${abs}\0${st.size}\0${st.mtimeMs}\0${tag}`).digest("hex");
}

/** A PNG of the file, at most `max` px on its long side. Throws with the reason when nothing can read it. */
export function imagePng(abs: string, max = 2400): string {
  fs.mkdirSync(CACHE, { recursive: true });
  const out = path.join(CACHE, `${cacheKey(abs, `png${max}`)}.png`);
  if (fs.existsSync(out) && fs.statSync(out).size > 0) return out;
  const tries: string[] = [];
  const ok = () => fs.existsSync(out) && fs.statSync(out).size > 0;

  // 1. sips (macOS): TIFF, HEIC, PSD, JPEG 2000, RAW, EXR, TGA, PICT, ICNS, PDF…
  const sips = isMac ? which("sips") : null;
  if (sips) {
    const r = run(sips, ["-s", "format", "png", "-Z", String(max), abs, "--out", out]);
    if (ok()) return out;
    tries.push(`sips: ${r.err.trim().split("\n").pop() ?? "failed"}`);
  }
  // 2. ImageMagick: EPS/PS/AI (with Ghostscript), XCF, EMF, and everything sips lacks
  for (const im of ["magick", "convert"]) {
    const bin = which(im);
    if (!bin) continue;
    const r = run(bin, [`${abs}[0]`, "-auto-orient", "-resize", `${max}x${max}>`, out]);
    if (ok()) return out;
    tries.push(`${im}: ${r.err.trim().split("\n").pop() ?? "failed"}`);
    break;
  }
  // 3. Quick Look (macOS): Keynote, Pages, Numbers, old Office, Sketch… — the first page as a picture
  // (documents only: for anything else Quick Look draws a generic icon, which is no preview)
  const ql = isMac && QUICKLOOK_DOCS.has(path.extname(abs).slice(1).toLowerCase()) ? which("qlmanage") : null;
  if (ql) {
    const dir = fs.mkdtempSync(path.join(os.tmpdir(), "syn-ql-"));
    try {
      run(ql, ["-t", "-s", String(max), "-o", dir, abs], 30_000);
      const made = fs.readdirSync(dir).find((f) => f.endsWith(".png"));
      if (made) {
        fs.copyFileSync(path.join(dir, made), out);
        if (ok()) return out;
      }
      tries.push("Quick Look: no picture");
    } finally {
      fs.rmSync(dir, { recursive: true, force: true });
    }
  }
  const hint = process.platform === "win32" ? "winget install ImageMagick.ImageMagick" : process.platform === "darwin" ? "brew install imagemagick" : "sudo apt install imagemagick";
  throw new Error(tries.length ? `Cannot convert this file to an image (${tries.join("; ")})` : `No image converter on this computer — install ImageMagick: ${hint}`);
}

// --- HTML views ---

const CSS = `
:root{color-scheme:light dark;--ink:#1c2230;--paper:#fffdf8;--line:#e2d6be;--gold:#a8864a;--hint:#7a715f;--alt:#f6f1e7}
@media (prefers-color-scheme:dark){:root{--ink:#ece5d6;--paper:#181b23;--line:#3a3528;--gold:#c9a96e;--hint:#9c9383;--alt:#20232c}}
body{margin:0;padding:22px 26px;background:var(--paper);color:var(--ink);font:14px/1.65 "Songti SC","STSong","Source Han Serif SC",Georgia,serif}
h1,h2,h3{font-weight:600;letter-spacing:.04em;margin:1.2em 0 .5em}
h2{font-size:15px;color:var(--gold);border-bottom:.8px solid var(--line);padding-bottom:4px}
table{border-collapse:collapse;font-size:12.5px;margin:6px 0 18px}
td,th{border:.8px solid var(--line);padding:4px 9px;vertical-align:top;white-space:pre-wrap}
th{background:var(--alt);font-weight:600;color:var(--hint);text-align:center}
tr:nth-child(even) td{background:color-mix(in srgb,var(--alt) 45%,transparent)}
pre,code{font:12.5px/1.5 Menlo,Consolas,monospace}
pre{background:var(--alt);border:.8px solid var(--line);border-radius:6px;padding:10px 12px;overflow:auto;white-space:pre-wrap}
.cell{margin:0 0 14px}.tag{font:11px Menlo,monospace;color:var(--hint)}
.out{border-left:2px solid var(--gold);padding-left:10px;margin-top:6px}
img{max-width:100%}
.slide{border:.8px solid var(--line);border-radius:8px;padding:14px 18px;margin:0 0 16px;background:var(--paper)}
.note{color:var(--hint);font-size:12px}
`;

const esc = (s: string) => s.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;").replace(/"/g, "&quot;");
const unxml = (s: string) =>
  s.replace(/&lt;/g, "<").replace(/&gt;/g, ">").replace(/&quot;/g, '"').replace(/&apos;/g, "'")
    .replace(/&#(\d+);/g, (_, d) => String.fromCodePoint(Number(d)))
    .replace(/&#x([0-9a-f]+);/gi, (_, h) => String.fromCodePoint(parseInt(h, 16)))
    .replace(/&amp;/g, "&");
const page = (body: string) => `<!doctype html><html><head><meta charset="utf-8"><meta name="viewport" content="width=device-width"><style>${CSS}</style></head><body>${body}</body></html>`;

/** Every entry of a zip file (name and uncompressed size). */
export function zipEntries(buf: Buffer): Array<{ name: string; size: number }> {
  let eocd = -1;
  for (let i = buf.length - 22; i >= Math.max(0, buf.length - 65_557); i--) {
    if (buf.readUInt32LE(i) === 0x06054b50) { eocd = i; break; }
  }
  if (eocd < 0) return [];
  const count = buf.readUInt16LE(eocd + 10);
  let p = buf.readUInt32LE(eocd + 16);
  const out: Array<{ name: string; size: number }> = [];
  for (let n = 0; n < count && p + 46 <= buf.length; n++) {
    if (buf.readUInt32LE(p) !== 0x02014b50) break;
    const nameLen = buf.readUInt16LE(p + 28);
    out.push({ name: buf.toString("utf8", p + 46, p + 46 + nameLen), size: buf.readUInt32LE(p + 24) });
    p += 46 + nameLen + buf.readUInt16LE(p + 30) + buf.readUInt16LE(p + 32);
  }
  return out;
}

const MAX_ROWS = 1000, MAX_COLS = 60;

function colIndex(ref: string): number {
  const letters = /^[A-Z]+/.exec(ref)?.[0] ?? "A";
  let n = 0;
  for (const ch of letters) n = n * 26 + (ch.charCodeAt(0) - 64);
  return n - 1;
}

function tableHtml(rows: string[][], truncated: boolean): string {
  const width = Math.min(MAX_COLS, Math.max(0, ...rows.map((r) => r.length)));
  const head = `<tr><th></th>${Array.from({ length: width }, (_, i) => `<th>${i < 26 ? String.fromCharCode(65 + i) : String.fromCharCode(64 + Math.floor(i / 26)) + String.fromCharCode(65 + (i % 26))}</th>`).join("")}</tr>`;
  const body = rows.map((r, i) => `<tr><th>${i + 1}</th>${Array.from({ length: width }, (_, j) => `<td>${esc(r[j] ?? "")}</td>`).join("")}</tr>`).join("");
  return `<table>${head}${body}</table>${truncated ? `<p class="note">First ${MAX_ROWS} rows shown.</p>` : ""}`;
}

function xlsxHtml(buf: Buffer): string {
  const text = (n: string) => readZipEntry(buf, n)?.toString("utf8") ?? "";
  const shared = [...text("xl/sharedStrings.xml").matchAll(/<si>([\s\S]*?)<\/si>/g)].map((m) =>
    unxml([...m[1]!.matchAll(/<t[^>]*>([\s\S]*?)<\/t>/g)].map((t) => t[1]).join("")));
  const rels = new Map([...text("xl/_rels/workbook.xml.rels").matchAll(/<Relationship[^>]*Id="([^"]+)"[^>]*Target="([^"]+)"/g)].map((m) => [m[1]!, m[2]!]));
  const sheets = [...text("xl/workbook.xml").matchAll(/<sheet [^>]*name="([^"]+)"[^>]*r:id="([^"]+)"/g)];
  const parts: string[] = [];
  for (const [, name, rid] of sheets) {
    const target = (rels.get(rid!) ?? "").replace(/^\/?xl\//, "");
    const xml = text(`xl/${target}`);
    const rows: string[][] = [];
    let truncated = false;
    for (const r of xml.matchAll(/<row[^>]*?(?:r="(\d+)")?[^>]*>([\s\S]*?)<\/row>/g)) {
      if (rows.length >= MAX_ROWS) { truncated = true; break; }
      const idx = r[1] ? Number(r[1]) - 1 : rows.length;
      while (rows.length < idx && rows.length < MAX_ROWS) rows.push([]);
      const row: string[] = [];
      for (const c of r[2]!.matchAll(/<c ([^>]*?)(?:\/>|>([\s\S]*?)<\/c>)/g)) {
        const ref = /r="([A-Z]+)\d+"/.exec(c[1]!)?.[1] ?? "";
        const type = /t="([^"]+)"/.exec(c[1]!)?.[1];
        const inner = c[2] ?? "";
        const v = /<v>([\s\S]*?)<\/v>/.exec(inner)?.[1];
        let val = type === "s" && v !== undefined ? shared[Number(v)] ?? "" : type === "inlineStr" ? unxml([...inner.matchAll(/<t[^>]*>([\s\S]*?)<\/t>/g)].map((t) => t[1]).join("")) : unxml(v ?? "");
        if (type === "b") val = val === "1" ? "TRUE" : "FALSE";
        const j = ref ? colIndex(ref) : row.length;
        if (j < MAX_COLS) row[j] = val;
      }
      rows.push(row);
    }
    parts.push(`<h2>${esc(unxml(name!))}</h2>${tableHtml(rows, truncated)}`);
  }
  return parts.join("") || '<p class="note">No sheets found.</p>';
}

function odsHtml(buf: Buffer): string {
  const xml = readZipEntry(buf, "content.xml")?.toString("utf8") ?? "";
  const parts: string[] = [];
  for (const t of xml.matchAll(/<table:table [^>]*table:name="([^"]*)"[^>]*>([\s\S]*?)<\/table:table>/g)) {
    const rows: string[][] = [];
    let truncated = false;
    for (const r of t[2]!.matchAll(/<table:table-row([^>]*)>([\s\S]*?)<\/table:table-row>/g)) {
      if (rows.length >= MAX_ROWS) { truncated = true; break; }
      const row: string[] = [];
      for (const c of r[2]!.matchAll(/<table:(?:covered-)?table-cell([^>]*?)(?:\/>|>([\s\S]*?)<\/table:(?:covered-)?table-cell>)/g)) {
        const rep = Math.min(Number(/table:number-columns-repeated="(\d+)"/.exec(c[1]!)?.[1] ?? 1), MAX_COLS);
        const val = unxml([...(c[2] ?? "").matchAll(/<text:p[^>]*>([\s\S]*?)<\/text:p>/g)].map((p) => p[1]!.replace(/<[^>]+>/g, "")).join("\n"));
        for (let i = 0; i < rep && row.length < MAX_COLS; i++) row.push(val);
      }
      while (row.length && !row[row.length - 1]) row.pop();
      const rrep = Math.min(Number(/table:number-rows-repeated="(\d+)"/.exec(r[1]!)?.[1] ?? 1), 50);
      for (let i = 0; i < rrep && rows.length < MAX_ROWS; i++) rows.push(row);
    }
    while (rows.length && !rows[rows.length - 1]!.length) rows.pop();
    parts.push(`<h2>${esc(unxml(t[1]!))}</h2>${tableHtml(rows, truncated)}`);
  }
  return parts.join("") || '<p class="note">No sheets found.</p>';
}

function pptxHtml(buf: Buffer): string {
  const slides = zipEntries(buf)
    .map((e) => e.name)
    .filter((n) => /^ppt\/slides\/slide\d+\.xml$/.test(n))
    .sort((a, b) => Number(/(\d+)\.xml$/.exec(a)![1]) - Number(/(\d+)\.xml$/.exec(b)![1]));
  return slides.map((n, i) => {
    const xml = readZipEntry(buf, n)?.toString("utf8") ?? "";
    const paras = [...xml.matchAll(/<a:p>([\s\S]*?)<\/a:p>/g)]
      .map((p) => unxml([...p[1]!.matchAll(/<a:t>([\s\S]*?)<\/a:t>/g)].map((t) => t[1]).join("")))
      .filter((t) => t.trim());
    const [title, ...rest] = paras;
    return `<div class="slide"><div class="tag">${i + 1}</div><h3>${esc(title ?? "")}</h3>${rest.map((p) => `<p>${esc(p)}</p>`).join("")}</div>`;
  }).join("") || '<p class="note">No slides found.</p>';
}

function notebookHtml(text: string): string {
  const nb = JSON.parse(text) as { cells?: Array<{ cell_type: string; source: string | string[]; outputs?: any[]; execution_count?: number | null }> };
  const src = (s: string | string[] | undefined) => (Array.isArray(s) ? s.join("") : s ?? "");
  return (nb.cells ?? []).map((c) => {
    if (c.cell_type === "markdown") return `<div class="cell"><pre style="background:none;border:none;padding:0;font-family:inherit">${esc(src(c.source))}</pre></div>`;
    const outs = (c.outputs ?? []).map((o) => {
      if (o.output_type === "stream") return `<pre>${esc(src(o.text))}</pre>`;
      if (o.output_type === "error") return `<pre>${esc(`${o.ename}: ${o.evalue}`)}</pre>`;
      const d = o.data ?? {};
      if (d["image/png"]) return `<img src="data:image/png;base64,${src(d["image/png"]).replace(/\s/g, "")}">`;
      if (d["image/jpeg"]) return `<img src="data:image/jpeg;base64,${src(d["image/jpeg"]).replace(/\s/g, "")}">`;
      if (d["text/plain"]) return `<pre>${esc(src(d["text/plain"]))}</pre>`;
      return "";
    }).join("");
    return `<div class="cell"><div class="tag">In [${c.execution_count ?? " "}]</div><pre>${esc(src(c.source))}</pre>${outs ? `<div class="out">${outs}</div>` : ""}</div>`;
  }).join("");
}

function listingHtml(entries: Array<{ name: string; size: number }>, note = ""): string {
  const fmt = (n: number) => (n >= 1 << 20 ? `${(n / (1 << 20)).toFixed(1)} MB` : n >= 1024 ? `${(n / 1024).toFixed(1)} KB` : `${n} B`);
  const rows = entries.slice(0, 5000).map((e) => `<tr><td>${esc(e.name)}</td><td style="text-align:right">${e.name.endsWith("/") ? "" : fmt(e.size)}</td></tr>`).join("");
  return `<p class="note">${entries.length} entries${note}</p><table><tr><th>Name</th><th>Size</th></tr>${rows}</table>`;
}

export const HTML_EXTS = new Set(["doc", "rtf", "rtfd", "odt", "wordml", "webarchive", "xlsx", "xlsm", "ods", "pptx", "ipynb", "zip", "jar", "tar", "tgz", "gz", "bz2", "xz", "tbz2", "txz"]);

/** An HTML page showing the file. Throws when this kind of file has no HTML view here. */
export function fileHtml(abs: string): string {
  const ext = path.extname(abs).slice(1).toLowerCase();
  const name = path.basename(abs).toLowerCase();
  const read = () => fs.readFileSync(abs);
  if (["doc", "rtf", "rtfd", "odt", "wordml", "webarchive"].includes(ext)) {
    const tu = isMac ? which("textutil") : null;
    if (!tu) throw new Error("Word/RTF previews need macOS (textutil)");
    const r = run(tu, ["-convert", "html", "-stdout", abs]);
    if (!r.ok) throw new Error(`textutil: ${r.err.trim()}`);
    // textutil's own page, with the house style added
    return r.out.replace(/<\/head>/i, `<style>${CSS}</style></head>`);
  }
  if (ext === "xlsx" || ext === "xlsm") return page(xlsxHtml(read()));
  if (ext === "ods") return page(odsHtml(read()));
  if (ext === "pptx") return page(pptxHtml(read()));
  if (ext === "ipynb") return page(notebookHtml(read().toString("utf8")));
  if (ext === "zip" || ext === "jar") return page(listingHtml(zipEntries(read())));
  if (/\.(tar|tgz|tbz2|txz)$|\.tar\.(gz|bz2|xz)$/.test(name)) {
    const tar = which("tar");
    if (!tar) throw new Error("tar is not installed");
    const r = run(tar, ["-tvf", abs]);
    if (!r.ok) throw new Error(`tar: ${r.err.trim()}`);
    const entries = r.out.split("\n").filter(Boolean).map((l) => {
      const cols = l.trim().split(/\s+/);
      return { name: cols.slice(8).join(" ") || cols[cols.length - 1]!, size: Number(cols[4]) || 0 };
    });
    return page(listingHtml(entries));
  }
  if (ext === "gz" || ext === "bz2" || ext === "xz") {
    return page(`<p class="note">A single compressed file (${esc(ext)}). Download it to open the content.</p>`);
  }
  throw new Error(`No preview for .${ext} files`);
}
