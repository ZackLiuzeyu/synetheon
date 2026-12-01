#!/usr/bin/env python3
"""Synetheon · 智谕 app icon: an armillary seal in antique gold on ink-blue silk.

Three gold stars joined in a triangle (different AIs, one team) round a central diamond, inside a
double gold ring with 24 ticks and four cardinal diamonds. Rendered at 4x and downsampled.

    python3 scripts/make_icon.py          # writes the macOS iconset, Windows .ico and assets/logo.png
"""
import math
import os
import random

from PIL import Image, ImageDraw, ImageFilter

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "app")
S = 4096  # working size
K = S / 1024  # scale from the 1024 design grid


def lerp(a, b, t):
    return tuple(int(a[i] + (b[i] - a[i]) * t) for i in range(len(a)))


def vgrad(size, top, bottom):
    w, h = size
    g = Image.new("RGBA", size)
    d = ImageDraw.Draw(g)
    for y in range(h):
        d.line([(0, y), (w, y)], fill=lerp(top, bottom, y / max(1, h - 1)))
    return g


def gold_fill(size):
    """A diagonal antique-gold gradient: pale highlight to deep old gold."""
    w, h = size
    g = Image.new("RGBA", size)
    d = ImageDraw.Draw(g)
    hi, mid, lo = (240, 222, 178, 255), (201, 169, 110, 255), (150, 116, 60, 255)
    for i in range(w + h):
        t = i / (w + h)
        c = lerp(hi, mid, t / 0.45) if t < 0.45 else lerp(mid, lo, (t - 0.45) / 0.55)
        d.line([(i, 0), (i - h, h)], fill=c, width=2)
    return g


def squircle_mask(size, inset, radius):
    m = Image.new("L", (size, size), 0)
    ImageDraw.Draw(m).rounded_rectangle([inset, inset, size - inset, size - inset], radius=radius, fill=255)
    return m


def diamond(d, cx, cy, r, fill):
    d.polygon([(cx, cy - r), (cx + r, cy), (cx, cy + r), (cx - r, cy)], fill=fill)


def render():
    img = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    inset, radius = 100 * K, 186 * K  # Apple's grid: 824 px body, ~22% corner
    body = squircle_mask(S, inset, radius)

    # Ink-blue silk: gradient, a soft light from above, fine grain
    bg = vgrad((S, S), (30, 52, 84, 255), (12, 22, 38, 255))
    glow = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    ImageDraw.Draw(glow).ellipse([S * 0.18, -S * 0.25, S * 0.82, S * 0.45], fill=(70, 105, 150, 120))
    bg = Image.alpha_composite(bg, glow.filter(ImageFilter.GaussianBlur(220 * K)))
    rnd = random.Random(7)
    grain = Image.new("L", (S // 4, S // 4))
    grain.putdata([rnd.randint(0, 255) for _ in range((S // 4) ** 2)])
    grain = grain.resize((S, S), Image.BILINEAR).point(lambda v: int(v * 0.06))
    bg = Image.composite(Image.new("RGBA", (S, S), (255, 255, 255, 255)), bg, grain)
    img.paste(bg, (0, 0), body)

    # Everything gold is drawn as a mask, then filled with the gold gradient
    gold_mask = Image.new("L", (S, S), 0)
    g = ImageDraw.Draw(gold_mask)
    c = S / 2

    def ring(r, w):
        g.ellipse([c - r, c - r, c + r, c + r], outline=255, width=int(w))

    # A hairline frame just inside the body
    g.rounded_rectangle([inset + 26 * K, inset + 26 * K, S - inset - 26 * K, S - inset - 26 * K], radius=radius - 26 * K, outline=110, width=int(2.2 * K))

    ring(312 * K, 7 * K)
    ring(288 * K, 2.4 * K)
    # 24 ticks between the rings, longer at the quarters
    for i in range(24):
        a = i * math.tau / 24
        if i % 6 == 0:
            continue
        r1, r2 = 292 * K, (306 if i % 2 == 0 else 300) * K
        g.line([(c + r1 * math.sin(a), c - r1 * math.cos(a)), (c + r2 * math.sin(a), c - r2 * math.cos(a))], fill=235, width=int(3.4 * K))
    # Cardinal diamonds on the outer ring
    for i in range(4):
        a = i * math.tau / 4
        diamond(g, c + 312 * K * math.sin(a), c - 312 * K * math.cos(a), 20 * K, 255)

    # The constellation: three stars in a triangle, the central diamond
    pts = [(c + 168 * K * math.sin(a), c - 168 * K * math.cos(a) + 12 * K) for a in (0, math.tau / 3, 2 * math.tau / 3)]
    for i in range(3):
        g.line([pts[i], pts[(i + 1) % 3]], fill=190, width=int(5 * K))
        g.line([pts[i], (c, c + 12 * K)], fill=110, width=int(2.6 * K))
    diamond(g, c, c + 12 * K, 34 * K, 255)

    # Star glows under the stars
    halo = Image.new("L", (S, S), 0)
    hd = ImageDraw.Draw(halo)
    for x, y in pts:
        hd.ellipse([x - 70 * K, y - 70 * K, x + 70 * K, y + 70 * K], fill=120)
    halo = halo.filter(ImageFilter.GaussianBlur(40 * K))
    img = Image.composite(Image.new("RGBA", (S, S), (232, 205, 150, 255)), img, Image.composite(halo, Image.new("L", (S, S), 0), body))

    for x, y in pts:
        g.ellipse([x - 30 * K, y - 30 * K, x + 30 * K, y + 30 * K], fill=255)

    gold = gold_fill((S, S))
    img = Image.composite(gold, img, Image.composite(gold_mask, Image.new("L", (S, S), 0), body))

    # Star cores: a small bright point
    d = ImageDraw.Draw(img)
    for x, y in pts:
        d.ellipse([x - 9 * K, y - 9 * K, x + 9 * K, y + 9 * K], fill=(255, 247, 226, 255))

    # A soft shadow under the body (macOS icons sit on one)
    shadow = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    sm = squircle_mask(S, inset, radius).filter(ImageFilter.GaussianBlur(28 * K))
    shadow.putalpha(sm.point(lambda v: int(v * 0.45)))
    out = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    out.paste(shadow, (0, int(14 * K)), shadow)
    out = Image.alpha_composite(out, img)
    return out


def main():
    big = render()
    icon = big.resize((1024, 1024), Image.LANCZOS)
    mac = os.path.join(ROOT, "macos", "Runner", "Assets.xcassets", "AppIcon.appiconset")
    for n in (16, 32, 64, 128, 256, 512, 1024):
        icon.resize((n, n), Image.LANCZOS).save(os.path.join(mac, f"app_icon_{n}.png"))
    icon.resize((256, 256), Image.LANCZOS).save(os.path.join(ROOT, "assets", "logo.png"))
    icon.save(os.path.join(ROOT, "windows", "runner", "resources", "app_icon.ico"), sizes=[(16, 16), (24, 24), (32, 32), (48, 48), (64, 64), (128, 128), (256, 256)])
    icon.save("/private/tmp/claude-502/icon_preview.png")
    print("icon written")


if __name__ == "__main__":
    main()
