#!/usr/bin/env python3
"""Split the upstream Pet sprite sheets into one PNG per frame.

  split_sheets.py SPRITES_DIR OUTPUT_DIR

SPRITES_DIR holds <pet>.png sheets and sprites.json (Nothing KDE theme,
widgets/packages/pet/contents/sprites). Writes OUTPUT_DIR/<pet>/<n>.png and
OUTPUT_DIR/pets.json = {pet: {frames, width, height, ms}}. Run at Nix build
time so the widget can animate by swapping images, with nothing at runtime.
"""
import json
import pathlib
import sys

from PIL import Image


def main(src, out):
    src, out = pathlib.Path(src), pathlib.Path(out)
    meta = json.loads((src / "sprites.json").read_text())
    index = {}
    for pet, m in meta.items():
        sheet = Image.open(src / f"{pet}.png").convert("RGBA")
        w, h, cols = m["frameWidth"], m["frameHeight"], m["columns"]
        (out / pet).mkdir(parents=True, exist_ok=True)
        for n in range(m["frames"]):
            x, y = (n % cols) * w, (n // cols) * h
            sheet.crop((x, y, x + w, y + h)).save(out / pet / f"{n}.png", optimize=True)
        index[pet] = {"frames": m["frames"], "width": w, "height": h, "ms": m["frameDuration"]}
    (out / "pets.json").write_text(json.dumps(index))


if __name__ == "__main__":
    main(*sys.argv[1:3])
