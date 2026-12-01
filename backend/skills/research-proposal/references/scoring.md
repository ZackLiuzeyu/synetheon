# Scoring candidate topics

Score every candidate 1–5 on each axis using the anchors, with the evidence for each score.
At least two agents from different vendors score independently and compare. A difference of 2 points or more on an axis is discussed. If it persists, both scores go to the person.

## Innovation (创新性)

| Score | Anchor |
|---|---|
| 5 | New question or mechanism; novelty probes (S5) find no paper combining these elements; changes how the field thinks |
| 4 | Known mechanism in a new disease/compartment with a causal or composition-aware design nobody has applied |
| 3 | New combination of known elements with a clear added value (new data, independent validation, specificity test) |
| 2 | Incremental: same question as existing papers with a different dataset |
| 1 | Already published (name the paper) or a template analysis without a question |

Evidence: the S5 search strings with their hit counts; the 1–3 closest papers, verified; one sentence on what this topic adds beyond each of them.

## Clinical significance (临床意义)

| Score | Anchor |
|---|---|
| 5 | Addresses an outcome patients and clinicians care about (progression, response, mortality) with a path to a test or treatment decision |
| 4 | Explains heterogeneity in prognosis or treatment response; candidate biomarker with an outcome link |
| 3 | Mechanistic insight with a plausible clinical anchor (eGFR, histology, activity score) |
| 2 | Mechanism only; clinical relevance is speculative |
| 1 | No credible link to patients |

Evidence:
- disease burden, with a cited source;
- the current clinical gap (guideline or review, cited);
- which clinical variable in the data anchors the finding.

## Feasibility (可行性)

| Score | Anchor |
|---|---|
| 5 | All data public and checked (accessions, n per group, variables present); methods standard and available in the team; independent validation cohort exists |
| 4 | Data available; one component needs work (harmonisation, access request with short turnaround) |
| 3 | Discovery feasible; validation weak (small n, re-profiled samples) or needs wet-lab confirmation the person can do |
| 2 | Key data restricted/controlled access with uncertain approval, or n too small for the main analysis |
| 1 | Depends on data or experiments that do not exist or cannot be obtained in the time frame |

Evidence: a data table (accession, platform, tissue, n cases/controls, clinical variables, access); a power or precision note for the main analysis; compute and time needs; the skills required, and whether the team has them.

## Kill criteria — drop the candidate if any apply

- The signal pilot (SKILL.md rule 6) shows no effect that transfers across discovery cohorts, or the main aim is a re-evaluation whose expected answer is "no added value".
- A published paper already answers the main question (innovation 1).
- Fewer than about 10 samples per group for the main comparison, and no independent cohort.
- The main claim needs causal language that the design cannot support, and there is no perturbation, MR or experimental arm.
- A required dataset is unavailable or lacks the needed variable.
- An ethics or data-use restriction is incompatible with the plan.

## Combining

Report the three scores separately; do not sum them into one number. Rank the candidates by feasibility ≥ 3 first, then innovation, then clinical significance, and explain the recommendation in two sentences.

The person may weight the axes differently, for example "I need a paper in 6 months" (feasibility first) or "aiming for a top journal" (innovation first). Ask them which applies.
