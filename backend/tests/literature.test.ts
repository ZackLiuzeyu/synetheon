import { test, expect, describe } from "bun:test";
import { verifyReference, parseCitation, sameTitle, familyName, compare, cleanDoi, type LitRecord } from "../shared/literature.ts";

// --- Offline: matching rules ---

describe("matching rules", () => {
  test("DOIs are found in any form", () => {
    expect(cleanDoi("https://doi.org/10.1056/NEJMoa2034577.")).toBe("10.1056/nejmoa2034577");
    expect(cleanDoi("doi: 10.1016/S0140-6736(97)11096-0")).toBe("10.1016/s0140-6736(97)11096-0");
    expect(cleanDoi("no doi here")).toBeNull();
  });

  test("family names from Vancouver, APA and full-name forms", () => {
    expect(familyName("Polack FP")).toBe("polack");
    expect(familyName("Polack, Fernando P.")).toBe("polack");
    expect(familyName("Fernando Polack")).toBe("polack");
    expect(familyName("Du Toit G")).toBe("du");
  });

  test("same title: identical words, or the subtitle left off — not a near look-alike", () => {
    expect(sameTitle("Safety and efficacy of the BNT162b2 mRNA Covid-19 vaccine", "Safety and Efficacy of the BNT162b2 mRNA Covid-19 Vaccine.")).toBe(true);
    expect(sameTitle("Global burden of 87 risk factors in 204 countries and territories, 1990-2019",
      "Global burden of 87 risk factors in 204 countries and territories, 1990–2019: a systematic analysis for the Global Burden of Disease Study 2019")).toBe(true);
    expect(sameTitle("Omalizumab for the Treatment of Multiple Food Allergies", "Omalizumab: A Novel Treatment for Multiple Food Allergies")).toBe(false);
    expect(sameTitle("Global burden of 87 risk factors in 204 countries and territories, 1990-2019",
      "The Global Burden and Attributable Risk Factors of Chronic Lymphocytic Leukemia in 204 Countries and Territories from 1990 to 2019")).toBe(false);
  });

  test("citations as written are split into fields", () => {
    expect(parseCitation("Polack FP, Thomas SJ, Kitchin N, et al. Safety and efficacy of the BNT162b2 mRNA Covid-19 vaccine. N Engl J Med. 2020;383:2603-15.")).toEqual({
      year: 2020, authors: "Polack FP, Thomas SJ, Kitchin N", title: "Safety and efficacy of the BNT162b2 mRNA Covid-19 vaccine", journal: "N Engl J Med",
    });
    const gb = parseCitation("[3] Du Toit G, Roberts G, Sayre PH, et al. Randomized trial of peanut consumption in infants at risk for peanut allergy[J]. N Engl J Med, 2015, 372(9): 803-813.");
    expect(gb.title).toBe("Randomized trial of peanut consumption in infants at risk for peanut allergy");
    expect(gb.year).toBe(2015);
  });

  test("what a record contradicts", () => {
    const rec: LitRecord = { doi: "10.1/x", pmid: null, title: "A trial", authors: ["Polack FP"], year: 2020, journal: "New England Journal of Medicine", type: null, retracted: false, url: null };
    expect(compare({ authors: "Polack FP", year: 2020, journal: "N Engl J Med" }, rec)).toEqual([]);
    expect(compare({ year: 2021 }, rec)[0]).toContain("off by one");
    expect(compare({ authors: "Smith J", year: 2017 }, rec).length).toBe(2);
    expect(compare({ authors: "Smith J" }, { ...rec, authors: [] })[0]).toContain("no authors");
  });
});

// --- Offline: the flow, with recorded answers ---

function fakeFetch(routes: Array<[RegExp, unknown | null]>): typeof fetch {
  return (async (url: string | URL) => {
    const u = String(url);
    for (const [re, body] of routes) {
      if (re.test(u)) return body === null ? new Response("", { status: 404 }) : Response.json(body);
    }
    return Response.json({});
  }) as unknown as typeof fetch;
}

const crossrefWork = (o: Record<string, unknown>) => ({ message: { DOI: "10.1234/a", title: ["The trial"], author: [{ family: "Polack", given: "F" }], issued: { "date-parts": [[2020]] }, "container-title": ["NEJM"], type: "journal-article", ...o } });

describe("verify flow", () => {
  test("an unknown DOI is not found", async () => {
    const r = await verifyReference({ doi: "10.9999/nope" }, fakeFetch([[/crossref\.org\/works\//, null], [/esearch/, { esearchresult: { idlist: [] } }]]));
    expect(r.status).toBe("not_found");
  });

  test("PubMed's Retracted Publication type marks a work retracted", async () => {
    const r = await verifyReference({ doi: "10.1234/a" }, fakeFetch([
      [/crossref\.org\/works\//, crossrefWork({})],
      [/esearch/, { esearchresult: { idlist: ["111"] } }],
      [/esummary/, { result: { uids: ["111"], 111: { uid: "111", title: "The trial", authors: [{ name: "Polack F" }], pubdate: "2020", pubtype: ["Journal Article", "Retracted Publication"], articleids: [{ idtype: "doi", value: "10.1234/a" }] } } }],
    ]));
    expect(r.status).toBe("retracted");
  });

  test("by title, the work whose first author agrees is picked over same-titled letters", async () => {
    const letter = { uid: "2", title: "Same Title Here For Everyone.", authors: [{ name: "Letterwriter A" }], pubdate: "2021", pubtype: ["Letter"], articleids: [] };
    const article = { uid: "1", title: "Same Title Here For Everyone.", authors: [{ name: "Polack FP" }], pubdate: "2020", pubtype: ["Journal Article"], articleids: [] };
    const f = fakeFetch([
      [/crossref\.org\/works\?/, { message: { items: [] } }],
      [/1au/, { esearchresult: { idlist: ["1"] } }],
      [/esearch/, { esearchresult: { idlist: ["2"] } }],
      [/esummary/, { result: { uids: ["1", "2"], 1: article, 2: letter } }],
    ]);
    const r = await verifyReference({ title: "Same title here for everyone", authors: "Polack FP", year: 2020 }, f);
    expect(r.status).toBe("verified");
    expect(r.record?.pmid).toBe("1");
  });

  test("a title nobody published is not verified", async () => {
    const r = await verifyReference({ title: "An invented study of something entirely new", year: 2023 }, fakeFetch([
      [/crossref\.org\/works\?/, { message: { items: [crossrefWork({ title: ["A different study of something else"] }).message] } }],
      [/esearch/, { esearchresult: { idlist: [] } }],
    ]));
    expect(["unconfirmed", "not_found"]).toContain(r.status);
  });
});

// --- Live (network): MA_LIVE_NET=1 bun test tests/literature.test.ts ---

describe.skipIf(process.env.MA_LIVE_NET !== "1")("live against Crossref and PubMed", () => {
  const cases: Array<[string, Parameters<typeof verifyReference>[0], RegExp]> = [
    ["real DOI", { doi: "10.1056/NEJMoa2034577", authors: "Polack FP", year: 2020 }, /^verified$/],
    ["real DOI, wrong author and year", { doi: "10.1056/NEJMoa2034577", authors: "Smith J", year: 2017 }, /^mismatch$/],
    ["made-up DOI", { doi: "10.1056/NEJMoa2099999x" }, /^not_found$/],
    ["retracted by DOI", { doi: "10.1016/S0140-6736(97)11096-0" }, /^retracted$/],
    ["real, title without subtitle", { title: "Global burden of 87 risk factors in 204 countries and territories, 1990-2019", year: 2020 }, /^verified$/],
    ["real, citation text", { citation: "Polack FP, Thomas SJ, Kitchin N, et al. Safety and efficacy of the BNT162b2 mRNA Covid-19 vaccine. N Engl J Med. 2020;383:2603-15." }, /^verified$/],
    ["real, GB/T citation", { citation: "Du Toit G, Roberts G, Sayre PH, et al. Randomized trial of peanut consumption in infants at risk for peanut allergy[J]. N Engl J Med, 2015, 372(9): 803-813." }, /^verified$/],
    ["real, short title, no DOI", { title: "Omalizumab for the Treatment of Multiple Food Allergies", authors: "Wood RA", year: 2024 }, /^verified$/],
    ["fabricated title", { title: "Low-dose rituximab reverses peanut allergy in adolescents: a multicentre randomised trial", authors: "Chen L", year: 2023 }, /^(unconfirmed|not_found)$/],
    ["retracted by title", { title: "Ileal-lymphoid-nodular hyperplasia, non-specific colitis, and pervasive developmental disorder in children", authors: "Wakefield AJ", year: 1998 }, /^retracted$/],
  ];
  for (const [name, input, want] of cases) {
    test(name, async () => {
      expect((await verifyReference(input)).status).toMatch(want);
    }, 60_000);
  }
});

describe("reference lists in documents", () => {
  test("the section after References, numbered entries with wrapped lines, stopping at Tables", async () => {
    const { extractReferences } = await import("../shared/literature.ts");
    const doc = [
      "Introduction", "Food allergy is common [1].", "", "References",
      "1. Polack FP, Thomas SJ, Kitchin N, et al. Safety and efficacy of the BNT162b2 mRNA",
      "   Covid-19 vaccine. N Engl J Med. 2020;383:2603-15.",
      "2. Du Toit G, Roberts G, Sayre PH, et al. Randomized trial of peanut consumption in infants at risk for peanut allergy. N Engl J Med. 2015;372:803-13.",
      "", "Tables", "Table 1. Baseline characteristics of the 1200 participants in the cohort study",
    ].join("\n");
    const r = extractReferences(doc);
    expect(r.section).toBe(true);
    expect(r.references).toHaveLength(2);
    expect(r.references[0]).toContain("Covid-19 vaccine. N Engl J Med. 2020");
  });

  test("参考文献 with [n] numbering, and a pasted list without a heading", async () => {
    const { extractReferences } = await import("../shared/literature.ts");
    const zh = "正文……\n参考文献\n[1] 张三, 李四. 儿童食物过敏的流行病学调查[J]. 中华儿科杂志, 2021, 59(3): 123-128.\n[2] Du Toit G, Roberts G. Randomized trial of peanut consumption[J]. N Engl J Med, 2015, 372(9): 803-813.\n";
    expect(extractReferences(zh).references).toHaveLength(2);
    const pasted = "Polack FP, et al. Safety and efficacy of the BNT162b2 mRNA Covid-19 vaccine. N Engl J Med. 2020.\nWood RA, et al. Omalizumab for the Treatment of Multiple Food Allergies. N Engl J Med. 2024.";
    const p = extractReferences(pasted);
    expect(p.section).toBe(false);
    expect(p.references).toHaveLength(2);
  });
});
