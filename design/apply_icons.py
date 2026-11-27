"""Write the icon into every platform folder of the Flutter app.

    python3 design/make_icon.py && python3 design/apply_icons.py
"""
import json
from pathlib import Path
from PIL import Image

D = Path(__file__).parent
APP = D.parent / "app"
mac = Image.open(D / "icon_macos_1024.png").convert("RGBA")
square = Image.open(D / "icon_square_1024.png").convert("RGB")
rounded = Image.open(D / "icon_rounded_1024.png").convert("RGBA")


def save(img, size, path):
    path.parent.mkdir(parents=True, exist_ok=True)
    img.resize((size, size), Image.LANCZOS).save(path)
    print(f"  {path.relative_to(APP)} ({size})")


# macOS
for s in [16, 32, 64, 128, 256, 512, 1024]:
    save(mac, s, APP / f"macos/Runner/Assets.xcassets/AppIcon.appiconset/app_icon_{s}.png")

# iOS: sizes from the asset catalog (opaque square; iOS applies its own mask)
ios = APP / "ios/Runner/Assets.xcassets/AppIcon.appiconset"
for img in json.loads((ios / "Contents.json").read_text())["images"]:
    if "filename" in img:
        pt = float(img["size"].split("x")[0]); scale = int(img["scale"].rstrip("x"))
        save(square, round(pt * scale), ios / img["filename"])

# Android launcher icons
for folder, s in {"mdpi": 48, "hdpi": 72, "xhdpi": 96, "xxhdpi": 144, "xxxhdpi": 192}.items():
    save(rounded, s, APP / f"android/app/src/main/res/mipmap-{folder}/ic_launcher.png")

# Web
save(rounded, 32, APP / "web/favicon.png")
for s in [192, 512]:
    save(rounded, s, APP / f"web/icons/Icon-{s}.png")
    save(square, s, APP / f"web/icons/Icon-maskable-{s}.png")

# Windows
ico = APP / "windows/runner/resources/app_icon.ico"
rounded.save(ico, sizes=[(16, 16), (24, 24), (32, 32), (48, 48), (64, 64), (128, 128), (256, 256)])
print(f"  {ico.relative_to(APP)} (ico)")

# In-app logo (top bar, start screen)
save(rounded, 256, APP / "assets/logo.png")
