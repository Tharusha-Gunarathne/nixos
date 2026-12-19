#!/usr/bin/env python3
"""Battery levels of this computer, Bluetooth devices and KDE Connect phones.

Prints a JSON list: [{"id", "name", "kind", "percent", "charging"}], with the
laptop first, then phones, then everything else by name. A source that is
missing or fails (no BlueZ, KDE Connect daemon not running...) is skipped.
"""
import json
import re
import subprocess
import sys

KINDS = {"headset": "headphones", "headphones": "headphones", "mouse": "mouse",
         "keyboard": "keyboard", "phone": "phone", "gaming_input": "other",
         "touchpad": "other", "tablet": "other"}
CHARGING_STATES = {"charging", "pending-charge", "fully-charged"}


def default_run(argv):
    return subprocess.run(argv, capture_output=True, text=True, check=True, timeout=5).stdout


def guess_kind(name, base):
    low = name.lower()
    if base in ("headphones", "other") and any(w in low for w in ("buds", "pods", "earbud")):
        return "earbuds"
    return base


def mac_of(text):
    m = re.search(r"dev_([0-9A-Fa-f]{2}(?:_[0-9A-Fa-f]{2}){5})", text)
    return m.group(1).upper() if m else None


def field(text, name):
    m = re.search(rf"^\s*{re.escape(name)}:\s*(.+?)\s*$", text, re.M)
    return m.group(1) if m else None


def from_upower(run):
    out = []
    for path in run(["upower", "-e"]).split():
        obj = path.rsplit("/", 1)[-1]
        prefix = next((p for p in ("battery_", *[k + "_" for k in KINDS]) if obj.startswith(p)), None)
        if prefix is None:
            continue
        try:
            info = run(["upower", "-i", path])
        except (OSError, subprocess.SubprocessError):
            continue
        pct = field(info, "percentage")
        if not pct or field(info, "present") == "no":
            continue
        if prefix == "battery_":
            if field(info, "power supply") != "yes":
                continue
            name, kind = "This computer", "laptop"
        else:
            name = field(info, "model") or obj
            kind = guess_kind(name, KINDS[prefix[:-1]])
        out.append({"id": "upower:" + obj, "name": name, "kind": kind,
                    "percent": round(float(pct.rstrip("%"))),
                    "charging": (field(info, "state") or "") in CHARGING_STATES,
                    "mac": mac_of(info.split("\n", 2)[0] + (field(info, "native-path") or ""))})
    return out


def from_bluez(run):
    raw = run(["busctl", "--json=short", "call", "org.bluez", "/",
               "org.freedesktop.DBus.ObjectManager", "GetManagedObjects"])
    objects = json.loads(raw)["data"][0]
    out = []
    for path, ifaces in objects.items():
        dev, bat = ifaces.get("org.bluez.Device1"), ifaces.get("org.bluez.Battery1")
        if not dev or not bat or not dev.get("Connected", {}).get("data"):
            continue
        name = dev.get("Alias", dev.get("Name", {})).get("data") or path
        icon = dev.get("Icon", {}).get("data", "")
        base = ("headphones" if icon.startswith("audio-head") else
                "mouse" if icon == "input-mouse" else
                "keyboard" if icon == "input-keyboard" else
                "phone" if icon == "phone" else "other")
        out.append({"id": "bluez:" + path.rsplit("/", 1)[-1], "name": name,
                    "kind": guess_kind(name, base), "percent": int(bat["Percentage"]["data"]),
                    "charging": False, "mac": mac_of(path)})
    return out


def busctl_values(text):
    return [json.loads(line)["data"] for line in text.splitlines() if line.strip()]


def from_kdeconnect(run):
    base = ["busctl", "--user", "--json=short"]
    ids = json.loads(run(base + ["call", "org.kde.kdeconnect", "/modules/kdeconnect",
                                 "org.kde.kdeconnect.daemon", "devices", "bb", "true", "true"]))["data"][0]
    out = []
    for dev_id in ids:
        path = f"/modules/kdeconnect/devices/{dev_id}"
        try:
            name, kind = busctl_values(run(base + ["get-property", "org.kde.kdeconnect", path,
                                                   "org.kde.kdeconnect.device", "name", "type"]))
            charge, charging = busctl_values(run(base + ["get-property", "org.kde.kdeconnect",
                                                         path + "/battery",
                                                         "org.kde.kdeconnect.device.battery",
                                                         "charge", "isCharging"]))
        except (OSError, subprocess.SubprocessError, ValueError, KeyError):
            continue
        if charge < 0:
            continue
        out.append({"id": "kdeconnect:" + dev_id, "name": name,
                    "kind": "phone" if kind in ("phone", "smartphone") else "other",
                    "percent": int(charge), "charging": bool(charging), "mac": None})
    return out


def collect(run=default_run):
    items = []
    for source in (from_upower, from_kdeconnect, from_bluez):
        try:
            items.extend(source(run))
        except (OSError, subprocess.SubprocessError, ValueError, KeyError, IndexError):
            continue
    seen_macs, result = set(), []
    for d in items:
        mac = d.pop("mac")
        if mac and mac in seen_macs:
            continue
        if mac:
            seen_macs.add(mac)
        result.append(d)
    rank = {"laptop": 0, "phone": 1}
    result.sort(key=lambda d: (rank.get(d["kind"], 2), d["name"].lower()))
    return result


if __name__ == "__main__":
    json.dump(collect(), sys.stdout)
    sys.stdout.write("\n")
