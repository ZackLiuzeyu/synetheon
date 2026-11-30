"""Publication figures with matplotlib at journal sizes (references/figures.md).

One panel of a multi-panel figure (the default workflow):
    from pubfig import use_journal, panel, save_panel
    fig, ax = panel(width_mm=80, height_mm=60)
    ax.plot(...); ax.set_title("Overall survival by sex")    # one bold English title, no subtitle
    save_panel(fig, "figures/panels/fig1_km")                 # .pdf + 600 dpi .png for assemble_figure.R
Panels carry no letters: the reviewer adds A, B, … when assembling the figure (assemble_figure.R).

A single-figure plot outside that workflow:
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


def panel(width_mm=80, height_mm=60, **subplot_kw):
    """One panel at its final printed size."""
    fig, ax = plt.subplots(figsize=(width_mm * MM, height_mm * MM), constrained_layout=True, **subplot_kw)
    return fig, ax


_CJK = __import__("re").compile("[\u3000-\u303f\u3400-\u9fff\uff00-\uffef]")


def save_panel(fig, path, dpi=600):
    """Save one panel after checking the panel rules: English only, one bold black title, no
    subtitle (suptitle) and no panel letter. Writes .pdf (editable text) and a 600 dpi .png."""
    problems = []
    axes = fig.get_axes()
    if fig._suptitle is not None and fig._suptitle.get_text():
        problems.append("it has a figure suptitle (use one axes title only)")
    titles = [ax.get_title() for ax in axes if ax.get_title()]
    if not titles:
        problems.append("it has no title (ax.set_title(...))")
    texts = [t.get_text() for t in fig.findobj(mpl.text.Text) if t.get_text()]
    if any(len(t.strip()) == 1 and t.strip().isalpha() and t.strip().isupper() for t in texts if t not in titles):
        problems.append("it seems to carry a panel letter (letters are added by assemble_figure.R)")
    cjk = [t for t in texts if _CJK.search(t)]
    if cjk:
        problems.append("it contains non-English text: " + " | ".join(cjk[:5]))
    if problems:
        raise ValueError(f"panel {path} is not ready: " + "; ".join(problems))
    for ax in axes:
        if ax.get_title():
            ax.title.set_fontweight("bold")
            ax.title.set_color("black")
            ax.set_title(ax.get_title(), loc="left", fontweight="bold", color="black")
    p = Path(path)
    p.parent.mkdir(parents=True, exist_ok=True)
    fig.savefig(p.with_suffix(".pdf"))
    fig.savefig(p.with_suffix(".png"), dpi=dpi, facecolor="white")
    print(f"panel {p.with_suffix('.pdf')} / .png at {dpi} dpi")


def save_pub(fig, path, dpi=600):
    p = Path(path)
    p.parent.mkdir(parents=True, exist_ok=True)
    fig.savefig(p.with_suffix(".pdf"))
    fig.savefig(p.with_suffix(".tiff"), dpi=dpi, pil_kwargs={"compression": "tiff_lzw"}, facecolor="white")
    print(f"saved {p.with_suffix('.pdf')} / .tiff at {dpi} dpi")


use_journal("house")
