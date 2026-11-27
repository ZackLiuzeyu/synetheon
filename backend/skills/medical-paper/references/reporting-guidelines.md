# Reporting guidelines

Reporting guidelines are maintained by the EQUATOR Network (https://www.equator-network.org).
Journals expect the completed checklist at submission. Versions change: confirm the current
version on EQUATOR or in the journal's instructions before filling one in.

## Which guideline

| Study design | Guideline | Notes |
|---|---|---|
| Randomised controlled trial | **CONSORT** (updated as CONSORT 2025) | + extensions: cluster, non-inferiority/equivalence, pilot/feasibility, harms, abstracts |
| Trial protocol | **SPIRIT** (updated as SPIRIT 2025) | |
| Observational: cohort, case-control, cross-sectional | **STROBE** | + RECORD (routinely collected data), STREGA (genetic association) |
| Systematic review / meta-analysis | **PRISMA 2020** | + PRISMA-S (search), PRISMA-ScR (scoping), PRISMA-P (protocol); register in PROSPERO |
| Meta-analysis of observational studies | **MOOSE** | often used with PRISMA |
| Diagnostic accuracy | **STARD 2015** | |
| Prediction model (development/validation) | **TRIPOD** (TRIPOD+AI for machine learning) | |
| Case report / case series | **CARE** | |
| Animal research | **ARRIVE 2.0** | "Essential 10" are the minimum |
| Qualitative research | **SRQR** or **COREQ** (interviews/focus groups) | |
| Quality improvement | **SQUIRE 2.0** | |
| Economic evaluation | **CHEERS 2022** | |
| Clinical practice guideline | **AGREE II** / **RIGHT** | |
| AI in medical imaging | **CLAIM** | |
| Omics / biomarker studies | **REMARK** (tumour markers), **MIAME** (microarray), **STROBE** or **TRIPOD** for the clinical analysis | state data deposition (GEO, SRA, EGA…) with accession numbers |

When a study fits several (e.g. a multi-omics cohort building a prediction model), report
against the one matching the **main claim** and borrow items from the others; say so.

## Items reviewers check most often

### CONSORT (trials)
- Trial registration number and registry, before first enrolment; protocol availability
- Pre-specified **primary outcome** (and any change after the trial started, with reasons)
- Sample size calculation: effect assumed, alpha, power, dropout
- Randomisation: sequence generation, allocation concealment, who enrolled/assigned
- Blinding: who was blinded (participants, care providers, outcome assessors, analysts)
- **Participant flow diagram** with numbers randomised, receiving intervention, lost, analysed
- Analysis population (ITT / per-protocol / modified ITT) and handling of missing data
- For each outcome: result per group, **effect size with 95% CI**; harms in each group
- Baseline table **without** significance tests between randomised groups

### STROBE (observational)
- Design stated in title or abstract; setting, dates of recruitment, follow-up, data collection
- Eligibility, sources and methods of selection; for matched studies, matching criteria
- Clear definition of outcomes, exposures, predictors, **confounders and effect modifiers**
- How quantitative variables were handled (categorised? why these cut-points?)
- How confounding was addressed (DAG / rationale for covariates), missing data, sensitivity analyses
- Numbers at each stage (flow diagram recommended); unadjusted **and** adjusted estimates
- Causal language avoided; limitations: bias direction and magnitude, generalisability

### PRISMA 2020 (systematic reviews)
- Registration (PROSPERO ID) and protocol; deviations from it
- **Full search strategy** for at least one database (in a supplement), dates searched, all sources
- Selection process (how many reviewers, independently?), data extraction, **risk of bias tool**
  (RoB 2 for RCTs, ROBINS-I/ROBINS-E for non-randomised, QUADAS-2 for diagnostic)
- PRISMA flow diagram with numbers at each step and reasons for full-text exclusion
- Effect measures, synthesis methods, heterogeneity (I², τ²), small-study effects / publication bias
- **Certainty of evidence (GRADE)** per outcome

### STARD (diagnostic accuracy)
- Index test and reference standard, with rationale and positivity thresholds (pre-specified?)
- Whether assessors were blinded to the other test's result
- Flow of participants, indeterminate results and how handled
- Sensitivity, specificity (and/or PPV/NPV, likelihood ratios) **with 95% CI**; 2×2 table

### TRIPOD / TRIPOD+AI (prediction models)
- Source of data, participants, outcome definition and timing, predictors and when measured
- Sample size / events per candidate predictor; missing data handling
- Model development: model type, predictor selection, **internal validation** (bootstrap / CV)
- Performance: **discrimination** (C statistic / AUC with CI) and **calibration** (plot, slope,
  intercept / calibration-in-the-large); clinical utility (decision curve) where relevant
- External validation if claimed; full model presented (or code/weights available)
- For ML: hyperparameter tuning, data leakage prevention, fairness across subgroups

### CARE (case reports)
- Patient consent for publication; de-identification
- Timeline; diagnostic assessment and reasoning; interventions; follow-up and outcomes
- What is new or instructive; the patient's perspective (if available)

## The checklist file

Keep `checklist_<guideline>.md` in the project:

| Item | Description | Section / page | Status |
|---|---|---|---|
| 1a | Identification as a randomised trial in the title | Title | ✅ |
| 17a | Primary outcome: result per group, effect size and 95% CI | Results ¶3, Table 2 | ⚠️ CI missing |

Status: ✅ reported · ⚠️ incomplete · ❌ missing · N/A (with reason).
