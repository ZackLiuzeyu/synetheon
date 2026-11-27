# Standardized literature search

## 1. Frame the question

| Element | Clinical (PICO) | Exposure / mechanism (PECO) | Bioinformatics example |
|---|---|---|---|
| P | Patients / population | Population or tissue | LN kidney biopsies; tubulointerstitium |
| I / E | Intervention | Exposure, gene, pathway, cell state | Mitochondrial protein import genes |
| C | Comparator | Unexposed / healthy / other disease | Living donors; other nephropathies |
| O | Outcome | Phenotype, function, outcome | Tubular injury, eGFR, progression |

Write 2–4 questions, from descriptive to causal:
1. Is X altered in P compared with C?
2. Is X specific to P, or shared with other diseases?
3. Is X independent of the known dominant signal, such as interferon, inflammation or cell composition?
4. Is X linked to outcome, and is there causal support (perturbation, MR, knockout)?

## 2. Build the search strategy

For each concept, gather the MeSH term plus its free-text synonyms. Combine synonyms with OR and concepts with AND.

```
("Lupus Nephritis"[Mesh] OR "lupus nephritis"[tiab] OR "lupus glomerulonephritis"[tiab])
AND ("Mitochondria"[Mesh] OR mitochondri*[tiab] OR "unfolded protein response"[tiab] OR UPRmt[tiab])
AND (transcriptom*[tiab] OR "single-cell"[tiab] OR "RNA-seq"[tiab] OR microarray[tiab])
```

PubMed field tags:
- `[Mesh]`: MeSH term, including narrower terms.
- `[tiab]`: title and abstract.
- `[ti]`: title only.
- `[pt]`: publication type (`review[pt]`, `systematic review[pt]`, `randomized controlled trial[pt]`).
- `[dp]`: date (`2022:2026[dp]`).
- `[1au]`: first author.
- A trailing `*` truncates a word; quotes mark an exact phrase.

Run these search sets each time and log them:

| Set | Purpose | Pattern |
|---|---|---|
| S1 | Field core | disease AND mechanism |
| S2 | Method in field | disease AND (single-cell OR Mendelian randomization OR machine learning OR WGCNA OR spatial) |
| S3 | Recent reviews | disease AND mechanism AND (review[pt]) AND last 3 years |
| S4 | Cross-disease | mechanism/gene AND (kidney OR other organ) NOT disease |
| S5 | Novelty probes | the exact proposed combination (gene + disease + method) — expect few hits |
| S6 | Clinical anchor | disease AND outcome/biomarker/prognosis |

`search_literature` returns about 8–20 records per call. Use narrower strings in place of one
broad string, and give every string its own log entry. For coverage outside PubMed, the
person can run the same strings in Web of Science or Embase. Ask them to.

## 3. Search log (`proposal/search_log.md`)

```
| # | Date | Database | String | Filters | Hits | Kept | Note |
| S1 | 2026-11-27 | PubMed | (...) | 2016:2026[dp] | 214 | 31 | |
```

Also record the datasets searched (GEO query strings, the portals checked).

## 4. Screening (`proposal/screening.md`)

- **Inclusion:** original studies or systematic reviews about P and X; human data first, then animal models; any design.
- **Exclusion:** off-topic; conference abstracts with no full text; duplicates; retracted papers. A retracted paper is cited only to discuss the retraction itself.
- Record every excluded paper with a one-word reason, such as off-topic, population, design or duplicate.
- For each included paper, record:
  - year, design and n;
  - data used (accessions);
  - method;
  - the main finding, in one sentence and only from what was actually read (the abstract at minimum);
  - limitations;
  - PMID/DOI.

## 5. Evidence map (`proposal/evidence_map.md`)

A table with three columns: established (≥ 2 independent concordant studies) / contested (conflicting results) / untested. Under it, list:
- the methods that have been used, and which have not;
- the public datasets used so far, and the unused or new ones (check GEO for series from the last 2 years);
- the leading groups and their latest papers. Reviewers will be drawn from these groups, so their work must be cited fairly.

## 6. Gap types

| Gap | Question to ask | Typical topic |
|---|---|---|
| Population | Shown in disease A, never in B? | Same mechanism in an under-studied disease or compartment |
| Mechanism | Associated but never explained? | Upstream regulator, cell type of origin, causal test |
| Method | Only bulk / only one cohort / no composition adjustment? | Single-cell, deconvolution-adjusted, multi-cohort, perturbation data (Perturb-seq), MR |
| Data | New public data not yet analysed? | Re-analysis of recent large atlases or cohorts |
| Translation | Biology known, no clinical anchor? | Link to outcome, a biomarker panel, drug repurposing (CMap / LINCS / DrugBank) |
| Contradiction | Studies disagree? | Explain the disagreement (cohort, platform, confounder) |

A good bioinformatics topic usually combines two kinds of gap: a mechanism gap answered with a method gap, or a data gap answered with a translation gap. "Another WGCNA + LASSO hub-gene paper on public data" with no new question is not a gap. Reviewers reject these on sight.
