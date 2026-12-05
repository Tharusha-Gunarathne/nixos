import json
import sys
import tempfile
import tomllib
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "tools"))
import split_plugins  # noqa: E402


class SplitTest(unittest.TestCase):
    def setUp(self):
        self.spec = json.loads((ROOT / "widgets.json").read_text())
        self.tmp = tempfile.TemporaryDirectory()
        self.out = Path(self.tmp.name) / "out"
        self.made = split_plugins.split(ROOT, self.spec, self.out)

    def tearDown(self):
        self.tmp.cleanup()

    def manifest(self, wid):
        return tomllib.loads((self.out / f"nothing-{wid}" / "plugin.toml").read_text())

    def test_every_source_widget_is_named(self):
        src = tomllib.loads((ROOT / "plugin.toml").read_text())
        ids = {e["id"] for e in src["desktop_widget"]}
        self.assertEqual(ids, set(self.spec["widgets"]))

    def test_one_plugin_per_widget_with_own_name(self):
        self.assertEqual(len(self.made), len(self.spec["widgets"]))
        m = self.manifest("clock-digital")
        self.assertEqual(m["id"], "tharusha-gunarathne/nothing-clock-digital")
        self.assertEqual(m["name"], "Nothing Clock (Digital)")
        self.assertEqual([e["id"] for e in m["desktop_widget"]], ["clock-digital"])
        self.assertNotIn("widget", m)
        self.assertEqual(m["plugin_api"], 59)

    def test_settings_survive(self):
        m = self.manifest("pet")
        keys = [s["key"] for s in m["desktop_widget"][0]["setting"]]
        self.assertIn("rest_seconds", keys)
        self.assertIn("card_opacity", keys)

    def test_relay_only_for_audio_widgets(self):
        for wid in ("glyph", "visualizer"):
            m = self.manifest(wid)
            self.assertEqual([w["id"] for w in m["widget"]], ["audio-relay"])
            self.assertTrue((self.out / f"nothing-{wid}" / "audio-relay.luau").exists())
        self.assertFalse((self.out / "nothing-date" / "audio-relay.luau").exists())

    def test_files_copied(self):
        d = self.out / "nothing-calendar"
        self.assertTrue((d / "widgets" / "calendar.luau").exists())
        self.assertTrue((d / "lib" / "calendar.luau").exists())
        self.assertTrue((d / "translations" / "en.json").exists())
        self.assertFalse((d / "widgets" / "pet.luau").exists())


if __name__ == "__main__":
    unittest.main()
