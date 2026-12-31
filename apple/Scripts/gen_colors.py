#!/usr/bin/env python3
"""Generate WatchTonightKit/Resources/Colors.xcassets from the web palette.

Sources (ARCHITECTURE §3.10):
  * app/globals.css  — `--background`, `--card`, `--muted`, `--border` in `:root` (light) and `.dark`
  * app/types.ts     — SERVICE_META[...].color (OKLCH) for the dark/default service colors
  * the §3.10 table  — fixed hex for brand/star/newBadge/positive/negative/info and light text variants

OKLCH → sRGB uses the reference matrices (same as Design/OKLCH.swift; OKLCHTests pin both).
Run: python3 apple/Scripts/gen_colors.py  (idempotent; paths resolved relative to this file)
"""
from __future__ import annotations

import json
import math
import re
import shutil
from pathlib import Path

HERE = Path(__file__).resolve().parent
REPO = HERE.parent.parent
CSS = REPO / "app" / "globals.css"
TYPES = REPO / "app" / "types.ts"
OUT = HERE.parent / "Packages" / "WatchTonightKit" / "Sources" / "WatchTonightKit" / "Resources" / "Colors.xcassets"


def oklch_to_srgb(l: float, c: float, h: float) -> tuple[float, float, float]:
    hr = math.radians(h)
    a, b = c * math.cos(hr), c * math.sin(hr)
    l_ = l + 0.3963377774 * a + 0.2158037573 * b
    m_ = l - 0.1055613458 * a - 0.0638541728 * b
    s_ = l - 0.0894841775 * a - 1.2914855480 * b
    L, M, S = l_**3, m_**3, s_**3
    rl = +4.0767416621 * L - 3.3077115913 * M + 0.2309699292 * S
    gl = -1.2684380046 * L + 2.6097574011 * M - 0.3413193965 * S
    bl = -0.0041960863 * L - 0.7034186147 * M + 1.7076147010 * S

    def gamma(v: float) -> float:
        v = min(max(v, 0.0), 1.0)
        return 12.92 * v if v <= 0.0031308 else 1.055 * v ** (1 / 2.4) - 0.055

    return gamma(rl), gamma(gl), gamma(bl)


def parse_oklch(css: str) -> tuple[tuple[float, float, float], float]:
    m = re.fullmatch(r"\s*oklch\(\s*([\d.]+)\s+([\d.]+)\s+([\d.]+|none)\s*(?:/\s*([\d.]+%?))?\s*\)\s*", css)
    if not m:
        raise ValueError(f"not an oklch() value: {css!r}")
    l, c = float(m.group(1)), float(m.group(2))
    h = 0.0 if m.group(3) == "none" else float(m.group(3))
    alpha = 1.0
    if m.group(4):
        alpha = float(m.group(4).rstrip("%")) / (100 if m.group(4).endswith("%") else 1)
    return oklch_to_srgb(l, c, h), alpha


def parse_hex(value: str) -> tuple[tuple[float, float, float], float]:
    v = value.lstrip("#")
    r, g, b = (int(v[i:i + 2], 16) / 255 for i in (0, 2, 4))
    return (r, g, b), 1.0


def css_vars(block_selector: str) -> dict[str, str]:
    text = CSS.read_text()
    m = re.search(re.escape(block_selector) + r"\s*\{(.*?)\}", text, re.S)
    if not m:
        raise ValueError(f"missing {block_selector} block in {CSS}")
    return dict(re.findall(r"--([\w-]+):\s*([^;]+);", m.group(1)))


def service_colors() -> dict[str, str]:
    text = TYPES.read_text()
    m = re.search(r"SERVICE_META[^=]*=\s*\{(.*?)\n\};", text, re.S)
    if not m:
        raise ValueError(f"missing SERVICE_META in {TYPES}")
    return dict(re.findall(r"(\w+):\s*\{\s*name:\s*\"[^\"]*\",\s*color:\s*\"([^\"]+)\"", m.group(1)))


def component(v: float) -> str:
    return f"0x{round(v * 255):02X}"


def color_entry(rgb: tuple[float, float, float], alpha: float, dark: bool) -> dict:
    entry = {
        "color": {
            "color-space": "srgb",
            "components": {
                "alpha": f"{alpha:.3f}",
                "blue": component(rgb[2]),
                "green": component(rgb[1]),
                "red": component(rgb[0]),
            },
        },
        "idiom": "universal",
    }
    if dark:
        entry["appearances"] = [{"appearance": "luminosity", "value": "dark"}]
    return entry


def write_colorset(name: str, light, dark) -> None:
    folder = OUT / f"wt.{name}.colorset"
    folder.mkdir(parents=True, exist_ok=True)
    contents = {
        "colors": [color_entry(*light, dark=False), color_entry(*dark, dark=True)],
        "info": {"author": "gen_colors.py", "version": 1},
    }
    (folder / "Contents.json").write_text(json.dumps(contents, indent=2, sort_keys=True) + "\n")


def main() -> None:
    light_vars, dark_vars = css_vars(":root"), css_vars(".dark")
    services = service_colors()

    tokens: dict[str, tuple] = {
        # token: (light, dark) — each is (rgb, alpha)
        "background": (parse_oklch(light_vars["background"]), parse_oklch(dark_vars["background"])),
        "card": (parse_oklch(light_vars["card"]), parse_oklch(dark_vars["card"])),
        "muted": (parse_oklch(light_vars["muted"]), parse_oklch(dark_vars["muted"])),
        "border": (((0.0, 0.0, 0.0), 0.10), parse_oklch(dark_vars["border"])),   # black 10 % / white 10 %
        "brand": (parse_hex("#C2603F"), parse_hex("#D97757")),
        "star": (parse_hex("#CA8A04"), parse_hex("#FACC15")),
        "newBadge": (parse_hex("#EAB308"), parse_hex("#EAB308")),
        "newBadgeText": (parse_hex("#000000"), parse_hex("#000000")),
        "positive": (parse_hex("#16A34A"), parse_hex("#22C55E")),
        "negative": (parse_hex("#DC2626"), parse_hex("#EF4444")),
        "info": (parse_hex("#2563EB"), parse_hex("#3B82F6")),
    }
    light_service_overrides = {
        "peacock": "#B45309",
        "appletv": "#525252",
        "prime": "#0E7490",
        "recommendations": "#15803D",
    }
    for service in ("netflix", "max", "disney", "peacock", "paramount", "appletv", "prime", "starz", "recommendations"):
        dark = parse_oklch(services[service])
        light = parse_hex(light_service_overrides[service]) if service in light_service_overrides else dark
        tokens[f"service.{service}"] = (light, dark)

    if OUT.exists():
        shutil.rmtree(OUT)
    OUT.mkdir(parents=True)
    (OUT / "Contents.json").write_text(json.dumps({"info": {"author": "gen_colors.py", "version": 1}}, indent=2) + "\n")
    for name, (light, dark) in tokens.items():
        write_colorset(name, light, dark)
    print(f"wrote {len(tokens)} colorsets to {OUT}")
    for name, (light, dark) in tokens.items():
        print(f"  wt.{name:<24} light #{''.join(f'{round(v*255):02X}' for v in light[0])} dark #{''.join(f'{round(v*255):02X}' for v in dark[0])}")


if __name__ == "__main__":
    main()
