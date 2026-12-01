---
name: bioinformatics-analysis
description: Reproducible bioinformatics and biostatistics for medical papers — bulk and single-cell transcriptomics, differential expression, enrichment, WGCNA, deconvolution, machine-learning biomarkers, survival, Mendelian randomization, meta-analysis — with independent cross-checking between agents of different vendors and publication-ready figures to journal specifications (fonts, sizes, dpi, formats). Use for any analysis whose numbers or figures will go into a paper.
---

# Bioinformatics analysis

A number goes into a paper only if **someone else re-ran it and got the same thing**. In this
team that someone is an agent from a different vendor. The analysis is a set of scripts that
rebuild every number and figure from raw downloads, not a sequence of interactive steps.

## Hard rules

1. **Scripts, not sessions.** Every result is produced by a committed script in `analysis/`
   (R or Python), run from the top with a fixed seed, reading only `data/raw/` and writing
   `results/` and `figures/`. Record package versions (`sessionInfo()` /
   `pip freeze` → `results/env.txt`).
2. **Raw data is read-only and documented.** `data/README.md` lists every accession, the
   download URL and date, the file checksums and the sample inclusion and exclusion criteria, with counts.
3. **Pre-specify, then explore.** Write `analysis/PLAN.md` before running the main analysis:
   primary comparison, covariates, thresholds and multiple-testing method. Anything decided after
   seeing results is labelled exploratory in the paper.
4. **Cross-check every key result** (`references/cross-check.md`). The key results are those in the abstract, those in a main
   figure and those a claim depends on. Each is re-derived by an agent of another vendor, from the
   raw data, in the other language where practical (R ↔ Python), then compared with tolerances,
   through `request_review` (kind `analysis` / `statistics`). Disagreements that remain go to the person.
5. **Leakage and overfitting are checked before any performance is reported.** Feature
   selection inside the CV folds, no duplicated patients across cohorts, and batch not confounded
   with class. An AUC ≥ 0.95, or perfect separation, triggers a written investigation (see
   `references/pitfalls.md`).
6. **Never fabricate or "tidy" results.** Do not drop samples, change thresholds or switch
   methods to reach significance. Every change goes in `analysis/CHANGELOG.md` with its reason,
   and the person is told when it changes a conclusion.
7. **Figures follow the person's rules, then the journal** (`references/figures.md`, `journal_guide`):
   English only, Arial or Helvetica, each panel one bold black title and no subtitle, 5–9 panels
   per figure (ideally 6–7). Save every panel separately with `save_panel()` (theme_pub.R /
   pubfig.py — it refuses Chinese text, subtitles and panel letters) at final size, 600 dpi. The
   reviewer assembles each figure with `templates/assemble_figure.R` once all its panels are
   final; it adds the aligned bold A, B, C… labels. Analysts do not assemble figures.

8. **Answer the main question before writing.** No manuscript is drafted while the main result
   is unexplained: a gap between internal CV and external validation, a cohort that disagrees
   with another, or an effect that depends on normalisation is investigated first
   (`references/pitfalls.md` — leave-one-cohort-out, transfer matrix, normalisation strategies
   fixed in advance). When the main aim fails, stop and bring the person a re-scoped question
   with a signal pilot (research-proposal rule 6) instead of writing up the failure.
9. **Independent first, then cross-review.** Each agent writes its own audit or report from
   the raw files before reading teammates' conclusions; agreement is not evidence. "Pre-specified"
   or "locked" is claimed only when a commit or file timestamp from before the results proves it.

10. **Two decisions belong to the person.** (a) At the end of the proposal: 2–4 candidate main
   aims, each with its signal pilot, for the person to choose (research-proposal rule 4/6).
   (b) When the analysis is done: send_message to `human` with the main result and its
   evidence, and ask whether to write it up or switch to another candidate aim and keep
   analysing. No manuscript is started before the person answers "write it up".

## Workflow

1. **Plan**: write `analysis/PLAN.md` from the proposal (aims → analyses → figures and tables).
   Get it through `request_review`, then confirm it with the person.
2. **Data**: download, QC and harmonise (`references/pipelines.md` §1). Produce a QC report
   (PCA, sample correlation, library sizes, batch). Get it through `request_review`.
3. **Primary analyses**: one script per aim. Each writes a tidy results table with effect, CI,
   P and FDR, plus the n used.
4. **Cross-check**: an agent of another vendor reproduces the key numbers independently. Use
   `submit_review` with a comparison table (value A, value B, difference, within tolerance?).
5. **Sensitivity and validation**: alternative methods, covariate sets, leave-one-cohort-out
   and independent cohorts. Report all of them, including the ones that fail.
6. **Figures**: build each figure with `templates/theme_pub.R` or `templates/pubfig.py` at the
   target journal's size. Use `request_review` (kind `figure`) with the figure checklist.
7. **Hand-off to writing**: `results/summary.md` gives every number the manuscript will quote,
   with its script, file and line. The writer quotes from this file only.

## Team roles

- **Analyst (vendor A)**: writes the scripts and owns PLAN.md.
- **Replicator (vendor B)**: re-derives the key results independently, in the other language
  where practical, and checks code for leakage, wrong contrasts, off-by-one sample matching and
  hard-coded paths.
- **Statistical reviewer (vendor C, or the replicator)**: checks design, test choice,
  multiplicity, effect sizes and CIs, and the causal language.
- **Figure editor**: checks every figure against the journal specs and the figure checklist.

## Files

- `references/cross-check.md`: what is re-derived, tolerances, the comparison table
- `references/pipelines.md`: standards per analysis type (bulk, single-cell, enrichment, WGCNA, deconvolution, ML, survival, MR, meta-analysis)
- `references/pitfalls.md`: errors reviewers catch, including leakage, AUC = 1, double dipping and batch confounding
- `references/figures.md`: journal figure specifications compared, colour, the figure checklist
- `templates/theme_pub.R`: ggplot2 theme and save helper at journal sizes
- `templates/pubfig.py`: matplotlib style and save helper at journal sizes
