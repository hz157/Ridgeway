#!/usr/bin/env python3
"""Generate the Ridgeway app icon from Resources/AppIcon-source.png.

The source logo is trimmed to its visible content and placed on a transparent
1024px master using the standard macOS icon inset, then exported to .icns.
"""
from __future__ import annotations

import subprocess
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
RESOURCES = ROOT / "Resources"
SOURCE = RESOURCES / "AppIcon-source.png"
ICONSET = RESOURCES / "AppIcon.iconset"
W = 1024
CONTENT = 852  # same visual inset as the previous macOS icon (86px per side)


def make_master() -> Image.Image:
    image = Image.open(SOURCE).convert("RGBA")
    bbox = image.getchannel("A").getbbox()
    if bbox:
        image = image.crop(bbox)
    scale = CONTENT / max(image.size)
    resized = image.resize(
        (max(1, round(image.width * scale)), max(1, round(image.height * scale))),
        Image.LANCZOS,
    )
    master = Image.new("RGBA", (W, W), (0, 0, 0, 0))
    master.alpha_composite(
        resized,
        dest=((W - resized.width) // 2, (W - resized.height) // 2),
    )
    return master


def main() -> None:
    if not SOURCE.exists():
        raise SystemExit(f"missing {SOURCE}")
    RESOURCES.mkdir(parents=True, exist_ok=True)
    master = make_master()
    master.save(RESOURCES / "AppIcon-1024.png")

    if ICONSET.exists():
        for child in ICONSET.iterdir():
            child.unlink()
    ICONSET.mkdir(parents=True, exist_ok=True)
    sizes = {
        "icon_16x16.png": 16, "icon_16x16@2x.png": 32,
        "icon_32x32.png": 32, "icon_32x32@2x.png": 64,
        "icon_128x128.png": 128, "icon_128x128@2x.png": 256,
        "icon_256x256.png": 256, "icon_256x256@2x.png": 512,
        "icon_512x512.png": 512, "icon_512x512@2x.png": 1024,
    }
    for name, px in sizes.items():
        master.resize((px, px), Image.LANCZOS).save(ICONSET / name)
    subprocess.run(
        ["iconutil", "-c", "icns", str(ICONSET), "-o", str(RESOURCES / "AppIcon.icns")],
        check=True,
    )
    print(f"Wrote {RESOURCES / 'AppIcon.icns'}")


if __name__ == "__main__":
    main()
