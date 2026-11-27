# Standards per analysis type

## 1. Data acquisition and QC
- **GEO**:
  - Download with `GEOquery` (R) or `GEOparse` (Python).
  - Use the series matrix for arrays and raw counts for RNA-seq where they are deposited (supplementary files).
  - Record the GPL annotation and its version.
- **Group labels** come from the characteristics fields. Write the mapping table to `data/processed/samples.tsv`, with one row per sample and columns for ID, group, tissue, batch, platform and covariates.
- **Microarray**:
  - log2 if not already logged (check the value range).
  - Quantile normalisation within a series.
  - For probe-to-gene mapping, keep the probe with the highest mean or use the median, and say which.
- **RNA-seq**:
  - Use counts, not TPM/FPKM, for differential expression.
  - Filter low counts with `filterByExpr`.
  - TMM normalisation (edgeR) or DESeq2 size factors.
- **Batch**:
  - Never merge series by simple concatenation.
  - Prefer analysing within each series and meta-analysing across them.
  - If merging is unavoidable: ComBat/ComBat-seq with the group as a protected covariate, and only when batch is not confounded with group (cross-tabulate them first).
- **QC report**: PCA coloured by group and by batch, sample–sample correlation heatmap, library sizes, and outliers with the rule used to remove them.

## 2. Differential expression
- Arrays: limma.
- RNA-seq: limma-voom, edgeR (QL) or DESeq2.
- Paired designs: use the pair as a blocking factor (or `duplicateCorrelation`).
- Report:
  - logFC, average expression, P, BH-FDR;
  - the threshold (for example FDR < 0.05 and |log2FC| > 0.5), stated once in Methods;
  - the number of up- and down-regulated genes.
- Volcano plots: label the top genes with ggrepel and show both thresholds.

## 3. Enrichment
- **Over-representation**:
  - The universe is the set of genes tested, not the whole genome.
  - Report the gene set database and version (MSigDB vX, GO date, KEGG/Reactome release).
- **GSEA** (fgsea/clusterProfiler): rank by the t statistic or the signed −log10 P; set minSize/maxSize; report NES and FDR.
- **Single-sample scores** (GSVA, ssGSEA, singscore): state the method and the gene set. Avoid re-using the same genes as both the score and the outcome.
- Do not present redundant GO terms as independent findings; use simplify or semantic clustering.

## 4. WGCNA and co-expression
- Use a signed network.
- Choose the soft-threshold power at scale-free R² ≥ 0.8 and report both the power and R².
- Minimum module size 30; merge cut height 0.25; report the number of modules.
- Module–trait correlations: FDR-correct them, and do not choose the trait after looking at the modules.
- Hub genes: report kME and GS thresholds. Hub status is a prioritisation, not evidence of a mechanism.

## 5. Deconvolution and composition
- Use a reference from the same tissue (single-cell atlas), for example with CIBERSORTx, MuSiC, BayesPrism or DWLS. Report the reference and how the signature was built.
- When a bulk signal could come from composition, adjust for it. Include the estimated proportions, or an identity score, as covariates, and report the results both before and after adjustment.

## 6. Single-cell
- QC thresholds (genes per cell, UMI, % mitochondrial) are set per dataset and reported.
- Doublets: scDblFinder or DoubletFinder. Integration: Harmony, scVI or RPCA; state which.
- Annotate cell types with markers and a reference (Azimuth/CellTypist), and show a marker dot plot.
- **Disease versus control comparisons use pseudobulk per donor** (edgeR/DESeq2/limma), never cell-level tests. Cells are not independent replicates.
- Trajectory (Slingshot/Monocle3/diffusion pseudotime): give the root choice and its rationale; pseudotime is not time.
- Cell–cell communication (CellChat/LIANA): hypothesis-generating only.

## 7. Machine-learning biomarkers
- Split before any feature selection. Use nested CV, or a held-out cohort from another study.
- Fit every preprocessing step (scaling, imputation, feature selection) inside the training folds.
- Report:
  - AUC with 95% CI (DeLong or bootstrap) on held-out data;
  - calibration (calibration plot, Brier score);
  - the confusion matrix at a pre-specified threshold;
  - comparison with a simple baseline (logistic regression on known markers).
- Many algorithms: comparing 100+ model combinations and reporting the best one overfits. Pre-specify the algorithms, or validate the winner in a fully independent cohort.
- Follow TRIPOD+AI for prediction models.

## 8. Survival
- Cox model: report the HR with 95% CI. Check proportional hazards (Schoenfeld residuals).
- Cut-points: use pre-specified ones, or continuous scores. A cut-point optimised by maxstat must be validated elsewhere.
- Kaplan–Meier plots: show the number at risk and the log-rank P.
- Report the number of events, not only the number of patients.

## 9. Mendelian randomization
- **Instruments**:
  - P < 5×10⁻⁸;
  - clumped at r² < 0.001 within 10 Mb (cis-eQTL: r² < 0.1 is acceptable, but say so);
  - F-statistic > 10.
- **Harmonisation**: palindromic SNPs handled; the ancestry of exposure and outcome matched; sample overlap considered.
- **Methods**:
  - IVW as the main method (Wald ratio for a single SNP);
  - with ≥ 3 instruments, add MR-Egger (pleiotropy intercept), weighted median and weighted mode;
  - Cochran's Q, Steiger directionality, leave-one-out;
  - colocalisation (coloc, with PP.H4 reported) for gene-level claims.
- Report following STROBE-MR. MR provides causal support under its assumptions, not proof.

## 10. Meta-analysis across cohorts
- Use random effects by default (REML), with Hartung–Knapp when there are few studies.
- Report I², τ² and a prediction interval.
- Pool Fisher-z-transformed correlations.
- With fewer than 5 cohorts, call the pooled P descriptive.
- Show a forest plot with each cohort's n.

## Reporting sentence patterns (house style)
- "Differential expression was assessed with limma (v3.xx) using empirical Bayes moderation; P values were adjusted using the Benjamini–Hochberg method."
- "Correlations were assessed using Spearman's rank correlation coefficient (ρ)."
- "Partial correlations were adjusted for age."
- Always put spaces around operators: FDR < 0.05, |log2FC| > 0.5, n = 32.
