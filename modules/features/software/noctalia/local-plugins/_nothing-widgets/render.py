#!/usr/bin/env python3
"""Pillow renderer for the round parts of the Nothing widgets.

Usage: render.py --request <json> --output <png>
Prints {"width": w, "height": h} (logical size) on success.

Kinds:
  ring    dotted circle; the first round(value*dots) dots use colours.on
"""
import argparse
import json
import math
import sys

from PIL import Image, ImageColor, ImageDraw

SS = 4  # supersampling factor before the final downscale


def colour(value, default="#ffffff"):
    try:
        return ImageColor.getrgb(value or default)
    except ValueError:
        return ImageColor.getrgb(default)


def canvas(size, scale):
    px = max(1, round(size * scale * SS))
    return Image.new("RGBA", (px, px), (0, 0, 0, 0)), px


def finish(img, size, scale):
    px = max(1, round(size * scale))
    return img.resize((px, px), Image.Resampling.LANCZOS)


def ring(req):
    size, scale = float(req["size"]), float(req.get("scale", 1))
    dots = max(1, int(req.get("dots", 40)))
    value = min(1.0, max(0.0, float(req.get("value", 0))))
    on = colour(req["colours"].get("on"))
    off = colour(req["colours"].get("off"), "#404040")
    img, px = canvas(size, scale)
    draw = ImageDraw.Draw(img)
    centre = px / 2
    spacing_r = req.get("dotRadius")
    radius = centre * 0.86
    dot_r = (spacing_r * scale * SS) if spacing_r else min(px * 0.045, math.pi * radius / dots * 0.55)
    radius = centre - dot_r - SS
    lit = round(value * dots)
    for i in range(dots):
        a = -math.pi / 2 + 2 * math.pi * i / dots
        x, y = centre + radius * math.cos(a), centre + radius * math.sin(a)
        draw.ellipse((x - dot_r, y - dot_r, x + dot_r, y + dot_r), fill=on if i < lit else off)
    return finish(img, size, scale)


KINDS = {"ring": ring}


def main(argv):
    ap = argparse.ArgumentParser()
    ap.add_argument("--request", required=True)
    ap.add_argument("--output", required=True)
    args = ap.parse_args(argv)
    req = json.loads(args.request)
    kind = KINDS.get(req.get("kind", "ring"))
    if kind is None:
        print(f"unknown kind {req.get('kind')!r}", file=sys.stderr)
        return 2
    img = kind(req)
    img.save(args.output)
    print(json.dumps({"width": req["size"], "height": req["size"]}))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
