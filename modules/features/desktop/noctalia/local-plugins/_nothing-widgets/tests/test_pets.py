import json
import pathlib
import subprocess
import sys
import tempfile
import unittest

from PIL import Image

TOOL = pathlib.Path(__file__).resolve().parent.parent / "tools" / "split_sheets.py"


class SplitSheetsTest(unittest.TestCase):
    def test_splits_frames_in_row_order(self):
        src = pathlib.Path(tempfile.mkdtemp())
        sheet = Image.new("RGBA", (20, 20), (0, 0, 0, 0))
        colours = [(255, 0, 0, 255), (0, 255, 0, 255), (0, 0, 255, 255)]
        for i, c in enumerate(colours):  # 3 frames, 2 columns, 10x10 each
            x, y = (i % 2) * 10, (i // 2) * 10
            sheet.paste(Image.new("RGBA", (10, 10), c), (x, y))
        sheet.save(src / "cat.png")
        (src / "sprites.json").write_text(json.dumps({"cat": {
            "frames": 3, "frameWidth": 10, "frameHeight": 10, "columns": 2, "frameDuration": 100}}))
        out = pathlib.Path(tempfile.mkdtemp())
        subprocess.run([sys.executable, "-I", str(TOOL), str(src), str(out)], check=True)
        files = sorted(p.name for p in (out / "cat").glob("*.png"))
        self.assertEqual(files, ["0.png", "1.png", "2.png"])
        self.assertEqual(Image.open(out / "cat" / "2.png").convert("RGBA").getpixel((5, 5)), colours[2])
        meta = json.loads((out / "pets.json").read_text())
        self.assertEqual(meta["cat"], {"frames": 3, "width": 10, "height": 10, "ms": 100})


if __name__ == "__main__":
    unittest.main()
