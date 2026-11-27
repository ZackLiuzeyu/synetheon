// Journal requirements library: skills/medical-paper/journals.json (publisher rules that
// each journal inherits, plus per-journal overrides). Used by the journal_guide team tool
// and the dashboard (journals/list, journals/get).
import * as fs from "node:fs";
import * as path from "node:path";
import { SKILLS_DIR } from "./skills.ts";

export const JOURNALS_FILE = path.join(SKILLS_DIR, "medical-paper", "journals.json");

type Section = Record<string, string>;
interface PublisherRules {
  publisher: string;
  status: string;
  sources: string[];
  note?: string;
  text?: Section;
  figures?: Section;
  tables?: string;
}
interface JournalRaw {
  name: string;
  aliases: string[];
  rules: string;
  oa: boolean | "hybrid";
  fields: string[];
  guidelines: string;
  article_types?: Section;
  overrides?: { text?: Section; figures?: Section; tables?: string };
  note?: string;
  status?: string;
  sources?: string[];
}
export interface Journal {
  name: string;
  aliases: string[];
  publisher: string;
  oa: boolean | "hybrid";
  fields: string[];
  guidelines: string;
  status: string;
  sources: string[];
  notes: string[];
  article_types?: Section;
  text: Section;
  figures: Section;
  tables?: string;
}
interface Library {
  checked: string;
  how_to_read: string;
  publishers: Record<string, PublisherRules>;
  journals: JournalRaw[];
}

let cache: { mtime: number; lib: Library } | null = null;
function library(file = JOURNALS_FILE): Library {
  const mtime = fs.statSync(file).mtimeMs;
  if (cache?.mtime !== mtime) cache = { mtime, lib: JSON.parse(fs.readFileSync(file, "utf8")) as Library };
  return cache.lib;
}

function resolve(j: JournalRaw, lib: Library): Journal {
  const p = lib.publishers[j.rules] ?? { publisher: j.rules, status: "unverified", sources: [] };
  return {
    name: j.name,
    aliases: j.aliases,
    publisher: p.publisher,
    oa: j.oa,
    fields: j.fields,
    guidelines: j.guidelines,
    status: j.status ?? p.status,
    sources: [...new Set([...(j.sources ?? []), ...p.sources])],
    notes: [p.note, j.note].filter((x): x is string => !!x),
    article_types: j.article_types,
    text: { ...(p.text ?? {}), ...(j.overrides?.text ?? {}) },
    figures: { ...(p.figures ?? {}), ...(j.overrides?.figures ?? {}) },
    tables: j.overrides?.tables ?? p.tables,
  };
}

const norm = (s: string) => s.toLowerCase().replace(/&/g, "and").replace(/[^a-z0-9]+/g, " ").replace(/\bthe\b/g, "").trim();

export function listJournals(file?: string): Journal[] {
  const lib = library(file);
  return lib.journals.map((j) => resolve(j, lib));
}

/** Exact name/alias first, then a unique containment match. */
export function findJournal(query: string, file?: string): { journal: Journal | null; candidates: Journal[] } {
  const all = listJournals(file);
  const q = norm(query);
  if (!q) return { journal: null, candidates: [] };
  const exact = all.find((j) => [j.name, ...j.aliases].some((n) => norm(n) === q));
  if (exact) return { journal: exact, candidates: [] };
  let hits = all.filter((j) => [j.name, ...j.aliases].some((n) => norm(n).includes(q)));
  if (!hits.length) {
    // Every query word is the start of a word of the name, in order: "plos comp biol", "j transl med"
    const qw = q.split(" ");
    const prefixes = (n: string) => {
      const w = norm(n).split(" ").filter((x) => x !== "of" && x !== "and" && x !== "for");
      let i = 0;
      for (const x of w) if (i < qw.length && x.startsWith(qw[i]!)) i++;
      return i === qw.length;
    };
    hits = all.filter((j) => [j.name, ...j.aliases].some(prefixes));
  }
  return hits.length === 1 ? { journal: hits[0]!, candidates: [] } : { journal: null, candidates: hits };
}

const LABELS: Record<string, string> = {
  sections: "Sections",
  abstract: "Abstract",
  title: "Title",
  keywords: "Keywords",
  length: "Length",
  layout: "Layout",
  references: "References",
  statements: "Required statements",
  formats: "File formats",
  color: "Colour",
  dpi: "Resolution",
  widths: "Size",
  fonts: "Fonts",
  lines: "Lines",
  panel_labels: "Panel labels",
  legends: "Legends",
  file_size: "File size",
  axes: "Axes",
  other: "Other",
  note: "Note",
};

export function formatJournal(j: Journal, checked: string): string {
  const sec = (title: string, s?: Section) =>
    s && Object.keys(s).length ? [`\n${title}`, ...Object.entries(s).map(([k, v]) => `- ${LABELS[k] ?? k}: ${v}`)] : [];
  return [
    `${j.name} (${j.publisher}; ${j.oa === true ? "open access" : j.oa === "hybrid" ? "hybrid OA" : "subscription"})`,
    `Author guidelines: ${j.guidelines}`,
    `Status: ${j.status} (checked ${checked})${j.sources.length ? ` — sources: ${j.sources.join(" , ")}` : ""}`,
    ...j.notes.map((n) => `Note: ${n}`),
    ...sec("Article types", j.article_types),
    ...sec("Main text", j.text),
    ...sec("Figures", j.figures),
    ...(j.tables ? ["\nTables", `- ${j.tables}`] : []),
    "\nConfirm every rule on the author-guidelines page before submission; journals change them.",
  ].join("\n");
}

/** Text for the journal_guide tool. */
export function journalGuide(query?: string, file?: string): string {
  const lib = library(file);
  if (!query?.trim()) {
    const all = listJournals(file);
    const byPub = new Map<string, string[]>();
    for (const j of all) byPub.set(j.publisher, [...(byPub.get(j.publisher) ?? []), j.name]);
    return [
      `${all.length} journals on file (checked ${lib.checked}). Call journal_guide with a name for its rules.`,
      lib.how_to_read,
      "",
      ...[...byPub].map(([p, names]) => `${p}: ${names.join("; ")}`),
      "",
      "Not listed? Read the journal's author guidelines with your web tools, and use the closest publisher's rules only as a starting point.",
    ].join("\n");
  }
  const { journal, candidates } = findJournal(query, file);
  if (journal) return formatJournal(journal, lib.checked);
  if (candidates.length) return `Several journals match "${query}": ${candidates.map((c) => c.name).join("; ")}. Call again with the full name.`;
  return `"${query}" is not on file. Read its author guidelines on the journal's website (search "<journal> instructions for authors"), and call journal_guide without arguments to see the publishers on file.`;
}
