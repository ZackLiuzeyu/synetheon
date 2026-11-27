# Reporting statistics

General principle: a reader must be able to see **how big** an effect is, **how precise**,
and **how it was obtained**. (Consistent with the SAMPL guidelines and major journals'
statistical guidance.)

## Estimates and uncertainty
- Every key estimate with its **95% confidence interval**: "HR 0.72 (95% CI 0.58–0.89)".
- Give absolute measures as well as relative ones where possible (risk difference, NNT,
  absolute event rates per group), especially for treatment effects.
- **Exact p values** to 2–3 significant digits ("p = 0.03", "p = 0.12"); "p < 0.001" for very
  small ones. Never "p = 0.000" or "p = NS". Do not report p alone without the estimate.
- Do not call a non-significant result "no effect" or "no difference": say the data are
  compatible with a range (the CI), and whether the study was powered for it.
- Avoid "trend towards significance" and "marginally significant".

## Descriptive statistics
- Mean (SD) for roughly symmetric data; median (IQR) for skewed data; n (%) for categories
  — with the denominator clear when it is not the whole group.
- SD describes spread; SE/CI describes precision of an estimate. Do not use "mean ± SE" to
  describe a sample.
- Percentages: one decimal place at most for n < 100 usually unnecessary; keep consistent.

## Methods section must state
- The test or model for each analysis, and the assumptions checked (normality,
  proportional hazards, linearity of continuous predictors, collinearity).
- Two-sided tests and the alpha level; how **multiplicity** was handled (or that analyses
  beyond the primary are exploratory).
- **Missing data**: amount per variable, assumed mechanism, method (complete case, multiple
  imputation with the number of imputations and variables in the model).
- Which analyses were **pre-specified** and which post hoc; subgroup analyses with
  interaction tests, not separate p values per subgroup.
- Software and version (e.g. R 4.x with packages and versions, SPSS, Stata).

## Regression
- Report the outcome, the model (linear, logistic, Cox, Poisson/negative binomial, mixed),
  all covariates, and **why** they were included (confounders from prior knowledge / a DAG,
  not stepwise selection on p values).
- Give unadjusted and adjusted estimates with 95% CI; units of continuous predictors
  ("per 10 mmHg").
- Logistic: OR is not a risk ratio when outcomes are common; say so or report RR.
- Cox: check proportional hazards; give the number of events; median follow-up (reverse KM).
- Events per variable: too few events for the number of predictors means overfitting.

## Diagnostic and prognostic accuracy
- Sensitivity, specificity, PPV, NPV, likelihood ratios — each with 95% CI, with the 2×2 table.
- AUC with 95% CI; for prediction models also **calibration** (plot, slope, intercept) and
  internal validation (bootstrap optimism correction or cross-validation); decision curve
  analysis for clinical utility.
- Thresholds: pre-specified or data-driven (if data-driven, the estimate is optimistic).

## Omics / high-dimensional data
- Correction for multiple testing (FDR / Benjamini–Hochberg; state the threshold, e.g. q < 0.05).
- Normalisation and batch-effect handling; quality control filters.
- Separate discovery and validation sets (or cross-validation); no information leakage
  (feature selection inside the resampling loop).
- Deposit data with accession numbers; share code.

## Language that matches the design
- Randomised trial: "reduced", "improved", "the effect of".
- Observational: "was associated with", "was linked to", "higher rates of". Causal claims only
  with an explicit causal-inference design (target trial emulation, IV, RD, MR…) and its assumptions.
- Correlation ≠ agreement (use Bland–Altman for agreement).
