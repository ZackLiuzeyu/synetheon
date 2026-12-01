// ============================================================================
// Synetheon — literature checks: is a reference real, and is it what it claims?
// ============================================================================
// Sources (public, no key needed):
//   Crossref REST API   api.crossref.org   DOI lookup, bibliographic search, updates (retractions)
//   NCBI E-utilities    eutils.ncbi.nlm.nih.gov   PubMed search/summary, "Retracted Publication"
// Requests carry a generic client name only (no personal contact details).
// NCBI allows 3 requests/second without an API key: calls to it are spaced out.
// The reference text itself is sent to these services: that is the check.
// ============================================================================

const UA = "Synetheon/1.0 (reference verification)";
const TIMEOUT_MS = 15_000;

export interface LitRecord {
  doi: string | null;
  pmid: string | null;
  title: string;
  authors: string[];
  year: number | null;
  journal: string | null;
  type: string | null;
  retracted: boolean;
  url: string | null;
}

export interface RefInput {
  doi?: string;
  pmid?: string;
  title?: string;
  authors?: string | string[];
  year?: number | string;
  journal?: string;
  /** A whole reference as written, when the fields are not split out */
  citation?: string;
}

/** unconfirmed: similar works exist but none is clearly the one cited */
export type RefStatus = "verified" | "mismatch" | "unconfirmed" | "not_found" | "retracted" | "error";

export interface RefResult {
  status: RefStatus;
  record: LitRecord | null;
  issues: string[];
  candidates?: LitRecord[];
}

type Fetch = typeof fetch;

// --- HTTP ---

let ncbiNext = 0;
async function ncbiSlot(): Promise<void> {
  const now = Date.now();
  const at = Math.max(now, ncbiNext);
  ncbiNext = at + 350;
  if (at > now) await Bun.sleep(at - now);
}

async function getJson(url: string, f: Fetch): Promise<any | null> {
  if (url.includes("eutils.ncbi.nlm.nih.gov")) await ncbiSlot();
  const res = await f(url, { headers: { "User-Agent": UA, Accept: "application/json" }, signal: AbortSignal.timeout(TIMEOUT_MS) });
  if (res.status === 404) return null;
  if (!res.ok) throw new Error(`${new URL(url).host}: HTTP ${res.status}`);
  return res.json();
}

// --- Normalising ---

export function cleanDoi(s: string | undefined | null): string | null {
  if (!s) return null;
  const m = /10\.\d{4,9}\/[^\s"<>]+/i.exec(decodeURIComponent(String(s).trim()));
  return m ? m[0].replace(/[.,;)\]]+$/, "").toLowerCase() : null;
}

export function cleanPmid(s: string | number | undefined | null): string | null {
  const m = /\b(\d{5,9})\b/.exec(String(s ?? ""));
  return m ? m[1]! : null;
}

const STOP = new Set(["a", "an", "the", "of", "in", "on", "and", "for", "to", "with", "by", "from", "at", "or", "as", "is", "are", "vs", "versus"]);

/** Words of a title, for comparing (case, punctuation, markup and stop words ignored). */
function words(s: string): string[] {
  return s
    .toLowerCase()
    .replace(/<[^>]+>/g, " ")
    .normalize("NFKD")
    .replace(/[̀-ͯ]/g, "")
    .replace(/[^\p{L}\p{N}]+/gu, " ")
    .split(" ")
    .filter((w) => w && !STOP.has(w));
}

/** Dice similarity of two titles' words, 0..1. */
export function titleSimilarity(a: string, b: string): number {
  const x = words(a), y = words(b);
  if (!x.length || !y.length) return 0;
  const count = new Map<string, number>();
  for (const w of x) count.set(w, (count.get(w) ?? 0) + 1);
  let common = 0;
  for (const w of y) {
    const n = count.get(w) ?? 0;
    if (n > 0) { common++; count.set(w, n - 1); }
  }
  return (2 * common) / (x.length + y.length);
}

/**
 * The cited title matches the record's: near-identical words, or the record's
 * title with its subtitle left off (every cited word, in order, at its start).
 */
export function sameTitle(cited: string, record: string): boolean {
  const c = words(cited), r = words(record);
  if (!c.length || !r.length) return false;
  if (c.length === r.length && c.every((w, i) => r[i] === w)) return true;
  // A long title may differ by a word or two (a typo, British/American spelling); a short one may not
  if (Math.min(c.length, r.length) >= 10 && titleSimilarity(cited, record) >= 0.93) return true;
  return c.length >= 5 && c.length < r.length && c.every((w, i) => r[i] === w);
}

const ENTITIES: Record<string, string> = { amp: "&", lt: "<", gt: ">", quot: '"', apos: "'", nbsp: " " };
const decode = (s: string) => s.replace(/&(#\d+|#x[0-9a-f]+|\w+);/gi, (m, e: string) =>
  e[0] === "#" ? String.fromCodePoint(e[1]?.toLowerCase() === "x" ? parseInt(e.slice(2), 16) : parseInt(e.slice(1), 10)) : ENTITIES[e.toLowerCase()] ?? m);

/** Family name of a written author ("Smith J", "J. Smith", "Smith, John", "张三"). */
export function familyName(author: string): string {
  const a = author.trim().replace(/\s+et al\.?$/i, "");
  if (a.includes(",")) return a.split(",")[0]!.trim().toLowerCase();
  const parts = a.split(/\s+/).filter(Boolean);
  if (parts.length === 1) return parts[0]!.toLowerCase();
  // "Smith JA" (Vancouver): family first; "John Smith": family last
  const last = parts[parts.length - 1]!;
  return (/^[A-Z]{1,3}\.?$/.test(last) ? parts[0]! : last).toLowerCase().replace(/\.$/, "");
}

function journalSimilar(a: string, b: string): boolean {
  const x = words(a).join(" "), y = words(b).join(" ");
  if (!x || !y) return true;
  if (x === y || x.startsWith(y) || y.startsWith(x)) return true;
  // Abbreviations ("N Engl J Med" vs "New England Journal of Medicine"): initials of words in order
  const abbr = (s: string) => s.split(" ").map((w) => w[0]).join("");
  return abbr(x) === abbr(y) || titleSimilarity(a, b) >= 0.6;
}

// --- Crossref ---

function fromCrossref(m: any): LitRecord {
  const doi = cleanDoi(m?.DOI);
  const year = m?.issued?.["date-parts"]?.[0]?.[0] ?? m?.["published-print"]?.["date-parts"]?.[0]?.[0] ?? m?.["published-online"]?.["date-parts"]?.[0]?.[0] ?? null;
  const updates = [...(m?.["updated-by"] ?? []), ...(m?.relation?.["is-retracted-by"] ?? [])];
  return {
    doi,
    pmid: null,
    title: decode(String(m?.title?.[0] ?? "").replace(/<[^>]+>/g, "")).trim(),
    authors: (m?.author ?? []).map((a: any) => [a.family, a.given].filter(Boolean).join(", ") || a.name || "").filter(Boolean),
    year: typeof year === "number" ? year : null,
    journal: m?.["container-title"]?.[0] ? decode(m["container-title"][0]) : null,
    type: m?.type ?? null,
    retracted: updates.some((u: any) => /retraction|retracted|withdrawal/i.test(String(u?.type ?? u?.label ?? ""))) || /^retracted\b/i.test(String(m?.title?.[0] ?? "")),
    url: doi ? `https://doi.org/${doi}` : null,
  };
}

async function crossrefByDoi(doi: string, f: Fetch): Promise<LitRecord | null> {
  const j = await getJson(`https://api.crossref.org/works/${encodeURIComponent(doi)}`, f);
  return j?.message ? fromCrossref(j.message) : null;
}

/** Records that are parts of or remarks on a work, not citable works themselves */
const NOT_A_WORK = new Set(["peer-review", "component", "grant", "standard"]);

async function crossrefSearch(text: string, rows: number, f: Fetch): Promise<LitRecord[]> {
  const j = await getJson(`https://api.crossref.org/works?rows=${rows}&query.bibliographic=${encodeURIComponent(text.slice(0, 500))}`, f);
  return (j?.message?.items ?? []).filter((m: any) => !NOT_A_WORK.has(m?.type)).map(fromCrossref);
}

// --- PubMed ---

function fromPubmed(r: any): LitRecord {
  const ids = (r?.articleids ?? []) as Array<{ idtype: string; value: string }>;
  const doi = cleanDoi(ids.find((i) => i.idtype === "doi")?.value ?? r?.elocationid);
  const year = Number(/\b(\d{4})\b/.exec(String(r?.pubdate ?? r?.epubdate ?? ""))?.[1]);
  const types = (r?.pubtype ?? []) as string[];
  return {
    doi,
    pmid: r?.uid ? String(r.uid) : null,
    title: String(r?.title ?? "").replace(/\.$/, "").trim(),
    authors: ((r?.authors ?? []) as Array<{ name: string }>).map((a) => a.name),
    year: Number.isFinite(year) ? year : null,
    journal: r?.fulljournalname || r?.source || null,
    type: types[0] ?? null,
    retracted: types.some((t) => /retracted publication/i.test(t)) || /^retracted\b/i.test(String(r?.title ?? "")),
    url: r?.uid ? `https://pubmed.ncbi.nlm.nih.gov/${r.uid}/` : null,
  };
}

const EUTILS = "https://eutils.ncbi.nlm.nih.gov/entrez/eutils";

async function pubmedSummary(pmids: string[], f: Fetch): Promise<LitRecord[]> {
  if (!pmids.length) return [];
  const j = await getJson(`${EUTILS}/esummary.fcgi?db=pubmed&retmode=json&tool=synetheon&id=${pmids.join(",")}`, f);
  const res = j?.result ?? {};
  return (res.uids ?? pmids).map((id: string) => res[id]).filter((r: any) => r && !r.error).map(fromPubmed);
}

async function pubmedSearchIds(term: string, n: number, f: Fetch): Promise<string[]> {
  const j = await getJson(`${EUTILS}/esearch.fcgi?db=pubmed&retmode=json&tool=synetheon&sort=relevance&retmax=${n}&term=${encodeURIComponent(term)}`, f);
  return (j?.esearchresult?.idlist ?? []) as string[];
}

/** PubMed's record for a DOI (for the PMID and the retraction flag), if PubMed has it. */
async function pubmedByDoi(doi: string, f: Fetch): Promise<LitRecord | null> {
  const ids = await pubmedSearchIds(`${doi}[doi]`, 1, f);
  return (await pubmedSummary(ids, f))[0] ?? null;
}

// --- Verify ---

function merge(a: LitRecord, b: LitRecord | null): LitRecord {
  if (!b) return a;
  return {
    ...a,
    doi: a.doi ?? b.doi,
    pmid: a.pmid ?? b.pmid,
    title: a.title || b.title,
    authors: a.authors.length ? a.authors : b.authors,
    year: a.year ?? b.year,
    journal: a.journal ?? b.journal,
    retracted: a.retracted || b.retracted,
    url: a.url ?? b.url,
  };
}

function authorsOf(input: RefInput): string[] {
  if (Array.isArray(input.authors)) return input.authors.filter(Boolean);
  if (typeof input.authors === "string" && input.authors.trim()) return input.authors.split(/;|,(?=\s*[A-Z][a-z])|\band\b|、|，/).map((s) => s.trim()).filter(Boolean);
  return [];
}

/**
 * Split a reference as written (Vancouver, APA, GB/T 7714 alike) into fields:
 * "Authors. Title. Journal. Year;vol:pages" — or "Authors (Year). Title. Journal".
 */
export function parseCitation(text: string): RefInput {
  const t = text.replace(/\s+/g, " ").replace(/^\s*\[?\d+\]?[.)]?\s+/, "").trim();
  const out: RefInput = {};
  const doi = cleanDoi(t);
  if (doi) out.doi = doi;
  const pmid = /PMID:?\s*(\d{5,9})/i.exec(t)?.[1];
  if (pmid) out.pmid = pmid;
  const year = /\b(19\d{2}|20\d{2})\b/.exec(t.replace(/10\.\d{4,9}\/\S+/, ""))?.[1];
  if (year) out.year = Number(year);
  // Segments split at ". " (not inside initials like "F. P." too much: initials are short)
  const segs = t.replace(/\s*\((19|20)\d{2}[a-z]?\)\.?/, ".").split(/\.\s+(?=[\p{Lu}\p{Lo}\d"“])/u).map((x) => x.trim()).filter(Boolean);
  if (segs.length >= 2) {
    out.authors = segs[0]!.replace(/,?\s*et al\.?$/i, "").replace(/,?\s*等\.?$/, "");
    out.title = segs[1]!.replace(/\[[JMCDR]\]$/, "").trim();
    if (segs[2]) out.journal = segs[2]!.replace(/[,;.]?\s*(19|20)\d{2}.*$/, "").trim() || undefined;
  } else {
    out.title = t;
  }
  return out;
}

/** What a found record contradicts in the reference as written. */
export function compare(input: RefInput, rec: LitRecord): string[] {
  const issues: string[] = [];
  if (input.title && rec.title && !sameTitle(input.title, rec.title)) {
    issues.push(`title differs (similarity ${Math.round(titleSimilarity(input.title, rec.title) * 100)}%): the record is "${rec.title}"`);
  }
  const given = authorsOf(input);
  if (given.length && !rec.authors.length) issues.push("the record lists no authors to compare with");
  if (given.length && rec.authors.length) {
    const first = familyName(given[0]!);
    const recFirst = familyName(rec.authors[0]!.includes(",") ? rec.authors[0]! : rec.authors[0]!);
    if (first && recFirst && first !== recFirst && !rec.authors.slice(0, 3).some((a) => familyName(a) === first)) {
      issues.push(`first author differs: the record lists ${rec.authors.slice(0, 3).join("; ")}${rec.authors.length > 3 ? " et al." : ""}`);
    }
  }
  const year = Number(input.year);
  if (input.year !== undefined && Number.isFinite(year) && rec.year) {
    if (Math.abs(year - rec.year) > 1) issues.push(`year differs: the record says ${rec.year}`);
    else if (year !== rec.year) issues.push(`year is off by one (online vs print?): the record says ${rec.year}`);
  }
  if (input.journal && rec.journal && !journalSimilar(input.journal, rec.journal)) issues.push(`journal differs: the record says "${rec.journal}"`);
  return issues;
}

/** Only an off-by-one year: the reference stands, worth a note. */
const minorOnly = (issues: string[]) => issues.length > 0 && issues.every((i) => i.startsWith("year is off by one"));

export async function verifyReference(input: RefInput, f: Fetch = fetch): Promise<RefResult> {
  // A reference as written: take its fields apart (explicit fields win)
  if (input.citation) input = { ...parseCitation(input.citation), ...Object.fromEntries(Object.entries(input).filter(([k, v]) => k !== "citation" && v !== undefined && v !== "")) };
  try {
    const doi = cleanDoi(input.doi);
    const pmid = cleanPmid(input.pmid);
    let rec: LitRecord | null = null;

    if (doi) {
      rec = await crossrefByDoi(doi, f);
      if (!rec) {
        const viaPubmed = await pubmedByDoi(doi, f);
        if (!viaPubmed) return { status: "not_found", record: null, issues: [`DOI ${doi} does not exist (Crossref and PubMed have no record of it)`] };
        rec = viaPubmed;
      } else {
        rec = merge(rec, await pubmedByDoi(doi, f).catch(() => null));
      }
    } else if (pmid) {
      rec = (await pubmedSummary([pmid], f))[0] ?? null;
      if (!rec) return { status: "not_found", record: null, issues: [`PMID ${pmid} does not exist in PubMed`] };
    } else {
      if (!input.title?.trim()) return { status: "error", record: null, issues: ["Give a DOI, a PMID, a title or the reference as written"] };
      const first = authorsOf(input)[0];
      // Candidates from both indexes: Crossref (all publishers) and PubMed (biomedicine)
      const fam = first ? familyName(first).replace(/[^\p{L}\-' ]/gu, "") : "";
      const [cr, pmIds, pmByAuthor] = await Promise.all([
        crossrefSearch([input.title, first, input.year].filter(Boolean).join(" "), 12, f).catch(() => [] as LitRecord[]),
        pubmedSearchIds(`${input.title}[ti]`, 5, f).catch(() => [] as string[]),
        // Many letters share an article's title: ask for the cited first author's one too
        fam ? pubmedSearchIds(`${input.title}[ti] AND ${fam}[1au]`, 3, f).catch(() => [] as string[]) : Promise.resolve([] as string[]),
      ]);
      const pm = await pubmedSummary([...new Set([...pmByAuthor, ...pmIds])], f).catch(() => [] as LitRecord[]);
      const all = [...cr, ...pm];
      const titled = all.filter((r) => sameTitle(input.title!, r.title));
      // Among works with this title (an article, letters replying to it, corrections…), the one whose
      // author and year agree with the citation; with none agreeing, the citation is wrong somewhere
      const agrees = (r: LitRecord) => compare(input, r).filter((i) => !i.startsWith("year is off by one")).length === 0;
      // Otherwise the original article: not a letter, comment or correction, and the earliest
      const remark = (r: LitRecord) => /letter|comment|editorial|erratum|correction|published erratum/i.test(r.type ?? "") || /^(re:|reply|response|correction|erratum|comment)/i.test(r.title);
      const original = [...titled].sort((a, b) => Number(remark(a)) - Number(remark(b)) || (a.year ?? 9999) - (b.year ?? 9999));
      const pick = titled.find(agrees) ?? original[0];
      if (!pick) {
        const near = all.map((r) => ({ r, s: titleSimilarity(input.title!, r.title) })).filter((x) => x.s >= 0.5).sort((a, b) => b.s - a.s).map((x) => x.r);
        return near.length
          ? { status: "unconfirmed", record: null, issues: ["No work with this exact title was found; similar works exist"], candidates: near.slice(0, 3) }
          : { status: "not_found", record: null, issues: ["No published work matches this reference"], candidates: all.slice(0, 2) };
      }
      // Fill in PubMed's view (PMID, retraction) of the work Crossref found, and vice versa
      rec = pick.pmid || !pick.doi ? pick : merge(pick, await pubmedByDoi(pick.doi, f).catch(() => null));
    }

    const issues = compare(input, rec);
    if (rec.retracted) return { status: "retracted", record: rec, issues: ["This work has been RETRACTED — do not cite it as evidence", ...issues] };
    if (issues.length && !minorOnly(issues)) return { status: "mismatch", record: rec, issues };
    return { status: "verified", record: rec, issues };
  } catch (e) {
    return { status: "error", record: null, issues: [e instanceof Error ? e.message : String(e)] };
  }
}

/** Real papers for a topic, newest relevant first (PubMed). */
export async function searchLiterature(query: string, limit = 8, f: Fetch = fetch): Promise<LitRecord[]> {
  const n = Math.min(20, Math.max(1, Math.round(limit)));
  const ids = await pubmedSearchIds(query, n, f);
  return pubmedSummary(ids, f);
}

// --- Text for agents ---

export function formatRecord(r: LitRecord): string {
  const au = r.authors.length ? `${r.authors.slice(0, 3).join("; ")}${r.authors.length > 3 ? "; et al" : ""}` : "(no authors listed)";
  const ids = [r.doi ? `doi:${r.doi}` : "", r.pmid ? `PMID:${r.pmid}` : ""].filter(Boolean).join(" ");
  const parts = [au, r.title, [r.journal, r.year].filter(Boolean).join(" ")].map((p) => p.trim().replace(/\.+$/, "")).filter(Boolean);
  return `${parts.join(". ")}. ${ids}${r.retracted ? "  [RETRACTED]" : ""}`.trim();
}

const MARK: Record<RefStatus, string> = { verified: "VERIFIED", mismatch: "MISMATCH", unconfirmed: "UNCONFIRMED", not_found: "NOT FOUND", retracted: "RETRACTED", error: "ERROR" };

export function formatResult(r: RefResult): string {
  const lines = [`${MARK[r.status]}${r.record ? `: ${formatRecord(r.record)}` : ""}`];
  for (const i of r.issues) lines.push(`  - ${i}`);
  if (r.candidates?.length) {
    lines.push("  Closest real works (check whether one of these was meant; never cite one you have not read):");
    for (const c of r.candidates) lines.push(`    • ${formatRecord(c)}`);
  }
  if (r.status === "not_found") lines.push("  Do not cite this reference until it is found. It may be fabricated.");
  if (r.status === "unconfirmed") lines.push("  Not confirmed: find the exact work (DOI or PMID) before citing it.");
  return lines.join("\n");
}

// --- Reference lists in documents ---

const REF_HEADING = /^\s*(?:#+\s*)?(references?|reference list|bibliography|literature cited|works cited|参考文献|参 考 文 献)\s*[:：]?\s*$/im;
const AFTER_REFS = /^\s*(?:#+\s*)?(tables?|figure legends?|figures?|supplementary|supporting information|appendix|附录|附表|附图|图注|表注)\b.*$/im;

/**
 * The references of a document: the section after the last "References" /
 * "参考文献" heading (or the whole text when there is none), split into entries
 * by their numbering ([1], 1., 1)) or else by line.
 */
export function extractReferences(text: string, max = 80): { section: boolean; references: string[] } {
  const lines = text.replace(/\r/g, "").split("\n");
  let start = -1;
  for (let i = lines.length - 1; i >= 0; i--) if (REF_HEADING.test(lines[i]!)) { start = i + 1; break; }
  let body = start >= 0 ? lines.slice(start) : lines;
  if (start >= 0) {
    const end = body.findIndex((l) => AFTER_REFS.test(l));
    if (end >= 0) body = body.slice(0, end);
  }
  const numbered = /^\s*(?:\[\d{1,3}\]|\d{1,3}[.)]|\(\d{1,3}\))\s+/;
  const refs: string[] = [];
  if (body.filter((l) => numbered.test(l)).length >= 2) {
    // Numbered: an entry runs until the next number (wrapped lines joined)
    for (const l of body) {
      if (numbered.test(l)) refs.push(l.trim());
      else if (refs.length && l.trim()) refs[refs.length - 1] += " " + l.trim();
    }
  } else {
    for (const l of body) if (l.trim().length >= 30) refs.push(l.trim());
  }
  return { section: start >= 0, references: refs.map((r) => r.replace(/\s+/g, " ")).filter((r) => r.length >= 20).slice(0, max) };
}

/** Check many references, a few at a time (PubMed calls stay within its rate limit). */
export async function checkReferenceList(refs: string[], f: Fetch = fetch, concurrency = 3): Promise<Array<{ ref: string; result: RefResult }>> {
  const out: Array<{ ref: string; result: RefResult }> = new Array(refs.length);
  let next = 0;
  await Promise.all(Array.from({ length: Math.min(concurrency, refs.length) }, async () => {
    while (next < refs.length) {
      const i = next++;
      out[i] = { ref: refs[i]!, result: await verifyReference({ citation: refs[i]! }, f) };
    }
  }));
  return out;
}
