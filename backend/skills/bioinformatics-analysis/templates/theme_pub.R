# Publication figures with ggplot2 at journal sizes (references/figures.md).
#   source("theme_pub.R")
#   use_journal("frontiers")            # or "plos", "nature", "bmc", "elsevier", "cell", "house"
#   p <- ggplot(df, aes(group, score)) + geom_boxplot(outlier.shape = NA) + geom_jitter(width = .15, size = .8) + theme_pub()
#   save_pub(p, "figures/fig2a", width = "single", height_mm = 60)
# Writes figures/fig2a.pdf (vector, editable Arial text) and figures/fig2a.tiff (600 dpi, LZW).

suppressPackageStartupMessages(library(ggplot2))

JOURNALS <- list(
  #             single, double (mm), base text pt, min pt, panel label style
  house    = list(single = 85, double = 147, base = 8, small = 7, label = "upper"),
  frontiers = list(single = 85, double = 180, base = 9, small = 8, label = "paren"),   # (A) bold
  plos     = list(single = 132, double = 190, base = 9, small = 8, label = "upper"),   # Arial/Times only, 8–12 pt
  nature   = list(single = 89, double = 183, base = 7, small = 5, label = "lower"),    # 5–7 pt, a b 8 pt bold
  bmc      = list(single = 85, double = 170, base = 8, small = 8, label = "upper"),
  elsevier = list(single = 90, double = 190, base = 7, small = 6, label = "upper"),
  cell     = list(single = 85, double = 174, base = 7, small = 6, label = "upper")
)
.pub <- new.env()
.pub$j <- JOURNALS$house

use_journal <- function(name) {
  if (!name %in% names(JOURNALS)) stop("unknown journal family: ", name, " (", paste(names(JOURNALS), collapse = ", "), ")")
  .pub$j <- JOURNALS[[name]]
  invisible(.pub$j)
}

# Arial everywhere; falls back to Helvetica/sans if Arial is not registered.
.pub_family <- function() {
  fams <- tryCatch(names(grDevices::pdfFonts()), error = function(e) character())
  if ("Arial" %in% fams || (requireNamespace("systemfonts", quietly = TRUE) && nrow(systemfonts::match_fonts("Arial")) > 0)) "Arial" else "Helvetica"
}

theme_pub <- function(base = .pub$j$base, family = .pub_family()) {
  small <- max(.pub$j$small, base - 1)
  theme_classic(base_size = base, base_family = family) %+replace%
    theme(
      axis.text = element_text(size = small, colour = "black"),
      axis.title = element_text(size = base, colour = "black"),
      axis.line = element_line(linewidth = 0.3, colour = "black"),
      axis.ticks = element_line(linewidth = 0.3, colour = "black"),
      legend.text = element_text(size = small),
      legend.title = element_text(size = base),
      legend.key.size = unit(3, "mm"),
      strip.background = element_blank(),
      strip.text = element_text(size = base, face = "bold"),
      plot.title = element_text(size = base, face = "bold", hjust = 0),
      plot.tag = element_text(size = base + 2, face = "bold"),
      panel.grid = element_blank(),
      plot.margin = margin(2, 2, 2, 2, "mm")
    )
}

# Panel tags in the journal's convention, for patchwork: p1 + p2 + pub_tags()
pub_tags <- function() {
  if (!requireNamespace("patchwork", quietly = TRUE)) stop("install.packages('patchwork')")
  switch(.pub$j$label,
    lower = patchwork::plot_annotation(tag_levels = "a"),
    paren = patchwork::plot_annotation(tag_levels = "A", tag_prefix = "(", tag_suffix = ")"),
    patchwork::plot_annotation(tag_levels = "A")
  )
}

# Colour-blind-safe palettes
okabe_ito <- c("#E69F00", "#56B4E9", "#009E73", "#F0E442", "#0072B2", "#D55E00", "#CC79A7", "#000000")
scale_colour_pub <- function(...) scale_colour_manual(values = okabe_ito, ...)
scale_fill_pub <- function(...) scale_fill_manual(values = okabe_ito, ...)
scale_fill_diverging <- function(...) scale_fill_gradient2(low = "#2166AC", mid = "white", high = "#B2182B", midpoint = 0, ...)

save_pub <- function(plot, path, width = c("single", "double"), height_mm = 70, dpi = 600) {
  width <- match.arg(width)
  w <- .pub$j[[width]]
  dir.create(dirname(path), showWarnings = FALSE, recursive = TRUE)
  ggsave(paste0(path, ".pdf"), plot, width = w, height = height_mm, units = "mm", device = grDevices::cairo_pdf)
  ggsave(paste0(path, ".tiff"), plot, width = w, height = height_mm, units = "mm", dpi = dpi, compression = "lzw", bg = "white")
  message(sprintf("saved %s.pdf / .tiff at %d x %d mm, %d dpi", path, w, height_mm, dpi))
  invisible(path)
}
