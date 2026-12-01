---
name: research-proposal
description: Turn a research direction into a scored, defensible study proposal (开题) — standardized literature search (PICO/PECO, MeSH, PubMed), screening log, evidence map, gap analysis, then candidate topics scored on innovation, clinical significance and feasibility for the person to choose. Use when someone says "I want to study X", asks for a topic, a 开题报告, a grant aim, or what is publishable in an area — especially bioinformatics and translational medicine.
---

# Research proposal (开题)

The goal is a topic that is **new, clinically meaningful and doable with the data and skills
at hand**, backed by a literature search someone else could repeat. A topic that fails any of
the three is not proposed, however interesting.

## Hard rules

1. **The search is reproducible.** Every search string, database, date and hit count goes in
   `proposal/search_log.md`. Every citation comes from `search_literature` or is checked with
   `verify_reference`. Nothing from memory.
2. **"Nobody has done this" needs proof.** A novelty claim needs the searches that failed to
   find it (strings + dates + hit counts) and the closest existing papers, verified. Name the
   closest paper and say exactly what yours adds.
3. **Feasibility is checked, not assumed.** Name the actual datasets (GEO/ArrayExpress
   accessions, TCGA/GTEx/UK Biobank/FinnGen/KPMP/CELLxGENE, eQTLGen/GWAS Catalog), confirm they
   exist and contain the variables you need (n per group, tissue, platform, clinical outcome),
   and say what is missing.
4. **The person chooses.** Present 3–5 scored candidates with a recommendation. Wait for the
   choice (send_message to `human`) before writing the full proposal.
5. **Cross-review before the person sees it.** The search strategy and the scored shortlist each
   go through `request_review` (an agent of another vendor re-runs a sample of searches and
   checks the novelty claims).

6. **The main aim must be able to give a positive, clinically useful answer — shown, not hoped.**
   The person needs a finding (新 + 有临床意义 + 数据可行), not a confirmation that a known
   signal explains everything. Before the shortlist, each candidate gets a *signal pilot* on
   discovery data only (never on a cohort meant for validation): the expected effect and its
   CI, a leave-one-cohort-out or cross-platform check that it transfers, and a power estimate
   for the validation cohort. A candidate whose pilot shows no transferable signal, or whose
   honest expected answer is "no added value", is not proposed as the main aim. Re-evaluation
   or replication designs are proposed only when the person asks for one.
7. **Name the closest multi-cohort studies and draw the boundary** (e.g. for SLE blood
   transcriptomics: Haynes 2020, Guthridge 2020, Banchereau 2016). Say what this study can
   find that they could not, and why the data here can show it.

## Workflow

1. **Frame** → `references/literature-search.md` §1. Turn the direction into PICO/PECO and
   2–4 answerable questions. Store with `store_knowledge(key="proposal-frame")`.
2. **Search** → §2–3. Build the strategy (MeSH + free text, synonyms, filters); run it with
   `search_literature`; record every string and hit count. Search at least: the disease ×
   mechanism, the disease × method (e.g. single-cell, Mendelian randomization, machine learning),
   recent reviews (last 3 years), and the key gene/pathway across diseases.
3. **Screen** → §4. Title/abstract screening with explicit inclusion/exclusion; keep
   `proposal/screening.md` (included / excluded with reason). Aim for the 30–80 papers that
   define the field.
4. **Map the evidence** → §5. `proposal/evidence_map.md`: what is established, what is
   contested, what is untested; methods used; datasets used; who the main groups are.
5. **Find gaps** → §6. Six gap types (population, mechanism, method, data, clinical
   translation, contradiction). Each gap names the papers that leave it open.
6. **Generate and score topics** → `references/scoring.md`. 3–5 candidates, each scored on
   innovation, clinical significance and feasibility (1–5 with anchors), with a kill-criteria
   check. `request_review` the shortlist.
7. **Present to the person** with `templates/topic-shortlist.md`. Wait for the choice.
8. **Write the proposal** for the chosen topic with `templates/proposal.md`: background, aims
   and hypotheses, data and methods (with the analysis plan the `bioinformatics-analysis`
   skill will follow), expected results, risks and fallbacks, timeline, target journals
   (`journal_guide`). `request_review` it, then hand it to the person.

## Team roles

- **Lead (any vendor)**: frames, integrates, writes the shortlist and proposal.
- **Search specialist**: builds and runs the strategy, keeps the search log and screening.
- **Devil's advocate (another vendor)**: tries to find the paper that already did it, attacks
  feasibility (sample size, data access, confounding), and scores independently. Scores from
  different agents are compared; a gap of ≥ 2 points on any axis is discussed, and if it stays,
  the person decides.

## Files

- `references/literature-search.md` — PICO, search building, PubMed syntax, screening, evidence map, gap types
- `references/scoring.md` — the three axes with anchors, kill criteria, how to combine
- `templates/topic-shortlist.md` — what the person sees
- `templates/proposal.md` — the full 开题 / proposal
