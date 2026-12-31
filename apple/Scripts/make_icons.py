#!/usr/bin/env python3
"""Generate the Watch Tonight app icons (ARCHITECTURE §10) with Pillow.

Default run writes, under apple/WatchTonight/Resources/:
  * AppIcon.icon/                      — Icon Composer bundle (icon.json + Assets/clawd.svg, set.svg, back.png)
  * Assets.xcassets/AppIcon.appiconset — flat fallback: ios-1024.png + mac 16/32/128/256/512 @1x/@2x
  * Assets.xcassets/AppIcon.solidimagestack — visionOS Back/Middle/Front layers (vision idiom, 2x, 1024 px)
  * Assets.xcassets/AccentColor.colorset    — #D97757 (Clawd orange)
`--tvos` additionally regenerates apple/WatchTonightTV/Assets.xcassets/AppIcon.brandassets (otherwise untouched).

Art ("Clawd on a CRT"): terracotta field (vertical gradient #E08262 → #C96648); a black retro TV set (rabbit ears, two
knobs, speaker slats, two feet) with a cream screen; Clawd — the Claude Code mascot — in #D97757 on the screen, eyes in
the set's black. Layers: back = field, middle = set, front = Clawd. Everything is laid out from the shorter side and
centred so the same drawing works for square icons and the tvOS 5:3 / Top Shelf banners. Full-bleed: no rounded corners,
no baked shadow (the OS masks and adds glass). Raster layers are drawn at 2× and downsampled for clean edges; the Icon
Composer bundle gets the set and Clawd as SVG from the same geometry.

Icon Composer gotchas (verified on macOS 26 with the DEBUG About screenshot, 2026-09-02): `groups` are listed FRONT to
BACK (first group is on top); every layer is Liquid Glass and translucent by default, so opaque art needs
`"translucency": {"enabled": false}`; a layer with `"glass": false` does not render at all.
"""
from __future__ import annotations

import json
import sys
from pathlib import Path

from PIL import Image, ImageDraw

HERE = Path(__file__).resolve().parent
APPLE = HERE.parent
RESOURCES = APPLE / "WatchTonight" / "Resources"
CATALOG = RESOURCES / "Assets.xcassets"
ICON_BUNDLE = RESOURCES / "AppIcon.icon"
TV_CATALOG = APPLE / "WatchTonightTV" / "Assets.xcassets"

FIELD_TOP = (0xE0, 0x82, 0x62)
FIELD_BOTTOM = (0xC9, 0x66, 0x48)
SET = (0x1B, 0x18, 0x1A)
SCREEN = (0xF3, 0xEC, 0xE0)
CLAWD = (0xD9, 0x77, 0x57)
ACCENT = CLAWD
MASTER = 1024
OVERSAMPLE = 2
INFO = {"author": "xcode", "version": 1}

# Geometry as fractions of the shorter side, relative to the centred square.
BODY = (0.11, 0.29, 0.89, 0.83)
BODY_RADIUS = 0.07
BEZEL = 0.045
PANEL = 0.16            # control column on the right of the screen
SCREEN_RADIUS = 0.045
ANTENNA = (0.16, 0.17, 0.028)   # spread, length, stroke
FEET_X = (0.28, 0.72)
FEET = (0.07, 0.05)     # width, drop below the body
KNOB_RADIUS = 0.032
CLAWD_WIDTH = 0.62      # of the screen width
CLAWD_ASPECT = 125 / 180


def _frame(width: int, height: int) -> tuple[float, float, float]:
    side = min(width, height)
    return side, (width - side) / 2, (height - side) / 2


def field(width: int, height: int) -> Image.Image:
    img = Image.new("RGBA", (width, height))
    px = img.load()
    for y in range(height):
        t = y / max(height - 1, 1)
        color = tuple(round(a + (b - a) * t) for a, b in zip(FIELD_TOP, FIELD_BOTTOM)) + (255,)
        for x in range(width):
            px[x, y] = color
    return img


def _screen_box(width: int, height: int) -> tuple[float, float, float, float]:
    side, ox, oy = _frame(width, height)
    x0, y0, x1, y1 = (ox + BODY[0] * side, oy + BODY[1] * side, ox + BODY[2] * side, oy + BODY[3] * side)
    return (x0 + BEZEL * side, y0 + BEZEL * side, x1 - PANEL * side, y1 - BEZEL * side)


def tv_set(width: int, height: int) -> Image.Image:
    """Transparent layer: black CRT body with antennas, feet, knobs and slats; cream screen and knob faces."""
    W, H = width * OVERSAMPLE, height * OVERSAMPLE
    side, ox, oy = _frame(W, H)
    img = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    x0, y0, x1, y1 = (ox + BODY[0] * side, oy + BODY[1] * side, ox + BODY[2] * side, oy + BODY[3] * side)
    cx = (x0 + x1) / 2
    spread, length, stroke = (v * side for v in ANTENNA)
    for sgn in (-1, 1):
        ex, ey = cx + sgn * spread, y0 - length
        d.line([cx, y0, ex, ey], fill=SET, width=round(stroke))
        d.ellipse([ex - stroke * 0.9, ey - stroke * 0.9, ex + stroke * 0.9, ey + stroke * 0.9], fill=SET)
    d.ellipse([cx - stroke / 2, y0 - stroke / 2, cx + stroke / 2, y0 + stroke / 2], fill=SET)
    for fx in FEET_X:
        fx = ox + fx * side
        d.rectangle([fx - FEET[0] * side / 2, y1 - 4, fx + FEET[0] * side / 2, y1 + FEET[1] * side], fill=SET)
    d.rounded_rectangle([x0, y0, x1, y1], radius=BODY_RADIUS * side, fill=SET)
    sx0, sy0, sx1, sy1 = _screen_box(W, H)
    d.rounded_rectangle([sx0, sy0, sx1, sy1], radius=SCREEN_RADIUS * side, fill=SCREEN)
    kx = (sx1 + x1) / 2
    kr = KNOB_RADIUS * side
    for ky in (sy0 + 0.07 * side, sy0 + 0.17 * side):
        d.ellipse([kx - kr, ky - kr, kx + kr, ky + kr], fill=SCREEN)
    for i in range(4):
        yy = sy0 + 0.26 * side + i * 0.035 * side
        d.rectangle([kx - 0.035 * side, yy, kx + 0.035 * side, yy + 0.012 * side], fill=SCREEN)
    return img.resize((width, height), Image.LANCZOS)


def clawd(width: int, height: int) -> Image.Image:
    """Transparent layer: Clawd centred on the screen (body, side nubs, four legs; eyes in the set colour)."""
    W, H = width * OVERSAMPLE, height * OVERSAMPLE
    img = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    sx0, sy0, sx1, sy1 = _screen_box(W, H)
    sw, sh = sx1 - sx0, sy1 - sy0
    w = sw * CLAWD_WIDTH
    h = w * CLAWD_ASPECT
    x, y = sx0 + (sw - w) / 2, sy0 + (sh - h) / 2 + sh * 0.02
    u = w / 180

    def rect(x0: float, y0: float, x1: float, y1: float, color: tuple[int, int, int]) -> None:
        d.rectangle([x + x0 * u, y + y0 * u, x + x1 * u, y + y1 * u], fill=color)

    rect(30, 0, 150, 95, CLAWD)
    rect(0, 30, 30, 65, CLAWD)
    rect(150, 30, 180, 65, CLAWD)
    for lx in (30, 65, 97, 132):
        rect(lx, 95, lx + 18, 125, CLAWD)
    rect(45, 15, 60, 30, SET)
    rect(120, 15, 135, 30, SET)
    return img.resize((width, height), Image.LANCZOS)


def _svg_geometry() -> tuple[dict[str, float], float]:
    """Set/Clawd geometry on the 1024 canvas, shared by the SVG writers."""
    side = MASTER
    x0, y0, x1, y1 = (BODY[0] * side, BODY[1] * side, BODY[2] * side, BODY[3] * side)
    sx0, sy0, sx1, sy1 = _screen_box(side, side)
    return {"x0": x0, "y0": y0, "x1": x1, "y1": y1, "sx0": sx0, "sy0": sy0, "sx1": sx1, "sy1": sy1}, side


def _svg(body: str) -> str:
    return (f'<svg xmlns="http://www.w3.org/2000/svg" width="{MASTER}" height="{MASTER}" '
            f'viewBox="0 0 {MASTER} {MASTER}">\n{body}</svg>\n')


def _hex(color: tuple[int, int, int]) -> str:
    return "#{:02X}{:02X}{:02X}".format(*color)


def _rect(x: float, y: float, w: float, h: float, rx: float = 0) -> str:
    r = f' rx="{rx:.1f}"' if rx else ""
    return f'<rect x="{x:.1f}" y="{y:.1f}" width="{w:.1f}" height="{h:.1f}"{r}/>'


def tv_set_svg() -> str:
    g, side = _svg_geometry()
    cx = (g["x0"] + g["x1"]) / 2
    spread, length, stroke = (v * side for v in ANTENNA)
    dark = [f'<line x1="{cx:.1f}" y1="{g["y0"]:.1f}" x2="{cx + sgn * spread:.1f}" y2="{g["y0"] - length:.1f}" '
            f'stroke="{_hex(SET)}" stroke-width="{stroke:.1f}"/>' for sgn in (-1, 1)]
    dark += [f'<circle cx="{cx + sgn * spread:.1f}" cy="{g["y0"] - length:.1f}" r="{stroke * 0.9:.1f}"/>' for sgn in (-1, 1)]
    dark.append(f'<circle cx="{cx:.1f}" cy="{g["y0"]:.1f}" r="{stroke / 2:.1f}"/>')
    dark += [_rect(fx * side - FEET[0] * side / 2, g["y1"] - 4, FEET[0] * side, FEET[1] * side + 4) for fx in FEET_X]
    dark.append(_rect(g["x0"], g["y0"], g["x1"] - g["x0"], g["y1"] - g["y0"], BODY_RADIUS * side))
    kx = (g["sx1"] + g["x1"]) / 2
    kr = KNOB_RADIUS * side
    light = [_rect(g["sx0"], g["sy0"], g["sx1"] - g["sx0"], g["sy1"] - g["sy0"], SCREEN_RADIUS * side)]
    light += [f'<circle cx="{kx:.1f}" cy="{g["sy0"] + dy * side:.1f}" r="{kr:.1f}"/>' for dy in (0.07, 0.17)]
    light += [_rect(kx - 0.035 * side, g["sy0"] + (0.26 + i * 0.035) * side, 0.07 * side, 0.012 * side) for i in range(4)]
    return _svg(f'<g fill="{_hex(SET)}">{"".join(dark)}</g>\n<g fill="{_hex(SCREEN)}">{"".join(light)}</g>\n')


def clawd_svg() -> str:
    g, _ = _svg_geometry()
    sw, sh = g["sx1"] - g["sx0"], g["sy1"] - g["sy0"]
    w = sw * CLAWD_WIDTH
    h = w * CLAWD_ASPECT
    x, y = g["sx0"] + (sw - w) / 2, g["sy0"] + (sh - h) / 2 + sh * 0.02
    u = w / 180
    body = [_rect(x + 30 * u, y, 120 * u, 95 * u), _rect(x, y + 30 * u, 30 * u, 35 * u), _rect(x + 150 * u, y + 30 * u, 30 * u, 35 * u)]
    body += [_rect(x + lx * u, y + 95 * u, 18 * u, 30 * u) for lx in (30, 65, 97, 132)]
    eyes = [_rect(x + 45 * u, y + 15 * u, 15 * u, 15 * u), _rect(x + 120 * u, y + 15 * u, 15 * u, 15 * u)]
    return _svg(f'<g fill="{_hex(CLAWD)}">{"".join(body)}</g>\n<g fill="{_hex(SET)}">{"".join(eyes)}</g>\n')


def flat(width: int, height: int) -> Image.Image:
    img = field(width, height)
    img.alpha_composite(tv_set(width, height))
    img.alpha_composite(clawd(width, height))
    return img


def write_json(path: Path, data: dict) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(data, indent=2, sort_keys=True) + "\n")


def save(img: Image.Image, path: Path, size: tuple[int, int] | None = None) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    out = img if size is None or img.size == size else img.resize(size, Image.LANCZOS)
    out.save(path, "PNG", optimize=True)


def make_appiconset(master: Image.Image) -> None:
    folder = CATALOG / "AppIcon.appiconset"
    images = [{"filename": "ios-1024.png", "idiom": "universal", "platform": "ios", "size": "1024x1024"}]
    save(master, folder / "ios-1024.png")
    for pts in (16, 32, 128, 256, 512):
        for scale in (1, 2):
            name = f"mac-{pts}.png" if scale == 1 else f"mac-{pts}@2x.png"
            save(master, folder / name, (pts * scale, pts * scale))
            images.append({"filename": name, "idiom": "mac", "scale": f"{scale}x", "size": f"{pts}x{pts}"})
    write_json(folder / "Contents.json", {"images": images, "info": INFO})


def make_solidimagestack(layers: dict[str, Image.Image]) -> None:
    folder = CATALOG / "AppIcon.solidimagestack"
    order = ["Front", "Middle", "Back"]
    write_json(folder / "Contents.json", {"info": INFO, "layers": [{"filename": f"{n}.solidimagestacklayer"} for n in order]})
    for name in order:
        layer = folder / f"{name}.solidimagestacklayer"
        write_json(layer / "Contents.json", {"info": INFO})
        file = f"{name.lower()}.png"
        save(layers[name], layer / "Content.imageset" / file, (1024, 1024))
        write_json(layer / "Content.imageset" / "Contents.json",
                   {"images": [{"filename": file, "idiom": "vision", "scale": "2x"}], "info": INFO})


def make_icon_bundle(back: Image.Image) -> None:
    """Icon Composer bundle. Groups are ordered front → back; translucency is off so the art stays opaque."""
    assets = ICON_BUNDLE / "Assets"
    assets.mkdir(parents=True, exist_ok=True)
    for stale in assets.iterdir():
        if stale.name not in ("back.png", "set.svg", "clawd.svg"):
            stale.unlink()
    save(back, assets / "back.png", (1024, 1024))
    (assets / "set.svg").write_text(tv_set_svg())
    (assets / "clawd.svg").write_text(clawd_svg())
    opaque = {"enabled": False, "value": 0.0}
    bottom = ",".join(f"{c / 255:.5f}" for c in FIELD_BOTTOM)
    icon = {
        "fill": {"solid": f"srgb:{bottom},1.00000"},
        "groups": [
            {"layers": [{"image-name": "clawd.svg", "name": "clawd"}],
             "shadow": {"kind": "neutral", "opacity": 0.3}, "specular": True, "translucency": opaque},
            {"layers": [{"image-name": "set.svg", "name": "set"}],
             "shadow": {"kind": "neutral", "opacity": 0.4}, "specular": True, "translucency": opaque},
            {"layers": [{"image-name": "back.png", "name": "back"}], "specular": False, "translucency": opaque},
        ],
        "supported-platforms": {"circles": ["watchOS"], "squares": "shared"},
    }
    write_json(ICON_BUNDLE / "icon.json", icon)


def make_accent(catalog: Path) -> None:
    comps = {"red": f"0x{ACCENT[0]:02X}", "green": f"0x{ACCENT[1]:02X}", "blue": f"0x{ACCENT[2]:02X}", "alpha": "1.000"}
    write_json(catalog / "AccentColor.colorset" / "Contents.json",
               {"colors": [{"color": {"color-space": "srgb", "components": comps}, "idiom": "universal"}], "info": INFO})
    write_json(catalog / "Contents.json", {"info": INFO})


def make_tvos() -> None:
    brand = TV_CATALOG / "AppIcon.brandassets"
    stack = brand / "App Icon.imagestack"
    for layer, fn in (("Back", field), ("Middle", tv_set), ("Front", clawd)):
        folder = stack / f"{layer}.imagestacklayer" / "Content.imageset"
        save(fn(800, 480), folder / f"{layer.lower()}_2x.png")
        save(fn(400, 240), folder / f"{layer.lower()}_1x.png")
    save(flat(1280, 768), brand / "app_icon_large.png")
    save(flat(3840, 1440), brand / "Top Shelf Image.imageset" / "top_shelf_image_2x.png")
    save(flat(1920, 720), brand / "Top Shelf Image.imageset" / "top_shelf_image_1x.png")
    save(flat(4640, 1440), brand / "Top Shelf Image Wide.imageset" / "top_shelf_image_wide_2x.png")
    save(flat(2320, 720), brand / "Top Shelf Image Wide.imageset" / "top_shelf_image_wide_1x.png")
    make_accent(TV_CATALOG)


def main(argv: list[str]) -> int:
    layers = {"Back": field(MASTER, MASTER), "Middle": tv_set(MASTER, MASTER), "Front": clawd(MASTER, MASTER)}
    master = layers["Back"].copy()
    master.alpha_composite(layers["Middle"])
    master.alpha_composite(layers["Front"])
    make_appiconset(master)
    make_solidimagestack(layers)
    make_icon_bundle(layers["Back"])
    make_accent(CATALOG)
    if "--tvos" in argv:
        make_tvos()
    print(f"icons written to {RESOURCES}" + (" (+ tvOS brandassets)" if "--tvos" in argv else ""))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
