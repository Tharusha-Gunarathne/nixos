import json
import pathlib
import subprocess
import sys
import tempfile
import unittest

from PIL import Image

RENDER = pathlib.Path(__file__).resolve().parent.parent / "render.py"


def run(request):
    out = pathlib.Path(tempfile.mkdtemp()) / "o.png"
    res = subprocess.run([sys.executable, "-I", str(RENDER), "--request", json.dumps(request),
                          "--output", str(out)], capture_output=True, text=True, check=True)
    return Image.open(out).convert("RGBA"), json.loads(res.stdout)


def blobs(img, rgb, tol=40):
    w, h = img.size
    px = img.load()
    hit = {(x, y) for y in range(h) for x in range(w)
           if px[x, y][3] > 128 and all(abs(px[x, y][i] - rgb[i]) <= tol for i in range(3))}
    count = 0
    while hit:
        count += 1
        stack = [hit.pop()]
        while stack:
            x, y = stack.pop()
            for n in ((x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1)):
                if n in hit:
                    hit.remove(n)
                    stack.append(n)
    return count


class RingTest(unittest.TestCase):
    def test_ring_dot_count(self):
        img, size = run({"kind": "ring", "value": 0.25, "dots": 40, "size": 120,
                         "colours": {"on": "#ff0000", "off": "#404040"}})
        self.assertEqual(blobs(img, (255, 0, 0)), 10)
        self.assertEqual(blobs(img, (64, 64, 64)), 30)
        self.assertEqual((size["width"], size["height"]), (120, 120))

    def test_ring_full_and_empty(self):
        img, _ = run({"kind": "ring", "value": 1.0, "dots": 24, "size": 96,
                      "colours": {"on": "#00ff00", "off": "#404040"}})
        self.assertEqual(blobs(img, (0, 255, 0)), 24)
        img, _ = run({"kind": "ring", "value": 0, "dots": 24, "size": 96,
                      "colours": {"on": "#00ff00", "off": "#404040"}})
        self.assertEqual(blobs(img, (0, 255, 0)), 0)


if __name__ == "__main__":
    unittest.main()
