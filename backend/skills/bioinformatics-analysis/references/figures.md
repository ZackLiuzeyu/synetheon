# Figure standards

Build every figure at its **final printed size**: choose the column width first, then set font sizes in points at that size. A figure drawn at 30 cm and shrunk to 8.5 cm ends up with 3 pt text, and journals reject that.


## The person's figure rules (always apply; they override the defaults below)

1. **English only.** No Chinese anywhere in a figure — titles, axes, ticks, legends, labels, annotations. `save_panel()` refuses a panel with Chinese text.
2. **Arial or Helvetica only**, everywhere (titles, axes, legends, heatmap labels, panel letters).
3. **Each panel: one title, the plot, and only the legend it needs.** No subtitle, no caption text inside the panel, no extra annotation lines. The title is **bold and black**.
4. **No panel letters on panels.** Panels are saved one by one (`save_panel()` in `templates/theme_pub.R` or `templates/pubfig.py`) at their final printed size; letters are added when the figure is assembled.
5. **5–9 panels per figure, ideally 6–7.** More results → another figure; fewer → merge with a related figure.
6. **Assembly is the reviewer's (Claude's) job, after every panel of the figure is final**: write `figures/FigureN.layout` (panels row by row, as many per row as fit their natural size) and run `Rscript .claude/skills/bioinformatics-analysis/templates/assemble_figure.R figures/FigureN.layout figures/FigureN` (the skill's copy in the project). It adds **A, B, C… in bold black Arial**, aligned: labels in a row share one baseline, the first label of every row shares one left edge, every label sits at its panel's top-left corner. Panels keep their printed size (text the same size in every panel); a row that is too wide scales the whole figure by one factor.
7. Size panels for the row they will sit in (full width 170–180 mm, minus about 4 mm per panel for its letter and 3 mm between panels), so the figure does not need shrinking.

Workflow: the analyst makes and checks the panels (`figures/panels/`), sends them with `request_review(kind="figure")`; the reviewer checks each panel against these rules and the results files, then assembles the figure and puts it into the manuscript under "Figure legends".

## Journal specifications compared (OA journals common in bioinformatics)

Call `journal_guide <journal>` for the full entry and its source. Status: ✔ read from the journal or publisher page on 2026-11-27; ◐ publisher-wide or partial; ○ not verified, so confirm before submission.

| Journal family | Width 1 col / 2 col | Font | Text size | Panel labels | Format | Resolution | Status |
|---|---|---|---|---|---|---|---|
| Frontiers (Immunol, Genet, Oncol, …) | 85 / 180 mm | not mandated (Arial for chemistry) | ≥ 8 pt | **(A)** bold caps in brackets | TIFF, JPEG (EPS on acceptance), RGB | 300 dpi | ✔ |
| PLOS ONE / Comp Biol | min 6.68 cm, max 19.05 cm (≤ 13.2 cm in the text column); max height 22.23 cm | **Arial, Times or Symbol only** | 8–12 pt | (A) or (a) | **TIFF (LZW) or EPS only**, RGB/grey, ≤ 10 MB | 300–600 dpi | ✔ |
| Nature Portfolio (Sci Rep, Commun Biol, Nat Commun) | 89 / 183 mm | Arial or Helvetica, editable, embedded | **5–7 pt** | **a, b** 8 pt bold lowercase | PDF/EPS vector preferred, RGB | ≥ 300 dpi (450 preferred) | ◐ |
| BMC (Bioinformatics, Genomics, Genome Med, J Transl Med, …) | 85 / 170 mm; max height 225 mm with legend | Arial/Helvetica recommended | 8–12 pt | consistent A/B or a/b | TIFF, EPS, PDF, PNG, JPEG | photos ≥ 300 dpi | ○ |
| Elsevier (CSBJ, J Autoimmun, …) | 90 / 140 (1.5) / 190 mm | sans-serif | 7 pt (≥ 6 pt for sub/superscripts) | per journal | EPS/PDF vector, TIFF images, RGB | 300 / 500 / 1000 dpi (halftone / combination / line) | ◐ |
| Cell Press (iScience, Cell Rep Med) | ≈ 85 / 174 mm | Arial or Helvetica | ~6–8 pt | **A, B** bold caps | PDF/TIFF | ≥ 300 dpi | ○ |
| Wiley (iMeta, CTM, MedComm, Allergy, …) | 80–180 mm (≥ 1800 px) | per journal | legible | per journal | line art PDF; images PNG/TIFF; ≤ 10 MB | 600 dpi line art / 300 dpi images | ◐ |
| OUP (NAR, NARGAB, BIB, Bioinformatics) | per journal | per journal | — | per journal | — | — | ○ |
| MDPI (IJMS, Cells, …) | — | — | — | (a), (b) | — | ≥ 1000 px or ≥ 300 dpi | ○ |
| **House style (default)** | 170–180 mm (full width) | Arial or Helvetica | 7–9 pt | **A, B** bold black 10 pt, added at assembly | PDF + PNG/TIFF | 600 dpi | — |

Without a chosen journal, build figures that satisfy most of these at once:
- **Arial**, axis text 7 pt and titles 8 pt (meets the ≥ 7 pt Elsevier minimum and stays inside the 5–7 pt Nature range);
- panel labels **bold 10 pt**;
- width **85 mm or 174–180 mm**;
- vector PDF plus a 600 dpi TIFF.

Switch to 8 pt minimum for Frontiers or PLOS and to lowercase panel labels for Nature when the journal is chosen.

## Design rules
- One message per panel; 5–9 panels per figure, ideally 6–7. The figure legend (in the manuscript) says what each panel shows — not text inside the panel.
- Axes:
  - label with the quantity and the unit in parentheses: "eGFR (mL/min/1.73 m²)";
  - no chart junk: no grey background, no 3D, no unnecessary gridlines.
- Show the data:
  - dots plus box or violin for n < 50 per group;
  - no bar charts of means without the points;
  - state n per group on the figure or in the legend.
- Statistics on the figure: name the test in the legend; show exact P or FDR, or stars defined in the legend (*FDR < 0.05, ** < 0.01, *** < 0.001).
- Colour:
  - colour-blind-safe palettes (Okabe–Ito for categories; viridis or cividis for continuous values; a diverging blue–white–red centred at zero for z-scores and logFC);
  - never red against green as the only contrast;
  - the same group keeps the same colour in every figure.
- Heatmaps: scale stated (row z-score); clustering method and distance stated; the colour bar labelled.
- Volcano: thresholds drawn as dashed lines; top genes labelled with ggrepel; up/down counts given.
- Kaplan–Meier: number at risk under the plot, HR (95% CI) and log-rank P.
- ROC: diagonal reference line, AUC with 95% CI in the legend, held-out data only.
- Forest: one row per cohort with n, the estimate and its CI; the pooled diamond; I².
- Micrographs and blots: scale bars; uncropped originals kept for supplementary material; brightness and contrast applied equally to the whole image.
- Text in figures stays editable. Use font type 42 (TrueType) in PDF and do not outline it unless the journal asks.

## Figure checklist (attach it to `request_review` with kind `figure`)
- [ ] Width matches the target journal's column, and fonts are at least the journal's minimum at that size.
- [ ] English only; Arial or Helvetica everywhere, including legends, axes and heatmap labels.
- [ ] Each panel: one bold black title, no subtitle, no letter of its own, only the legend it needs.
- [ ] 5–9 panels (ideally 6–7), assembled with assemble_figure.R: A, B, C… bold black, aligned by row and by left edge, cited in the text in order.
- [ ] Every axis is labelled with its unit; n per group is shown or stated.
- [ ] The test and the multiple-testing method are named in the legend; stars are defined.
- [ ] Colour-blind-safe palette; consistent group colours across figures.
- [ ] The values match `results/` tables, and the replicator re-plotted them from the table.
- [ ] Exported as vector PDF plus TIFF/PNG at ≥ 300 dpi (600 for line art), RGB, within the size limit.
- [ ] The legend begins with a title sentence, then describes each panel.
