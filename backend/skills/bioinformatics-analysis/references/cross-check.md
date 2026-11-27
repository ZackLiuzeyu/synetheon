# Cross-checking between agents

Different models make different mistakes. Claude, Codex (GPT) and Gemini rarely share the same bug, so an independent re-derivation by another vendor catches errors that self-review misses.

## What is re-derived

| Result type | The replicator re-derives | Tolerance |
|---|---|---|
| Sample counts after QC | Inclusion/exclusion from raw metadata | Exact |
| Group assignment / contrast | Labels from the GEO series matrix / clinical file | Exact |
| DE statistics (logFC, P) | Same method, independently coded | logFC ± 0.01; P same order of magnitude; same direction |
| Gene/feature lists | Top hits, set overlap | Jaccard ≥ 0.9 at the stated threshold; every top-10 gene present |
| Scores (GSVA, ssGSEA, singscore) | Score per sample | Spearman ρ ≥ 0.99 with the original |
| Correlations / regression β | Coefficient, CI, P | Coefficient ± 0.01; CI overlaps; same significance call |
| Model performance (AUC, C-index) | From the same splits/seed, and from a fresh CV | ± 0.02; investigate if the fresh CV drops by > 0.05 |
| MR estimates | Instruments, harmonisation, estimate | Same SNP set; estimate ± 5% |
| Meta-analysis | Pooled estimate, I² | ± 0.01; I² ± 2 points |
| Figures | Re-plot from the results table | Same values, same n, same test annotation |

Re-derive in the other language when practical (limma in R ↔ statsmodels/pydeseq2 in Python). At a minimum, re-implement the scoring or statistic step yourself rather than re-running the analyst's script, because re-running the same script only reproduces its bugs.

## The comparison table (the body of `submit_review`)

```
| # | Result (where quoted) | Analyst | Replicator | Δ | Within tolerance | Note |
| 1 | n LN / control after QC (Methods 2.2) | 32 / 15 | 32 / 15 | 0 | yes | |
| 2 | ρ(score, injury), GSE32591 (Fig 5C) | −0.58 | −0.56 | 0.02 | no (±0.01) | different gene ID mapping: 3 genes dropped |
```

Then the verdict:
- **accept**: everything is within tolerance;
- **minor**: differences are explained and do not change any claim;
- **major** or **reject**: a claim changes, or a difference cannot be explained.

Mark [BLOCKING] each row that must be fixed before the number is quoted.

## Code review points (the replicator also reads the code)

- Contrast direction: case versus control, and the sign of logFC.
- Sample matching: metadata order versus expression-matrix columns, checked by ID and not by position.
- Gene ID mapping: duplicated symbols are collapsed explicitly; the platform annotation version is recorded.
- Normalisation is not applied twice; the log scale is applied once.
- Filtering is done blind to the outcome.
- Feature selection, scaling and imputation are fitted inside the CV folds only.
- Random seeds are set; no results depend on a hard-coded absolute path.
- Multiple testing: correction applied over the right family.
- Survival: time units, event coding, proportional-hazards check.

## Disagreements

If the analyst and the replicator cannot reconcile a number after one exchange, the author answers with `respond_review` and stance `dispute`. The person then sees both values and both explanations in the Reviews tab and decides. Neither number is quoted until then.
