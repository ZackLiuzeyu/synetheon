# House style (default manuscript template)

Distilled from a supervisor-edited research manuscript (multi-cohort bioinformatics + experimental validation): its 488 tracked insertions, 248 deletions, 2 comments and its Word formatting. Use it whenever the person names no journal; when they do, the journal's rules (`journal_guide`) win on anything they specify, and this file fills the rest.

Examples below are paraphrased patterns, not text from the source manuscript.

## 1. What the supervisor changes — apply these before anyone sees a draft

### 1.1 Abstract: structured, as in the reference manuscript
- The format reference is the person's latest manuscript (Manuscript--Hua20261129.docx, Nov 2026). Its abstract is **structured**: "Abstract" as a heading, then four paragraphs that start with a bold label — **Background:**, **Methods:**, **Results:**, **Conclusions:** — and the **Keywords:** line. (An earlier draft had one unstructured paragraph; the latest manuscript replaced it, so follow the structured form unless the person or the target journal says otherwise.)
- Background: the clinical problem, what is known ("While X dominates…"), the gap ("it remains unclear whether…").
- Methods: one or two sentences naming the data and the approach.
- Results: the key findings as mechanism-level claims, with only the numbers that carry them.
- Conclusions: only what the results support, with the main caveat honestly compressed to a clause.
- Keywords: about 6, separated by semicolons, mixing disease, cell type, mechanism, key gene (italic) and method.

### 1.2 Stronger framing at the top, careful claims in Results
- The Background and Introduction use stronger verbs where the literature supports them: "is associated with" → "strongly predicts", "is a well-characterised feature of" → "dominates", "carries" → "harbors".
- Results and Discussion stay cautious:
  - "the effect disappeared" → "was no longer statistically significant";
  - "tracks" → "is associated with".
- Rule: the strength of a verb matches the strength of the evidence behind *that* sentence. Introduction verbs summarise other people's established evidence; Results verbs describe your data.

### 1.3 Introduction: three paragraphs, funnel shape
Rewritten from six loose paragraphs into three:
1. **Problem → known → gap**: disease burden; what predicts outcome; what the molecular field has shown; "However, whether … has remained unclear." Then why the gap exists (a technical or conceptual reason) and the precise question.
2. **Mechanism and enabling resources**: the biology that makes the hypothesis plausible, then the new datasets or tools (atlases, perturbation screens, cohorts) that make the question answerable now. End with "These resources make it possible to move beyond … toward …".
3. **"In this study, we …"**: the data integrated, what was identified, and the main findings in 3–4 sentences, including the limitation that matters. Close with "Together, these findings define … and nominate … as a candidate …".
- Cite in ranges, like [1–3], at the end of the claim they support. No paragraph without a citation except the last.

### 1.4 Methods: complete sentences, no telegraphic lists
- Fragments become full sentences with a subject and a verb.
  - Before: "Wald ratio or IVW estimates were computed, with MR-Egger and weighted median when ≥3 instruments were available, Cochran's Q, and Steiger directionality."
  - After: "MR estimates were obtained using the Wald ratio or inverse-variance weighted method. MR-Egger and weighted median analyses were performed when ≥ 3 instruments were available. Cochran's Q and the Steiger directionality test were used to assess heterogeneity and directionality, respectively."
- Long sentences joined with a comma become two sentences.
- Each test is named with the purpose it serves ("…were used to assess…").
- Explain why a marker is used before using it: "X expression is associated with Y in patients with Z [refs]. X therefore served as a reference marker linking … to …".
- Numbered subsections, e.g. "2.1 …" to "2.18 Statistical analysis". Statistical analysis is always the last one.
- Subsection titles describe the evaluation honestly: "external validation" became "cross-cohort evaluation" when the cohorts were not truly external.

### 1.5 Results: declarative subsection titles
- Each subsection title states the finding as a sentence: "3.3 Reduced tubulointerstitial scores are shared across nephropathies and associated with injured-cell composition".
- Each subsection takes one paragraph or two. Open with what was tested, then the result with statistics, then one sentence on what it means. Leave interpretation to the Discussion.
- Report the direction **and** consistency of a result: "showed a consistent direction of change", not "showed the same direction".

### 1.6 Statistics formatting: spaces around every operator
The single most frequent edit (hundreds of instances):

| Before | After |
|---|---|
| n=30 | n = 30 |
| P<0.05 | P < 0.05 |
| \|r\|≥0.5 | \|r\| ≥ 0.5 |
| (≥20 cells) | (≥ 20 cells) |
| ρ=−0.63 | ρ = −0.63 |
| β=−0.39, P=0.018 | β = −0.39, P = 0.018 |
| AUC 1.00 | AUC = 1.00 |
| Fig. 3A,B | Fig. 3A, B |
| R²=0.86 | R² = 0.86 |

- P is italic capital *P*; use an exponent: 2×10⁻⁸, not 2e-8.
- Effect sizes come with their uncertainty: "0.59 [0.15, 0.84] (0.003)" in tables, "ρ = 0.59, 95% CI 0.15–0.84, P = 0.003" in text.
- Avoid "≈" for a reported statistic. The supervisor asked *"why is this approximately equal?"*: report the exact value or a range.
- **AUC = 1 or perfect separation is a red flag**. The supervisor asked *"does AUC = 1 mean overfitting?"*. Before reporting it, check for leakage (features selected on the same samples, duplicated patients, batch confounded with class) and small-n optimism. Report cross-validated or external performance, or explain explicitly why it is not overfitting.

### 1.7 Front matter and declarations
- Title page, as in the reference manuscript (about two pages, its own section; the abstract starts on a new page), blocks in this order with a blank line between them: **Title:** <title> · **Authors:** names with superscript affiliation numbers (^1†^ for equal contribution) · **Addresses:** one line per affiliation, starting with the superscript number · "† X and Y contributed equally to this work and share first authorship." · **Correspondence:** each corresponding author's name in bold, then department, address and E-mail (and telephone / fax when given) · then the declarations below, each a bold label on its own line followed by its text.
- Corresponding authors without an asterisk in the byline. Superscript numbers for affiliations.
- Affiliation format: `School of …, University, City, Province, Country.` (no postcode, no "Province").
- Correspondence block: full name, department, university, city + postcode, province, country, then `E-mail: …`. One block per corresponding author.
- Declarations order: Supplementary Information; Acknowledgments; Ethics approval; Author contributions (CRediT terms, e.g. "Conceptualization, Data curation, Formal analysis, … Writing – original draft"); **Funding** (programme name and grant number in parentheses for every grant); Data availability statement; Conflict of interest statement.
- Every declaration is a full sentence ending with a full stop ("The authors declare that they have no competing interests.").

### 1.8 Spelling and terminology
- One spelling convention throughout. The supervisor rewrote the abstract in American spelling (signaling, harbors, program, prioritization) while the body was British: **default to American** unless the journal is British-style, and convert the whole text, not one section.
- Define each abbreviation at first use in the abstract and again in the main text: lupus nephritis (LN), proximal tubule (PT).
- Hyphenate compound modifiers consistently ("PT identity-adjusted", "cross-cohort"), and never hyphenate a phrase used as a noun ("PT identity adjustment").

## 2. Manuscript structure

```
Title (one sentence: the mechanism and the disease; no question, no abbreviation)
Authors, affiliations, correspondence
Supplementary Information · Acknowledgments · Ethics approval · Author contributions
Funding · Data availability statement · Conflict of interest statement
Abstract (one paragraph) · Keywords
1. Introduction
2. Materials and methods   2.1 … 2.n Statistical analysis
3. Results                 3.1 <finding as a sentence> …
4. Discussion
5. Conclusion
Figure legends
References
Tables (or in the text where first cited)
```

**Discussion** (five paragraphs):
1. The principal findings in 4–5 sentences, without statistics.
2. How the work builds on and differs from prior studies, citing them.
3. Mechanistic interpretation, including evidence that does not fit.
4. Clinical or translational meaning, and what it would take to use it.
5. Limitations, with a specific consequence for each one; "small sample size" alone is not a limitation statement.

**Conclusion**: a single paragraph. It claims only what the Results support, then states what must be validated next.

**Figure legends**:
- Begin with `Fig. N` in bold, followed by a title that states what the figure shows.
- Then describe each panel as (A) … (B, C) …, giving the method, the n, and the test.
- Define the significance symbols: *FDR < 0.05, ** < 0.01, *** < 0.001.
- End by noting any caveat in the figure, e.g. "the proposed sequence remains to be established".

**Tables**:
- Caption `Table N <title>` above the table, with the label in bold.
- Three-line tables: rules at the top, under the header and at the bottom, with no vertical lines.
- 8.5 pt text, centred cells.

## 3. Page layout (Word)

| Element | Setting |
|---|---|
| Paper, margins | A4 (21.0 × 29.7 cm); top/bottom 2.54 cm, left/right 3.17 cm; page number in the footer |
| Line numbers | Continuous, every line |
| Body text | Times New Roman 10 pt, justified, line spacing 1.5, first-line indent 0.71 cm (≈ 2 characters), no space between paragraphs |
| Title | "Title:" in bold, then the title in regular weight; left-aligned, 10 pt after |
| Title page | Its own section (the abstract starts on a new page); blocks separated by a blank line; labels bold |
| Heading 1 (1. Introduction) | Bold, left, 8 pt before / 5 pt after, keep with next |
| Heading 2 (2.1 …) | Bold, left, 5 pt before / 5 pt after |
| Abstract | "Abstract" as a Heading 1; Background / Methods / Results / Conclusions / Keywords paragraphs with a bold label, no indent, 5 pt after |
| Figure legends | Under "Figure legends": the assembled figure centred, then its legend — justified, line spacing 1.15, 5 pt after; only "Fig. 1" / "Table 1" bold, the rest regular |
| Tables | 8.5 pt, centred, three-line |
| References | EndNote, numbered, single-spaced, hanging indent 1.27 cm |
| Figures in the text | Full text width (14.7–15.2 cm), exported at ≥ 300 dpi (the source mixed 96, 220 and 300 dpi images — export everything at 300 dpi or more) |

Reference format, the EndNote style used (it is the BMC style):

```
1.Anders H-J, Saxena R, Zhao M-H, Parodis I, Salmon JE, Mohan C: **Lupus nephritis**. *Nat Rev Dis Primers* 2020, **6**(1):7.
```
List the authors up to 10, then "et al". Separate the authors from the title with a colon. The article title is bold, the journal abbreviation italic and without dots, then Year, the volume in bold, (Issue):pages. In Markdown write `1. Author: **Title**. *J Abbrev* Year, **6**(1):7.`; md2docx prints EndNote's "1.Author" numbering.

Two files apply this layout:
- `templates/house-style.docx`, the empty template.
- `templates/md2docx.py`, which turns a Markdown draft written to `templates/manuscript-skeleton.md` into a .docx in this layout.

## 4. Checklist before handing a draft to the person
- [ ] Abstract: one paragraph of about 200 words, structured gap → here → findings → together.
- [ ] Introduction: three paragraphs ending with "In this study, we …".
- [ ] Results subsection titles are declarative sentences.
- [ ] Spaces around every =, <, >, ≥ and ≤. Panel lists written "A, B". No "≈" for reported statistics.
- [ ] Any AUC near 1 or any perfect separation has been checked for overfitting or leakage, and the check is reported.
- [ ] Methods are in complete sentences, with the purpose of each test stated.
- [ ] One spelling convention throughout, with abbreviations defined at first use.
- [ ] Declarations are complete, with grant numbers, and each ends with a full stop.
- [ ] References verified with `check_references`.
