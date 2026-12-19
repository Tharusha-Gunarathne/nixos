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


class AtomicWriteTest(unittest.TestCase):
    def test_writes_via_temp_then_replace(self):
        sys.path.insert(0, str(RENDER.parent))
        import render as r
        saved = []
        real_save = Image.Image.save
        def spy(img, fp, *a, **k):
            saved.append(str(fp))
            return real_save(img, fp, *a, **k)
        out = pathlib.Path(tempfile.mkdtemp()) / "o.png"
        Image.Image.save = spy
        try:
            r.main(["--request", json.dumps({"kind": "ring", "value": 0.5, "dots": 8, "size": 32,
                                             "colours": {"on": "#ff0000"}}), "--output", str(out)])
        finally:
            Image.Image.save = real_save
        self.assertTrue(saved and all(p.endswith(".tmp.png") for p in saved), saved)
        self.assertTrue(out.exists())
        self.assertEqual(list(out.parent.glob("*.tmp.png")), [])


class AnalogTest(unittest.TestCase):
    def test_analog_hands(self):
        # 03:00 -> hour hand points right (90 deg): probe a pixel on the
        # hour hand's path and confirm the minute hand is straight up.
        img, _ = run({"kind": "analog", "size": 200, "hour": 3, "minute": 0,
                      "colours": {"face": "#202020", "ticks": "#808080",
                                  "hands": "#ffffff", "accent": "#ff0000"}})
        px = img.load()
        c = 100
        self.assertGreater(px[c + 40, c][0], 200, "hour hand to the right")
        self.assertGreater(px[c, c - 60][0], 200, "minute hand up")
        self.assertLess(px[c - 40, c][0], 100, "nothing to the left")
        self.assertEqual(blobs(img, (255, 0, 0)), 1, "one accent centre dot")


class RadialSetTest(unittest.TestCase):
    def test_radial_set_writes_every_bar_and_level(self):
        out = pathlib.Path(tempfile.mkdtemp()) / "viz"
        res = subprocess.run([sys.executable, "-I", str(RENDER), "--request", json.dumps(
            {"kind": "radial_set", "size": 120, "bars": 12, "levels": 4, "colours": {"on": "#ff0000"}}),
            "--output", str(out)], capture_output=True, text=True, check=True)
        files = sorted(p.name for p in out.parent.glob("viz-*.png"))
        self.assertEqual(len(files), 48)
        one = Image.open(out.parent / "viz-0-3.png").convert("RGBA")
        self.assertEqual(one.size, (120, 120))
        self.assertEqual(blobs(one, (255, 0, 0)), 1, "one bar per image")
        short = Image.open(out.parent / "viz-0-0.png").convert("RGBA")
        long = Image.open(out.parent / "viz-0-3.png").convert("RGBA")
        lit = lambda im: sum(1 for p in im.getdata() if p[3] > 128)
        self.assertLess(lit(short), lit(long), "higher level is longer")
        self.assertEqual(json.loads(res.stdout)["files"], 48)


if __name__ == "__main__":
    unittest.main()
