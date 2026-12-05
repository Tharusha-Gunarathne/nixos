import pathlib
import sys
import unittest

HERE = pathlib.Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent))
import devices  # noqa: E402

FX = HERE / "fixtures"


def fake(missing=()):
    """Runner answering devices.py's commands from fixtures; sources in
    `missing` fail like an absent tool or service would."""
    def run(argv):
        a = " ".join(argv)
        def src(name, file):
            if name in missing:
                raise OSError(f"{name} unavailable")
            return (FX / file).read_text()
        if argv[0] == "upower" and argv[1] == "-e":
            return src("upower", "upower_enum.txt")
        if argv[0] == "upower" and argv[1] == "-i":
            if "headset_" in a and "headset" in missing:
                raise OSError("gone")
            if "mouse_" in a and "mouse" in missing:
                raise OSError("gone")
            for part, file in (("battery_BAT1", "upower_bat.txt"), ("headset_", "upower_headset.txt"),
                               ("mouse_", "upower_mouse.txt")):
                if part in a:
                    return src("upower", file)
            raise AssertionError("unexpected upower -i " + a)
        if "org.bluez" in a:
            return src("bluez", "bluez.json")
        if "org.kde.kdeconnect.daemon" in a:
            return src("kdeconnect", "kdeconnect_devices.json")
        if "org.kde.kdeconnect.device.battery" in a:
            return src("kdeconnect", "kdeconnect_battery.json")
        if "org.kde.kdeconnect.device" in a:
            return src("kdeconnect", "kdeconnect_info.json")
        raise AssertionError("unexpected command " + a)
    return run


def by_name(items):
    return {d["name"]: d for d in items}


class DevicesTest(unittest.TestCase):
    def test_laptop_parsed(self):
        d = devices.collect(fake())[0]
        self.assertEqual((d["kind"], d["name"], d["percent"], d["charging"]),
                         ("laptop", "This computer", 79, True))

    def test_order_laptop_phone_then_name(self):
        names = [d["name"] for d in devices.collect(fake())]
        self.assertEqual(names, ["This computer", "Galaxy S24 Ultra", "Galaxy Buds2 Pro",
                                 "K380 Keyboard", "MX Master 3S", "WH-1000XM4"])

    def test_upower_bluetooth_kinds(self):
        d = by_name(devices.collect(fake()))
        self.assertEqual((d["WH-1000XM4"]["kind"], d["WH-1000XM4"]["percent"]), ("headphones", 70))
        self.assertEqual((d["MX Master 3S"]["kind"], d["MX Master 3S"]["charging"]), ("mouse", True))

    def test_bluez_dedup(self):
        names = [d["name"] for d in devices.collect(fake())]
        self.assertEqual(names.count("WH-1000XM4"), 1)
        d = by_name(devices.collect(fake()))
        self.assertEqual(d["Galaxy Buds2 Pro"]["kind"], "earbuds")
        self.assertEqual(d["K380 Keyboard"]["kind"], "keyboard")
        self.assertNotIn("Old Speaker", d)       # disconnected
        self.assertNotIn("No Battery Pad", d)    # no Battery1

    def test_kdeconnect_phone(self):
        d = by_name(devices.collect(fake()))["Galaxy S24 Ultra"]
        self.assertEqual((d["kind"], d["percent"], d["charging"]), ("phone", 23, False))

    def test_device_vanishes(self):
        before = by_name(devices.collect(fake()))
        after = by_name(devices.collect(fake(missing=("headset", "kdeconnect"))))
        self.assertIn("Galaxy S24 Ultra", before)
        self.assertNotIn("Galaxy S24 Ultra", after)
        self.assertNotIn("WH-1000XM4", by_name(devices.collect(fake(missing=("headset", "bluez")))))

    def test_source_failure_skipped(self):
        items = devices.collect(fake(missing=("upower", "bluez", "kdeconnect")))
        self.assertEqual(items, [])

    def test_ids_are_unique(self):
        ids = [d["id"] for d in devices.collect(fake())]
        self.assertEqual(len(ids), len(set(ids)))


if __name__ == "__main__":
    unittest.main()
