"""Split the nothing-widgets source into one Noctalia plugin per widget.

Noctalia's widget picker labels every [[desktop_widget]] with its plugin's
`name`, so each widget ships as its own plugin ("Nothing Clock (Digital)",
"Nothing Weather", ...). noctalia.state is scoped per plugin, so the widgets
that read the audio spectrum (widgets.json "relay") each carry their own
hidden audio-relay bar entry.

usage: split_plugins.py SRC_DIR WIDGETS_JSON OUT_DIR
Plugin directories are named nothing-<widget id>; ids are
<author>/nothing-<widget id>.
"""
import json
import re
import shutil
import sys
import tomllib
from pathlib import Path

SHARED = ["lib", "translations", "fonts", "render.py", "devices.py"]
BLOCK = re.compile(r"^\[\[(desktop_widget|widget)\]\]\s*$", re.M)


def blocks(manifest: str):
    """(header, {entry id: block text}) from a manifest's text."""
    starts = [m.start() for m in BLOCK.finditer(manifest)]
    header = manifest[: starts[0]] if starts else manifest
    out = {}
    for i, start in enumerate(starts):
        end = starts[i + 1] if i + 1 < len(starts) else len(manifest)
        text = manifest[start:end]
        # Comments that lead into the next block belong to it, not this one.
        text = re.sub(r"(\n#[^\n]*)+\n*$", "\n", text).rstrip() + "\n"
        entry_id = re.search(r'^id = "([^"]+)"', text, re.M).group(1)
        out[entry_id] = text
    return header, out


def set_key(header: str, key: str, value: str) -> str:
    line = f"{key} = {json.dumps(value)}"
    pattern = re.compile(rf"^{key} = .*$", re.M)
    if pattern.search(header):
        return pattern.sub(lambda _: line, header, count=1)
    return line + "\n" + header


def split(src: Path, spec: dict, out: Path) -> list[str]:
    header, entries = blocks((src / "plugin.toml").read_text())
    author = spec["author"]
    made = []
    for wid, name in spec["widgets"].items():
        if wid not in entries:
            raise SystemExit(f"widgets.json names unknown widget '{wid}'")
        dest = out / f"nothing-{wid}"
        dest.mkdir(parents=True)
        head = set_key(header, "id", f"{author}/nothing-{wid}")
        head = set_key(head, "name", name)
        body = [head.rstrip() + "\n", entries[wid]]
        entry_file = re.search(r'^entry = "([^"]+)"', entries[wid], re.M).group(1)
        files = [entry_file] + SHARED + spec.get("assets", {}).get(wid, [])
        if wid in spec.get("relay", []):
            body.append(entries["audio-relay"])
            files.append(re.search(r'^entry = "([^"]+)"', entries["audio-relay"], re.M).group(1))
        text = "\n".join(body)
        tomllib.loads(text)  # fail the build on a malformed manifest
        (dest / "plugin.toml").write_text(text)
        for rel in files:
            s, d = src / rel, dest / rel
            if not s.exists():
                continue
            d.parent.mkdir(parents=True, exist_ok=True)
            if s.is_dir():
                shutil.copytree(s, d)
            else:
                shutil.copy2(s, d)
        made.append(dest.name)
    return made


if __name__ == "__main__":
    src, spec, out = Path(sys.argv[1]), json.loads(Path(sys.argv[2]).read_text()), Path(sys.argv[3])
    for name in split(src, spec, out):
        print(name)
