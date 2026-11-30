<!-- House-style manuscript skeleton (references/house-style.md).
     Write the draft in this file's structure, then: python3 md2docx.py manuscript.md manuscript.docx
     Replace every <...>. Delete the guidance comments. If a journal is chosen, check journal_guide first:
     its section order, abstract form and reference style override this skeleton. -->

# <One-sentence title: mechanism/finding + disease; no question, no abbreviation>

<!-- Title page: the same blocks, in this order, as the reference manuscript (Manuscript--Hua20261129.docx);
     about two pages. md2docx puts "Title:" before the title and a blank line between blocks. -->

**Authors:** <First Last>^1†^, <First Last>^1†^, <First Last>^2^, <First Last>^3^

**Addresses:**

^1^<School/Department>, <University>, <City>, <Province>, <Country>.

^2^<School/Department>, <University>, <City>, <Province>, <Country>.

^3^<School/Department>, <University>, <City>, <Province>, <Country>.

† <First Last> and <First Last> contributed equally to this work and share first authorship.

**Correspondence:**

**<Full name>**, <Department>, <University>, <City> <postcode>, <Province>, <Country>. E-mail: <address>

**<Full name>**

<Department>, <University>, <City> <postcode>, <Province>, <Country>. Telephone: <+86-…>, Fax: <+86-…>, E-mail: <address>

**Supplementary Information**

<What the supplementary files contain.>

**Acknowledgments**

<People and resources; not funders.>

**Ethics approval**

<Committee name and approval number; consent; or "Not applicable: public de-identified data only.">

**Author contributions**

<Name>: Conceptualization, Data curation, Formal analysis, Investigation, Methodology, Software, Visualization, Writing – original draft. <Name>: Writing – review & editing, Supervision, Resources, Funding acquisition.

**Funding**

This work was supported by <programme> (<grant number>) and <programme> (<grant number>).

**Data availability statement**

<Accessions (GEO GSE…, SRA PRJNA…), repositories with DOIs for code (Zenodo), and what is available on request.>

**Conflict of interest statement**

The authors declare that they have no competing interests.

## Abstract

**Background:** <The clinical problem and why it matters. "While <X> dominates <Y>, it remains unclear whether <gap>.">

**Methods:** <What was integrated and how: cohorts, data types, main analyses.>

**Results:** <Three or four findings at the level of mechanism, with the key numbers.>

**Conclusions:** <Only what the results support, with the main caveat. "Together, our findings define <A> and nominate <B> as <C>.">

**Keywords:** <disease>; <cell type or tissue>; <mechanism>; *<GENE>*; <outcome>; <method>

## 1. Introduction

<Paragraph 1 — problem, then what is known, then the gap. Burden and clinical stakes [1–3]. What predicts outcome. What molecular studies have shown [4–6]. "However, whether <precise question> has remained unclear." Why the gap exists: the technical or conceptual reason. The exact question this paper answers.>

<Paragraph 2 — mechanism and the resources that enable the study. The biology that makes the hypothesis plausible [7–10]. What previous studies could not separate. The new datasets or tools (atlases, perturbation screens, cohorts) that make it testable now [11–13]. "These resources make it possible to move beyond <descriptive> toward <testable>.">

<Paragraph 3 — "In this study, we integrated <…>. We identified <…>. <Main finding 2>. <Main finding 3, including the limitation that matters>. Together, these findings define <…> and nominate <…> as a candidate <…>.">

## 2. Materials and methods

### 2.1 Study design and data sources

<Cohorts, platforms and compartments (Table 1), inclusion criteria, and which data were used for discovery and which for evaluation.>

### 2.2 Data processing and quality control

<Normalisation, batch handling within series, filtering thresholds with spaces around operators (≥ 20 cells), software and versions.>

### 2.3 <Analysis>

<Complete sentences. Name each method, the reason for it, its parameters and what each test assesses ("… were used to assess heterogeneity and directionality, respectively").>

### 2.n Statistical analysis

<Tests and the comparisons they were used for. Multiple-testing correction (FDR, Benjamini–Hochberg). Effect sizes and 95% CIs. Two-sided α. Software (R x.y.z, packages with versions). Which analyses were exploratory.>

## 3. Results

### 3.1 <The finding stated as a sentence>

<What was tested, then the result with statistics (d = −1.59, FDR = 2.5×10⁻⁵; Fig. 1A, B), then one sentence on its meaning. Report the direction and its consistency across cohorts.>

### 3.2 <The finding stated as a sentence>

<…>

## 4. Discussion

<Principal findings in 4–5 sentences, without statistics.>

<How this builds on and differs from prior work [refs].>

<Mechanistic interpretation, including evidence that does not fit.>

<Clinical and translational meaning, and what is needed before use.>

<Limitations, each with its consequence: cohort size and heterogeneity, re-profiled samples that are not independent, correlation rather than causation, cell lines versus tissue, and what validation would resolve each one.>

## 5. Conclusion

<One paragraph: only what the Results support, then the next validation step.>

## Figure legends

<!-- Each assembled figure (figures/Figure1.png, 300–600 dpi; see bioinformatics-analysis references/figures.md)
     goes centred above its legend; only "Fig. 1" is bold. -->

![Fig. 1](figures/Figure1.png)

Fig. 1 <What the figure shows, as a title>. (A) <Panel: method, n, statistic>. (B, C) <…>. \*FDR < 0.05, \*\*FDR < 0.01, \*\*\*FDR < 0.001.

![Fig. 2](figures/Figure2.png)

Fig. 2 <Title>. (A) <…>.

## Tables

Table 1 <Title>

| Cohort | Platform | Compartment | Cases / controls | Role |
|---|---|---|---|---|
| <GSE…> | <array/RNA-seq> | <tissue> | <n / n> | <Discovery> |
| <GSE…> | <…> | <…> | <n / n> | <Evaluation> |

## References

<!-- BMC style as in the reference: authors (up to 10, then "et al"): **title**. *journal* year, **volume**(issue):pages. -->

1. Author AA, Author BB, Author CC: **Title of the article**. *J Abbrev* Year, **Vol**(Issue):pages.
2. Author AA, Author BB, … Author JJ et al: **Title of the article**. *J Abbrev* Year, **Vol**(Issue):pages.
