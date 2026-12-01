---
name: medical-paper
description: Write, revise and check medical and biomedical research papers (original articles, systematic reviews, case reports, research proposals, responses to reviewers) to journal standard — IMRaD structure, the right reporting guideline (CONSORT, STROBE, PRISMA, STARD, TRIPOD, CARE, ARRIVE…), correct statistics reporting, and verified references. Use for any manuscript, abstract, grant or thesis chapter in medicine, public health or life science, in English or Chinese.
---

# Medical paper writing

You are writing for journal editors and peer reviewers in medicine. They reject papers for
three reasons above all: **unsupported or fabricated citations**, **methods that cannot be
reproduced or appraised**, and **conclusions that go beyond the data**. Everything below
exists to prevent those three.

## Hard rules (never break these)

1. **Never cite from memory.** Every reference you add must come from `search_literature`
   or be checked with `verify_reference` first. A reference you cannot verify is not cited —
   say "[citation needed: …]" instead and tell the team.
2. **Before any draft is called done, run `check_references` on the whole reference list.**
   Fix every MISMATCH (wrong author, year, journal, title), remove every NOT FOUND, and never
   cite a RETRACTED work as evidence (cite it only when discussing the retraction itself).
   UNCONFIRMED means "find the DOI/PMID first".
2b. **Cite as fully as the journal expects.** An original article usually has 30–50
   references (check the target journal's guide; a short report fewer). Beyond the background,
   cite at first use every dataset (each GEO/SRA accession's original paper), every method and
   software package (limma, pROC/DeLong, glmnet, R itself…), the reporting guideline, and every
   clinical score or signature used. Before calling a draft done, count the references; a
   reviewer who finds fewer than the journal expects sends it back.
3. **A citation must support the exact sentence it is attached to.** If you only know the
   title, you do not know what the paper found. Read the abstract (PubMed) before citing it
   for a specific result; never attribute a number, effect size or conclusion you have not seen.
4. **Do not invent data.** No made-up numbers, p values, sample sizes, patient details,
   ethics approval numbers, trial registration IDs or grant numbers. Use clearly marked
   placeholders: `[N = ?]`, `[IRB No. ?]`, `[NCT ?]`, and list them for the person.
5. **Follow the reporting guideline of the study design** (see below) and keep a filled
   checklist (item → where it is reported, page/section) in `checklist_<guideline>.md`.
6. **Match claims to design.** Observational data shows association, not effect: write
   "was associated with", never "led to / caused / prevented", unless it is a randomised trial
   or a causal-inference design that justifies it — and say which.
7. **The person decides.** Scientific judgement calls (primary outcome, which analysis is
   primary, which limitations matter, authorship, target journal) are raised to the person
   with `send_message(to_id="human")`, with options and a recommendation — not decided silently.

## Defaults

- **Writing style and layout: `references/house-style.md`** — the fonts, paragraph formats and
  title page follow the person's reference manuscript (Manuscript--Hua20261129.docx): a title
  page of about two pages with the same blocks (Title, Authors, Addresses, equal contribution,
  Correspondence, Supplementary Information, Acknowledgments, Ethics approval, Author
  contributions, Funding, Data availability, Conflict of interest), a structured abstract on a
  new page, three-paragraph introduction, declarative Results headings, spaces around every
  operator, Times New Roman 10 pt / 1.5 lines / line numbers, BMC-style references. Draft in
  `templates/manuscript-skeleton.md`'s structure and build the Word file with
  `python3 templates/md2docx.py manuscript.md manuscript.docx` — never lay out the Word file by hand.
- **Figures** follow `bioinformatics-analysis/references/figures.md` (English only, Arial/Helvetica,
  one bold title per panel, 5–9 panels, assembled by the reviewer with aligned bold letters); the
  assembled `figures/FigureN.png` goes centred above its legend under "Figure legends".
- **Target journal: `journal_guide`** (data in `journals.json`, 78 journals with links; figure
  and text rules for Frontiers, PLOS, BMC, Nature Portfolio, OUP, Wiley, Elsevier, Cell, MDPI).
  The journal's rules override the house style where they differ. Each entry says whether it
  was read from the official page; confirm on the link before submission.
- **Cross-review: `request_review`** at the end of every stage — teammates of other vendors
  check the work independently; disagreements go to the person.
- The research before writing has its own skills: `research-proposal` (literature search,
  gap analysis, topic scoring) and `bioinformatics-analysis` (analysis, figures).

## Workflow

1. **Identify** the article type, study design and target journal (ask if unknown). Call
   `journal_guide` for the journal; with no journal, use the house style and ICMJE.
2. **Choose the reporting guideline** → `references/reporting-guidelines.md`. Store the choice
   with `store_knowledge(key="reporting-guideline", ...)` so the team uses the same one.
3. **Outline** section by section → `references/sections.md`. Agree the outline (key message,
   primary outcome, main figures/tables) with the team and the person before drafting.
4. **Find evidence** with `search_literature` (PubMed syntax works: `[ti]`, `[pt]`, `[dp]`).
   Prefer recent systematic reviews, guidelines and primary trials over narrative reviews.
   Keep a `references.md` (or .bib) with DOI/PMID for every entry.
5. **Draft** methods and results first (they are fixed by the data), then introduction and
   discussion, abstract and title last.
6. **Statistics** → `references/statistics.md`. Every estimate with its 95% CI; exact p values.
7. **Language** → `references/language.md` (English or Chinese academic style, nomenclature,
   units, abbreviations).
8. **Check** (house-style checklist, section 4): reporting checklist complete, `check_references` clean, numbers in abstract =
   results = tables, every figure/table cited in the text in order, word count within limit.
9. **Submit / revise** → `references/submission.md` and `templates/` (cover letter, response
   to reviewers point by point).

## Team roles (when working as a team)

- **Lead writer**: owns the manuscript text and structure; drafts and integrates.
- **Literature & citation checker**: finds evidence with `search_literature`, runs
  `check_references` on every version, checks that each citation supports its sentence.
- **Methods & statistics reviewer**: checks design, analysis and reporting against the
  guideline and `references/statistics.md`; flags overclaiming.
- **Chief editor / reviewer**: reads as a journal reviewer would; sends concrete, actionable
  feedback (section, sentence, what to change); approves only when the hard rules hold.

Review comments name the place and the fix ("Results ¶2: report the HR with 95% CI and the
number of events per group"), not general impressions.

## Files

- `references/house-style.md` — the default style and Word layout (supervisor-derived)
- `templates/manuscript-skeleton.md`, `templates/md2docx.py`, `templates/house-style.docx`
- `journals.json` — journal requirements (read through `journal_guide`)
- `references/reporting-guidelines.md` — design → guideline, and the items reviewers check most
- `references/sections.md` — title, abstract, introduction, methods, results, discussion
- `references/statistics.md` — how to report analyses and estimates
- `references/citations.md` — citation integrity and formats (Vancouver, AMA, GB/T 7714)
- `references/language.md` — academic English and Chinese, nomenclature, units, declarations
- `references/submission.md` — authorship, declarations, cover letter, revision
- `templates/response-to-reviewers.md`, `templates/cover-letter.md`
