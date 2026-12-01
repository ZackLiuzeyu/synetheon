# Pitfalls reviewers catch

## AUC = 1, or near-perfect separation
A supervisor's first question on seeing it is "is this overfitting?". Before reporting it, check and write down each of the following:

1. **Leakage.**
   - Were features selected (DE genes, LASSO) on the same samples that were used to evaluate the model?
   - Were scaling, imputation and batch correction fitted on all samples?
   - Is the same patient present in both training and test data (repeat biopsies, re-profiled samples, one GEO series embedded in another)?
2. **Label proxies.** Does a feature encode the label? Examples: a gene used to define the groups; batch or platform identical to the class; a sex gene when the groups differ by sex.
3. **Small n.** With 10 cases versus 5 controls, perfect separation occurs easily by chance. Report the CI (bootstrap), which will be wide. Say "separated the groups in this small cohort", not "diagnostic".
4. **Trivial task.** Disease versus healthy tissue is often easy, and a clinically useful comparison is harder: disease versus mimics, active versus inactive, progressors versus non-progressors. Report the hard comparison.
5. **Correct reporting.** Give the held-out or external AUC with its CI, the baseline model, and how many models were tried.

## Internal CV high, external validation flat
Nested CV inside the discovery cohorts (e.g. AUC 0.98) says little about another platform or
centre. Before reporting, run leave-one-cohort-out and a cohort-to-cohort transfer matrix, and
compare normalisations decided in advance (within-cohort z-score, parameters frozen from
discovery or a reference group, within-sample rank scores). Choosing the normalisation by the
external AUC turns validation into tuning. Compare against more than one published baseline.

## "Not in the IFN gene set" is not "IFN-independent"
Absence from Hallmark IFN-α/γ only means it was not listed. Check public IFN-α/β/γ stimulation
data and ISG resources (Interferome, cell type, dose, time) and keep "no IFN response detected"
apart from "shown independent of IFN".

## Within- vs between-patient effects
With repeated visits, split the score into the patient mean and the deviation from it
(SLEDAI_it = β0 + βB·mean_i + βW·(score_it − mean_i) + covariates + (1|patient)). βB is a
between-patient association, βW a within-patient one; only βW speaks to tracking activity.
Concurrent association is not prediction. Separate confounders (drugs, cell counts) from
mediators and from components of the activity score before adjusting.

## Single-cell support
PBMC data lack neutrophils and do not stand for whole blood. Test per patient (pseudobulk or a
hierarchical model); thousands of cells from one person are one replicate. Separate a change in
cell proportion from a change in expression within a cell type.

## Double dipping
- Genes chosen because they differ between groups are then shown to differ between the same groups. This is circular, so do not report it as a finding.
- A score built from cohort A is "validated" in cohort A re-profiled on another platform. Those are the same patients, so it is not independent validation; call it cross-platform consistency.
- Clusters are found in single-cell data, and then the clusters are tested for differences using the same genes.

## Composition masquerading as regulation
A bulk decrease in gene X can simply mean fewer cells that express X. Adjust for estimated composition or an identity score before calling it a change in expression. Report both, and the reasoning.

## Confounding by batch, platform or centre
Cross-tabulate group by batch before any analysis. If all the cases are in batch 1 and all the controls in batch 2, no correction can rescue the comparison; say so.

## Multiple testing
- Define the family of tests and correct within it.
- Report "nominal P" when a test is uncorrected.
- Do not run many methods and then report only the significant one: report all of them, or pre-specify one.

## P-value and effect-size language
- A non-significant result means "no evidence of a difference". It does not mean "no difference".
- Report effect sizes with CIs. A P value alone is not a result.
- Avoid "trend toward significance".
- Do not write "≈" for a reported statistic; give the value.

## Causal overreach
Correlation, network centrality, hub status and pseudotime order are associations. Causal language needs perturbation data, MR (with its assumptions stated), or experiments; even then, write "supports" rather than "proves".

## Reproducibility gaps
- Every package version is listed.
- Seeds are set.
- Code and processed data are deposited (GitHub plus a Zenodo DOI), and the accessions are listed in Data availability.
