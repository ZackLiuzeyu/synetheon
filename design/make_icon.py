"""App icon for multiagents: three agents around a person, talking.

    python3 design/make_icon.py            # writes design/icon_1024.png (+ the flat variant)
Drawn at 2x and downsampled for clean edges. macOS layout: an 824 px rounded
square centred on a 1024 canvas, with a soft drop shadow (Apple's icon grid).
"""
import math
from pathlib import Path
from PIL import Image, ImageDraw, ImageFilter

S = 2                      # supersampling
W = 1024 * S
OUT = Path(__file__).parent


def lerp(a, b, t):
    return tuple(int(a[i] + (b[i] - a[i]) * t) for i in range(len(a)))


def gradient(size, inner, outer, center=(0.32, 0.12), reach=0.95):
    """Smooth radial gradient: light from `center` (fractions of the size) falling off to `outer`."""
    w, h = size
    cx, cy = center[0] * w, center[1] * h
    far = math.hypot(w, h) * reach
    g = Image.new("RGBA", size)
    px = g.load()
    for y in range(h):
        for x in range(w):
            t = min(1.0, math.hypot(x - cx, y - cy) / far)
            px[x, y] = lerp(inner, outer, t ** 0.85)
    return g


def layer_draw(canvas, fn, blur=0):
    """Draw with `fn(ImageDraw)` on a transparent layer and blend it in (ImageDraw alone replaces alpha)."""
    layer = Image.new("RGBA", canvas.size, (0, 0, 0, 0))
    fn(ImageDraw.Draw(layer))
    if blur:
        layer = layer.filter(ImageFilter.GaussianBlur(blur))
    canvas.alpha_composite(layer)


def glow(canvas, center, radius, color, strength=0.55):
    layer = Image.new("RGBA", canvas.size, (0, 0, 0, 0))
    d = ImageDraw.Draw(layer)
    cx, cy = center
    d.ellipse([cx - radius, cy - radius, cx + radius, cy + radius], fill=color[:3] + (int(255 * strength),))
    layer = layer.filter(ImageFilter.GaussianBlur(radius * 0.55))
    canvas.alpha_composite(layer)


def draw_mark(size, inset_ratio):
    """The tile with the mark; inset_ratio = tile size / canvas size."""
    img = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    tile = int(size * inset_ratio)
    off = (size - tile) // 2
    radius = int(tile * 0.225)

    # Background tile: deep indigo with a lighter top-left
    bg = gradient((tile, tile), (74, 96, 222, 255), (11, 14, 44, 255))

    c = tile / 2
    r_orbit = tile * 0.285
    angles = [-90, 30, 150]  # top, bottom-right, bottom-left
    colors = [(255, 138, 92), (46, 204, 176), (139, 150, 255)]
    nodes = [(c + r_orbit * math.cos(math.radians(a)), c + r_orbit * math.sin(math.radians(a)) + tile * 0.02) for a in angles]
    hub = (c, c + tile * 0.02)

    # Links: the triangle (agents talking to each other) and spokes to the person
    links = Image.new("RGBA", (tile, tile), (0, 0, 0, 0))
    ld = ImageDraw.Draw(links)
    lw = int(tile * 0.018)
    for i in range(3):
        a, b = nodes[i], nodes[(i + 1) % 3]
        ld.line([a, b], fill=(255, 255, 255, 120), width=lw)
    for n in nodes:
        ld.line([n, hub], fill=(255, 255, 255, 70), width=int(lw * 0.8))
    bg.alpha_composite(links)

    # Messages travelling along the triangle, in the sender's colour
    def messages(md):
        for i, t in enumerate([0.45, 0.55, 0.5]):
            a, b = nodes[i], nodes[(i + 1) % 3]
            x, y = a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t
            rr = tile * 0.021
            md.ellipse([x - rr, y - rr, x + rr, y + rr], fill=lerp(colors[i], (255, 255, 255), 0.2) + (255,))
    layer_draw(bg, messages)

    # Agents: glowing coloured nodes with a light rim
    node_r = tile * 0.088
    for n, col in zip(nodes, colors):
        glow(bg, n, node_r * 1.9, col, 0.5)
    def bodies(d):
        for (x, y), col in zip(nodes, colors):
            d.ellipse([x - node_r, y - node_r, x + node_r, y + node_r], fill=col + (255,))
    layer_draw(bg, bodies)
    # A soft sheen on the upper left of each node
    def sheens(d):
        for (x, y), col in zip(nodes, colors):
            d.ellipse([x - node_r * 0.62, y - node_r * 0.78, x + node_r * 0.18, y - node_r * 0.12], fill=(255, 255, 255, 120))
    layer_draw(bg, sheens, blur=node_r * 0.12)

    # The person in the middle: a white hub with a ring
    hr = tile * 0.062
    glow(bg, hub, hr * 2.2, (200, 215, 255), 0.45)
    ring = tile * 0.012
    def person(d):
        g = ring * 2.4
        d.ellipse([hub[0] - hr - g, hub[1] - hr - g, hub[0] + hr + g, hub[1] + hr + g], outline=(255, 255, 255, 150), width=int(ring))
        d.ellipse([hub[0] - hr, hub[1] - hr, hub[0] + hr, hub[1] + hr], fill=(255, 255, 255, 255))
    layer_draw(bg, person)

    # Rounded-square mask
    mask = Image.new("L", (tile, tile), 0)
    ImageDraw.Draw(mask).rounded_rectangle([0, 0, tile - 1, tile - 1], radius=radius, fill=255)
    tile_img = Image.new("RGBA", (tile, tile), (0, 0, 0, 0))
    tile_img.paste(bg, (0, 0), mask)

    if inset_ratio < 1:
        # Drop shadow under the tile (macOS)
        shadow = Image.new("RGBA", (size, size), (0, 0, 0, 0))
        ImageDraw.Draw(shadow).rounded_rectangle([off, off + size * 0.012, off + tile, off + tile + size * 0.012], radius=radius, fill=(0, 0, 0, 110))
        img.alpha_composite(shadow.filter(ImageFilter.GaussianBlur(size * 0.014)))
    img.alpha_composite(tile_img, (off, off))
    return img


if __name__ == "__main__":
    mac = draw_mark(W, 824 / 1024).resize((1024, 1024), Image.LANCZOS)
    mac.save(OUT / "icon_macos_1024.png")
    # Full-bleed square for iOS / Android / web (they apply their own mask)
    flat = draw_mark(W, 1.0).resize((1024, 1024), Image.LANCZOS)
    flat.save(OUT / "icon_rounded_1024.png")   # the tile alone, transparent corners (in-app logo, Android)
    bgfill = Image.new("RGBA", (1024, 1024), (24, 30, 80, 255))
    bgfill.alpha_composite(flat)
    bgfill.convert("RGB").save(OUT / "icon_square_1024.png")
    print("wrote", OUT / "icon_macos_1024.png", OUT / "icon_square_1024.png")
