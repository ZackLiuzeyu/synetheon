"""Publication figures with matplotlib at journal sizes (references/figures.md).

    from pubfig import use_journal, figure, panel_labels, save_pub, OKABE_ITO
    use_journal("frontiers")          # house, frontiers, plos, nature, bmc, elsevier, cell
    fig, axes = figure("double", height_mm=70, ncols=3)
    ...
    panel_labels(axes)
    save_pub(fig, "figures/fig2")     # figures/fig2.pdf (editable text) + fig2.tiff (600 dpi, LZW)
"""
from pathlib import Path

import matplotlib as mpl
import matplotlib.pyplot as plt

MM = 1 / 25.4
JOURNALS = {
    #           single, double (mm), base pt, min pt, label style
    "house": (85, 147, 8, 7, "upper"),
    "frontiers": (85, 180, 9, 8, "paren"),
    "plos": (132, 190, 9, 8, "upper"),
    "nature": (89, 183, 7, 5, "lower"),
    "bmc": (85, 170, 8, 8, "upper"),
    "elsevier": (90, 190, 7, 6, "upper"),
    "cell": (85, 174, 7, 6, "upper"),
}
OKABE_ITO = ["#E69F00", "#56B4E9", "#009E73", "#F0E442", "#0072B2", "#D55E00", "#CC79A7", "#000000"]
_current = JOURNALS["house"]


def use_journal(name: str):
    global _current
    if name not in JOURNALS:
        raise ValueError(f"unknown journal family {name!r}: {', '.join(JOURNALS)}")
    _current = JOURNALS[name]
    single, double, base, small, _ = _current
    mpl.rcParams.update({
        "font.family": "sans-serif",
        "font.sans-serif": ["Arial", "Helvetica", "Liberation Sans", "DejaVu Sans"],
        "font.size": base,
        "axes.titlesize": base,
        "axes.labelsize": base,
        "xtick.labelsize": max(small, base - 1),
        "ytick.labelsize": max(small, base - 1),
        "legend.fontsize": max(small, base - 1),
        "axes.linewidth": 0.6,
        "xtick.major.width": 0.6,
        "ytick.major.width": 0.6,
        "axes.spines.top": False,
        "axes.spines.right": False,
        "axes.prop_cycle": mpl.cycler(color=OKABE_ITO),
        "pdf.fonttype": 42,  # editable TrueType text
        "ps.fonttype": 42,
        "svg.fonttype": "none",
        "savefig.bbox": "tight",
        "savefig.pad_inches": 0.02,
    })


def figure(width="single", height_mm=70, **subplot_kw):
    single, double, *_ = _current
    w = single if width == "single" else double
    return plt.subplots(figsize=(w * MM, height_mm * MM), constrained_layout=True, **subplot_kw)


def panel_labels(axes, start=0):
    style = _current[4]
    base = _current[2]
    axes = axes.ravel() if hasattr(axes, "ravel") else axes
    for i, ax in enumerate(axes, start):
        letter = chr(ord("A") + i)
        text = {"lower": letter.lower(), "paren": f"({letter})"}.get(style, letter)
        ax.text(-0.12, 1.06, text, transform=ax.transAxes, fontsize=base + 2, fontweight="bold", va="bottom", ha="left")


def save_pub(fig, path, dpi=600):
    p = Path(path)
    p.parent.mkdir(parents=True, exist_ok=True)
    fig.savefig(p.with_suffix(".pdf"))
    fig.savefig(p.with_suffix(".tiff"), dpi=dpi, pil_kwargs={"compression": "tiff_lzw"}, facecolor="white")
    print(f"saved {p.with_suffix('.pdf')} / .tiff at {dpi} dpi")


use_journal("house")
