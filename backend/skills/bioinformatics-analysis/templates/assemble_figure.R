# Assemble a multi-panel figure from separately saved panels (references/figures.md).
# The reviewer (Claude) does this once every panel of the figure is final.
#
#   Rscript assemble_figure.R figures/Figure1.layout figures/Figure1
#
# The layout file lists the panels row by row, top to bottom, left to right:
#
#   width_mm: 180          # final printed width (journal column); default 180
#   gap_mm: 3              # space between panels and between rows; default 3
#   label_pt: 10           # panel label size; default 10
#   panels/km_os.png panels/forest_cox.png
#   panels/volcano.png panels/heatmap.png panels/gsea.png
#   panels/roc.png panels/calibration.png
#
# Panels are placed at their printed size (save_panel() saves them at final size in mm, 600 dpi),
# so text is the same size in every panel. Each row holds as many panels as fit; a row's spare
# width is shared out between its panels. If a row is wider than the figure, the whole figure is
# scaled down by one factor (never panel by panel) and a note says by how much. Labels A, B, C… are
# added here, in reading order, in bold black Arial: every label sits at the top-left corner of
# its panel, labels in one row share the same baseline and the first labels of all rows share
# the same left edge. Panels must not carry their own letters or subtitles (save_panel() in
# theme_pub.R checks this). A figure has 5–9 panels, ideally 6–7.
#
# Writes <out>.pdf (Arial text, panels embedded), <out>.png and <out>.tiff (600 dpi, LZW).

suppressPackageStartupMessages({
  library(grid)
  library(magick)
})

args <- commandArgs(trailingOnly = TRUE)
if (length(args) < 2) stop("usage: Rscript assemble_figure.R <layout file> <output path without extension>")
layout_file <- args[1]
out <- args[2]

lines <- trimws(sub("#.*$", "", readLines(layout_file, warn = FALSE)))
lines <- lines[nzchar(lines)]
opt <- list(width_mm = 180, gap_mm = 3, label_pt = 10)
rows <- list()
for (l in lines) {
  m <- regmatches(l, regexec("^([a-z_]+):\\s*([0-9.]+)$", l))[[1]]
  if (length(m) == 3) { opt[[m[2]]] <- as.numeric(m[3]); next }
  rows[[length(rows) + 1]] <- strsplit(l, "\\s+")[[1]]
}
if (!length(rows)) stop("the layout lists no panels")
base <- dirname(layout_file)
resolve <- function(p) if (file.exists(p)) p else file.path(base, p)
files <- lapply(rows, function(r) vapply(r, resolve, ""))
missing <- unlist(files)[!file.exists(unlist(files))]
if (length(missing)) stop("panel file(s) not found: ", paste(missing, collapse = ", "))

n <- length(unlist(files))
if (n < 5 || n > 9) stop(sprintf("a figure has 5–9 panels (ideally 6–7); this layout has %d — move panels to another figure or split it", n))
if (!n %in% c(6, 7)) message(sprintf("note: %d panels; 6–7 per figure reads best", n))

# Arial if the system has it (macOS, Windows, most Linux with msttcorefonts), else Helvetica
family <- if (requireNamespace("systemfonts", quietly = TRUE) && nrow(systemfonts::match_fonts("Arial")) > 0 &&
  grepl("arial", basename(systemfonts::match_fonts("Arial")$path[1]), ignore.case = TRUE)) "Arial" else "Helvetica"

images <- lapply(files, function(r) lapply(r, function(f) image_read(f)[1]))
# Printed size of each panel from its pixel size and resolution (save_panel writes 600 dpi).
# PNG keeps the resolution in its pHYs chunk (pixels per metre); other formats: magick's density.
dpi_of <- function(path, im) {
  if (grepl("\\.png$", path, ignore.case = TRUE)) {
    raw <- readBin(path, "raw", n = 4096)
    at <- grepRaw(charToRaw("pHYs"), raw)
    if (length(at) && at + 12 <= length(raw)) {
      ppm <- sum(as.integer(raw[at + 4:7]) * 256^(3:0))
      if (as.integer(raw[at + 12]) == 1 && ppm > 0) return(ppm * 0.0254)
    }
  }
  d <- suppressWarnings(as.numeric(strsplit(as.character(image_info(im)$density), "x")[[1]][1]))
  if (is.na(d) || d < 50) { message("note: no resolution in ", path, "; assuming 600 dpi"); 600 } else d
}
size_mm <- lapply(seq_along(images), function(r) lapply(seq_along(images[[r]]), function(j) {
  im <- images[[r]][[j]]; i <- image_info(im); d <- dpi_of(files[[r]][[j]], im)
  c(w = i$width / d * 25.4, h = i$height / d * 25.4)
}))

W <- opt$width_mm
gap <- opt$gap_mm
label_mm <- opt$label_pt * 0.3528 * 1.25   # room left of each panel for its letter
row_need <- vapply(seq_along(rows), function(i) {
  sum(vapply(size_mm[[i]], `[[`, 0, "w")) + length(rows[[i]]) * label_mm + (length(rows[[i]]) - 1) * gap
}, 0)
# One factor for the whole figure, so every panel keeps the same text size
k <- min(1, W / max(row_need))
if (k < 0.999) message(sprintf("note: the widest row needs %.0f mm of %.0f mm; the whole figure is scaled to %.0f%% — text shrinks accordingly, so consider fewer panels in that row or narrower panels",
                               max(row_need), W, 100 * k))
size_mm <- lapply(size_mm, function(r) lapply(r, function(s) s * k))
row_h <- vapply(size_mm, function(r) max(vapply(r, `[[`, 0, "h")), 0)
H <- sum(row_h) + (length(rows) - 1) * gap

draw <- function() {
  grid.newpage()
  grid.rect(gp = gpar(fill = "white", col = NA))
  pushViewport(viewport(xscale = c(0, W), yscale = c(0, H)))  # millimetres; `top` below is measured from the top edge
  letter <- 0
  top <- 0
  for (i in seq_along(rows)) {
    y <- H - top
    x <- 0
    nj <- length(rows[[i]])
    used <- sum(vapply(size_mm[[i]], `[[`, 0, "w")) + nj * label_mm + (nj - 1) * gap
    spread <- if (nj > 1) (W - used) / (nj - 1) else 0   # spare width shared between the panels
    for (j in seq_along(rows[[i]])) {
      w <- size_mm[[i]][[j]][["w"]]
      h <- size_mm[[i]][[j]][["h"]]
      letter <- letter + 1
      # Letter at the panel's top-left corner, the same baseline for the whole row
      grid.text(LETTERS[letter], x = unit(x, "native"), y = unit(y, "native"), just = c("left", "top"),
                gp = gpar(fontfamily = family, fontface = "bold", fontsize = opt$label_pt, col = "black"))
      grid.raster(as.raster(images[[i]][[j]]), x = unit(x + label_mm, "native"), y = unit(y, "native"),
                  width = unit(w, "native"), height = unit(h, "native"), just = c("left", "top"), interpolate = TRUE)
      x <- x + label_mm + w + gap + spread
    }
    top <- top + row_h[i] + gap
  }
  popViewport()
}

dir.create(dirname(out), showWarnings = FALSE, recursive = TRUE)
in2mm <- 25.4
grDevices::cairo_pdf(paste0(out, ".pdf"), width = W / in2mm, height = H / in2mm, family = family)
draw(); invisible(dev.off())
ragg::agg_png(paste0(out, ".png"), width = W, height = H, units = "mm", res = 600, background = "white")
draw(); invisible(dev.off())
ragg::agg_tiff(paste0(out, ".tiff"), width = W, height = H, units = "mm", res = 600, background = "white", compression = "lzw")
draw(); invisible(dev.off())
message(sprintf("assembled %d panels in %d rows: %s.pdf/.png/.tiff, %.0f x %.0f mm, 600 dpi, labels %s",
                n, length(rows), out, W, H, family))
