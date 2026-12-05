"""claude-shared: share Claude Code state between NixOS and Windows.

Shared data lives on an NTFS drive both OSes mount. Windows is canonical:
its ~/.claude/{projects,skills,...} are junctions straight into the shared
dir (see bootstrap.ps1). Linux keeps ~/.claude on ext4 and points into the
shared dir with symlinks, translating Linux project keys
(-mnt-E-Drive-foo) to the Windows keys (E--foo) Claude uses there.

Subcommands:
  sync     full reconcile (run by home-manager activation and the timer)
  prepare  link the project for one directory (run by the claude wrapper)
  hook     SessionStart hook: prepare + skills + cross-OS install registry
  plugins  install plugins/marketplaces declared in shared.json or recorded
           in the registry but missing here, uninstall ones removed elsewhere
  removals show uninstalls held back as suspicious; --confirm spreads them,
           --restore treats them as an accident and brings the items back
  status   show what is linked where

Install registry: _sync/registry.jsonl is an append-only log every OS and
user adds to: an event when a plugin, marketplace or MCP server shows up,
and a removal event when something installed here last time is gone (a
skill, too). Replayed in order, the latest event wins: an uninstall anywhere
uninstalls it everywhere, a reinstall anywhere brings it back everywhere.
Per machine and user, _sync/state remembers what was here last time, which
is how an uninstall here is told apart from "never had it".

Sandboxes (claude-sandbox, CLAUDE_CONFIG_DIR elsewhere, CLAUDE_SHARED_OFF=1)
are left alone: nothing done there is recorded or shared.
"""
import argparse
import filecmp
import getpass
import hashlib
import json
import os
import platform
import re
import shutil
import signal
import subprocess
import sys
import time
from pathlib import Path

# Never move a directory a running session may still be appending to.
QUIET_SECONDS = 30 * 60
# Claude hashes project keys longer than this; we don't reproduce the hash.
MAX_KEY = 200
WINDOWS_ABS = re.compile(r"^[A-Za-z]:[\\/]")
# Commands that need a cmd /c shim on Windows (they are .cmd scripts there).
CMD_SHIMMED = {"npx", "bunx", "pnpm", "yarn", "npm"}
# A failed plugin install is retried at most this often.
RETRY_SECONDS = 24 * 60 * 60
# Marks a shared skill copied from a claude.ai account; holds the source.
ACCOUNT_MARKER = ".account-skill"
# What the registry tracks; "skill" only records removals and reinstalls.
KINDS = ("plugin", "marketplace", "mcp", "skill")
# More uninstalls than this at once are held until confirmed: a wiped or
# reset config looks exactly like "the user uninstalled everything".
MASS_REMOVAL = 10
# Removed shared skills stay in _sync/trash this long.
TRASH_DAYS = 30
# Claude-managed per account; never a user skill, even if shared.json is unreadable.
ALWAYS_EXCLUDE = {"synced"}
# Codex MCP settings with no Claude equivalent in ~/.claude.json: such a server stays Codex-only.
CODEX_ONLY_MCP_KEYS = {"bearer_token_env_var", "http_headers", "env_http_headers", "env_vars", "cwd"}
# More shared servers than this missing from Codex at once looks like a reset config, not uninstalls.
CODEX_MASS_REMOVAL = 3


def codex_mcp_args(spec, plugin_root):
    """`codex mcp add <name>` arguments for a Claude plugin's MCP server, or
    None when Codex can't express it. ${CLAUDE_PLUGIN_ROOT} becomes the
    plugin folder; the only header carried over is "Authorization: Bearer
    ${VAR}" (as --bearer-token-env-var, so no secret is ever written)."""
    if not isinstance(spec, dict):
        return None

    def resolve(text):
        text = str(text).replace("${CLAUDE_PLUGIN_ROOT}", str(plugin_root))
        return None if "${" in text else text
    if spec.get("url"):
        url = resolve(spec["url"])
        headers = spec.get("headers") or {}
        if url is None or set(headers) - {"Authorization"}:
            return None
        args = ["--url", url]
        if headers:
            match = re.fullmatch(r"Bearer \$\{([A-Za-z_][A-Za-z0-9_]*)\}", str(headers["Authorization"]).strip())
            if not match:
                return None
            args += ["--bearer-token-env-var", match.group(1)]
        return args
    if spec.get("command"):
        argv = [resolve(spec["command"]), *(resolve(a) for a in spec.get("args", []))]
        env = [(k, resolve(v)) for k, v in (spec.get("env") or {}).items()]
        if None in argv or any(v is None for _, v in env):
            return None
        return [arg for k, v in env for arg in ("--env", f"{k}={v}")] + ["--", *argv]
    return None


# Set on Windows: hook stderr is invisible there, so log to _sync/hook-windows.log.
LOG_FILE = None


def log(msg):
    if LOG_FILE:
        try:
            with open(LOG_FILE, "a", encoding="utf-8") as fh:
                fh.write(f"{time.strftime('%Y-%m-%dT%H:%M:%S')} {msg}\n")
            return
        except OSError:
            pass
    print(f"claude-shared: {msg}", file=sys.stderr)


def robocopy(src, dst, *flags):
    """robocopy without following junctions; exit codes >= 8 mean failure."""
    return subprocess.run(["robocopy", str(src), str(dst), *flags, "/XJ", "/R:1", "/W:1",
                           "/NFL", "/NDL", "/NJH", "/NJS", "/NP"], capture_output=True).returncode


def remove_tree(path):
    # rmdir /s removes junctions inside without following them.
    if os.name == "nt":
        subprocess.run(["cmd", "/d", "/c", "rmdir", "/s", "/q", str(path)], capture_output=True)
    else:
        shutil.rmtree(path, ignore_errors=True)


def detached():
    """Popen kwargs for a child that outlives this hook, with no console window."""
    if os.name == "nt":
        return {"creationflags": subprocess.CREATE_NEW_PROCESS_GROUP | subprocess.CREATE_NO_WINDOW}
    return {"start_new_session": True}


def is_link(path):
    """A symlink, or a Windows junction."""
    return path.is_symlink() or getattr(path, "is_junction", lambda: False)()


def sharing_off(claude_dir):
    """A sandbox (claude-sandbox) or a session with sharing turned off."""
    if os.environ.get("CLAUDE_SHARED_OFF") == "1":
        return True
    config = os.environ.get("CLAUDE_CONFIG_DIR")
    return bool(config) and os.path.realpath(os.path.expanduser(config)) != os.path.realpath(claude_dir)


def encode(path):
    """Claude Code's project key: every non-alphanumeric char becomes '-'."""
    return re.sub(r"[^a-zA-Z0-9]", "-", path)


def find_ci(parent, name):
    """Windows may have created e--foo for E--foo; NTFS treats them as one."""
    exact = parent / name
    if exact.exists():
        return exact
    if parent.is_dir():
        for child in parent.iterdir():
            if child.name.lower() == name.lower():
                return child
    return exact


def recently_active(path):
    cutoff = time.time() - QUIET_SECONDS
    for root, _dirs, files in os.walk(path):
        for f in files:
            try:
                if os.lstat(os.path.join(root, f)).st_mtime > cutoff:
                    return True
            except OSError:
                pass
    return False


def move_file(src, dst):
    # copyfile only: ntfs3 rejects chmod/utime, so no copystat.
    try:
        os.rename(src, dst)
    except OSError:
        shutil.copyfile(src, dst)
        os.unlink(src)


def merge_move(src, dst):
    """Move src's contents into dst without overwriting. Returns leftovers."""
    dst.mkdir(parents=True, exist_ok=True)
    left = 0
    for item in list(src.iterdir()):
        target = find_ci(dst, item.name)
        if item.is_symlink():
            left += 1
        elif item.is_dir():
            left += merge_move(item, target)
            if not any(item.iterdir()):
                item.rmdir()
        elif not target.exists():
            move_file(item, target)
        elif target.is_file() and filecmp.cmp(item, target, shallow=False):
            item.unlink()
        else:
            left += 1
    return left


def copy_tree(src, dst):
    for root, _dirs, files in os.walk(src, followlinks=True):
        out = dst / os.path.relpath(root, src)
        out.mkdir(parents=True, exist_ok=True)
        for f in files:
            shutil.copyfile(os.path.join(root, f), out / f)


def read_json(path):
    try:
        data = json.loads(Path(path).read_text(encoding="utf-8"))
    except (OSError, ValueError):
        return {}
    return data if isinstance(data, dict) else {}


def read_json_or_none(path, key=None):
    """Like read_json, but None when the file (or its key) is missing or
    unreadable, so a broken config never reads as "everything uninstalled"."""
    try:
        data = json.loads(Path(path).read_text(encoding="utf-8"))
    except (OSError, ValueError):
        return None
    if not isinstance(data, dict):
        return None
    if key is None:
        return data
    return data[key] if isinstance(data.get(key), dict) else None


def write_json(path, data):
    """Replace path in one step. A private temp name per writer, flushed to
    disk first: a run killed half way (window closed, power cut) leaves the
    old file whole, and two hooks never write the same temp file."""
    tmp = Path(f"{path}.tmp-{os.getpid()}-{os.urandom(4).hex()}")
    try:
        fd = os.open(tmp, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o644)
        with os.fdopen(fd, "w", encoding="utf-8") as fh:
            fh.write(json.dumps(data, indent=2) + "\n")
            fh.flush()
            os.fsync(fh.fileno())
        os.replace(tmp, path)
    finally:
        if tmp.exists():
            tmp.unlink()


def ignore_interrupts():
    """Hooks run while the user quits: Ctrl+C (pressed twice to leave), /quit
    and Ctrl+Break reach the hook too, because it shares the terminal. A hook
    must finish, so it ignores them. Windows: also SetConsoleCtrlHandler, which
    the console honours for Ctrl+C even where Python's handler is not reached.
    Background children (Drive push, plugin installs) are detached already."""
    for name in ("SIGINT", "SIGBREAK"):
        number = getattr(signal, name, None)
        if number is not None:
            try:
                signal.signal(number, signal.SIG_IGN)
            except (ValueError, OSError):
                pass
    if os.name == "nt":
        try:
            import ctypes
            ctypes.windll.kernel32.SetConsoleCtrlHandler(None, True)
        except (AttributeError, OSError):
            pass


def session_cwd(project_dir):
    """The cwd recorded in a project's newest session transcript."""
    jsonls = sorted(project_dir.glob("*.jsonl"), key=lambda p: p.stat().st_mtime, reverse=True)
    for jsonl in jsonls:
        try:
            with open(jsonl, encoding="utf-8") as fh:
                for i, line in enumerate(fh):
                    if i > 50:
                        break
                    try:
                        cwd = json.loads(line).get("cwd")
                    except (ValueError, AttributeError):
                        continue
                    if cwd:
                        return cwd
        except OSError:
            continue
    return None


class Shared:
    def __init__(self, args):
        self.claude = Path(args.claude_dir).expanduser()
        self.home = Path(args.home).expanduser()
        self.root = Path(args.shared)
        self.mounts = {}
        for spec in args.map:
            mountpoint, letter = spec.rsplit("=", 1)
            self.mounts[os.path.normpath(mountpoint)] = letter.upper()
        self.manifest = json.loads(Path(args.manifest).read_text(encoding="utf-8"))
        self.hook_command = args.hook_command
        self.skill_updater = args.skill_updater
        # "linux" or "windows": the registry/state key for this side.
        self.os = args.os
        user = os.environ.get("USERNAME") if self.os == "windows" else None
        self.who = f"{self.os}:{user or getpass.getuser()}"
        stamp = time.strftime("%Y%m%d-%H%M%S")
        self.backup = self.claude / "backups" / f"pre-shared-{stamp}"
        # Lines main() adds to the session's context after a SessionStart hook.
        self.notices = []

    # ── path translation ────────────────────────────────────────────────
    def mount_of(self, path):
        for mountpoint in self.mounts:
            if path == mountpoint or path.startswith(mountpoint + "/"):
                return mountpoint
        return None

    def to_windows(self, path):
        mountpoint = self.mount_of(path)
        if mountpoint is None:
            return None
        rest = path[len(mountpoint):].strip("/")
        return self.mounts[mountpoint] + ":\\" + rest.replace("/", "\\")

    def from_windows(self, wpath):
        m = re.match(r"^([A-Za-z]):[\\/]?(.*)$", wpath)
        if not m:
            return None
        letter, rest = m.group(1).upper(), m.group(2).replace("\\", "/").strip("/")
        for mountpoint, mapped in self.mounts.items():
            if mapped == letter:
                return mountpoint + ("/" + rest if rest else "")
        return None

    # ── safety ──────────────────────────────────────────────────────────
    def healthy(self):
        mountpoint = self.mount_of(str(self.root))
        if mountpoint is None:
            return True
        if not os.path.ismount(mountpoint):
            log(f"{mountpoint} is not mounted; sessions stay local this time.")
            return False
        if os.statvfs(mountpoint).f_flag & os.ST_RDONLY:
            log(f"{mountpoint} is read-only (Windows Fast Startup/hibernation?); sessions stay local.")
            return False
        return True

    def stash(self, path, label):
        """Park whatever merge_move could not place, instead of deleting it."""
        if path.is_dir() and not any(path.iterdir()):
            path.rmdir()
            return
        dest = self.backup / label
        dest.parent.mkdir(parents=True, exist_ok=True)
        shutil.move(str(path), str(dest))
        log(f"kept conflicting leftovers of {path} in {dest}")

    def link(self, local, target):
        if local.is_symlink():
            if os.readlink(local) == str(target):
                return
            local.unlink()
        local.symlink_to(target)

    def adopt(self, local, target, label):
        """Move a real local dir into the shared target and link it back."""
        if recently_active(local):
            log(f"skipping {local}: used in the last {QUIET_SECONDS // 60} min")
            return
        merge_move(local, target)
        self.stash(local, label)
        self.link(local, target)
        log(f"shared {local} -> {target}")

    # ── settings ────────────────────────────────────────────────────────
    def effective_settings(self):
        """Shared settings with the Linux-only block layered on top."""
        overrides = {**self.manifest.get("settings", {})}
        for key, value in self.manifest.get("linuxSettings", {}).items():
            if isinstance(value, dict) and isinstance(overrides.get(key), dict):
                overrides[key] = {**overrides[key], **value}
            elif not key.startswith("_"):
                overrides[key] = value
        # Declared in shared.json but uninstalled somewhere: stays uninstalled.
        _wanted, removed = self.read_registry()
        for key, kind in (("enabledPlugins", "plugin"), ("extraKnownMarketplaces", "marketplace")):
            if isinstance(overrides.get(key), dict):
                overrides[key] = {k: v for k, v in overrides[key].items() if k not in removed.get(kind, ())}
        return overrides

    def merge_settings(self):
        path = self.claude / "settings.json"
        data = read_json(path)
        for key, value in self.effective_settings().items():
            if isinstance(value, dict) and isinstance(data.get(key), dict):
                data[key].update(value)
            else:
                data[key] = value
        if self.hook_command:
            # Runs however claude is launched (headroom wrap, IDE, desktop).
            # SessionEnd: Drive backup (drive_push).
            for event in ("SessionStart", "SessionEnd"):
                groups = data.setdefault("hooks", {}).setdefault(event, [])
                groups[:] = [g for g in groups if not any(
                    "claude-shared" in h.get("command", "") for h in g.get("hooks", []))]
                groups.append({"hooks": [{"type": "command", "command": self.hook_command, "timeout": 30}]})
        write_json(path, data)

    def merge_mcp(self):
        """Add this OS's variant of each shared MCP server to ~/.claude.json."""
        _registry, removed = self.read_registry()
        wanted = {name: spec["linux"] for name, spec in self.manifest.get("mcpServers", {}).items()
                  if isinstance(spec, dict) and "linux" in spec and name not in removed.get("mcp", ())}
        if not wanted:
            return
        path = self.home / ".claude.json"
        data = read_json(path)
        servers = data.setdefault("mcpServers", {})
        if all(servers.get(name) == spec for name, spec in wanted.items()):
            return
        servers.update(wanted)
        write_json(path, data)

    # ── plugins ─────────────────────────────────────────────────────────
    def missing(self):
        """Marketplaces and plugins wanted here (shared.json + registry) but absent."""
        markets, plugins = {}, []
        if self.os == "linux":  # Windows gets shared.json settings from bootstrap.ps1
            settings = self.effective_settings()
            markets = {name: spec.get("source", {}) for name, spec in settings.get("extraKnownMarketplaces", {}).items()}
            plugins = [p for p, on in settings.get("enabledPlugins", {}).items() if on]
        wanted, _removed = self.read_registry()
        for name, specs in wanted.get("marketplace", {}).items():
            source = dict(specs.get(self.os) or next(iter(specs.values())))
            if source.get("source") == "directory":
                path = source.get("path", "")
                if self.os == "linux" and WINDOWS_ABS.match(path):
                    path = self.from_windows(path)
                source["path"] = self.marketplace_dir(name, path)
                if not source["path"]:
                    continue  # its folder is on a drive or in a home this user cannot see
            markets.setdefault(name, source)
        plugins += [p for p in wanted.get("plugin", {}) if p not in plugins]
        known = read_json(self.claude / "plugins" / "known_marketplaces.json")
        installed = read_json(self.claude / "plugins" / "installed_plugins.json").get("plugins", {})
        failed = self.read_state().get("failed", {})
        recent = {k for k, at in failed.items() if time.time() - at < RETRY_SECONDS}
        markets = {n: s for n, s in markets.items() if n not in known and n not in recent}
        plugins = [p for p in plugins if p not in installed and p not in recent
                   and p.split("@")[-1] in set(known) | set(markets)]
        return markets, plugins

    def marketplace_dir(self, name, path):
        """Where a folder marketplace is here: its recorded path when that
        exists, else the copy the Drive sync keeps in the store."""
        if path and os.path.isdir(path):
            return path
        kept = self.root / "marketplaces" / name
        return str(kept) if kept.is_dir() else None

    def unwanted(self):
        """Plugins and marketplaces installed here that were uninstalled
        elsewhere. Only ones this machine already had: one installed since
        is a reinstall, which the next hook records instead."""
        _wanted, removed = self.read_registry()
        state = self.read_state()
        seen = state.get("seen")
        if not isinstance(seen, dict):
            return [], []
        failed = state.get("failed", {})
        recent = {k for k, at in failed.items() if time.time() - at < RETRY_SECONDS}
        result = []
        for kind, path in (("plugin", "installed_plugins.json"), ("marketplace", "known_marketplaces.json")):
            data = read_json(self.claude / "plugins" / path)
            here = data.get("plugins", {}) if kind == "plugin" else data
            result.append([i for i in here if i in removed.get(kind, ()) and i in seen.get(kind, ())
                           and f"uninstall:{i}" not in recent])
        return result[0], result[1]

    def plugins(self, claude_bin):
        """settings.json only declares plugins; Claude installs nothing by itself."""
        claude_bin = shutil.which(claude_bin) or claude_bin  # finds claude.cmd on Windows
        markets, plugins = self.missing()
        failed = []
        gone_plugins, gone_markets = self.unwanted()
        for plugin in gone_plugins:
            log(f"uninstalling plugin {plugin} (uninstalled on another OS or user)")
            if subprocess.run([claude_bin, "plugin", "uninstall", "--scope", "user", plugin], check=False).returncode:
                failed.append(f"uninstall:{plugin}")
        for name in gone_markets:
            log(f"removing marketplace {name} (removed on another OS or user)")
            if subprocess.run([claude_bin, "plugin", "marketplace", "remove", name], check=False).returncode:
                failed.append(f"uninstall:{name}")
        for name, source in markets.items():
            ref = source.get("repo") or source.get("path") or source.get("url")
            if not ref:
                continue
            log(f"adding marketplace {name} ({ref})")
            if subprocess.run([claude_bin, "plugin", "marketplace", "add", ref], check=False).returncode:
                failed.append(name)
        for plugin in plugins:
            log(f"installing plugin {plugin}")
            if subprocess.run([claude_bin, "plugin", "install", "--scope", "user", plugin], check=False).returncode:
                failed.append(plugin)
        state = self.read_state()
        state["failed"] = {k: at for k, at in state.get("failed", {}).items()
                           if time.time() - at < RETRY_SECONDS}
        for item in failed:
            log(f"{item} failed; retrying in {RETRY_SECONDS // 3600}h")
            state["failed"][item] = time.time()
        self.write_state(state)
        self.sync_codex_mcp()

    # ── cross-OS install registry (_sync/registry.jsonl) ────────────────
    def registry_log(self):
        return self.root / "_sync" / "registry.jsonl"

    def read_registry(self):
        """(wanted, removed), replaying the log in order.

        wanted is {kind: {id: {os: spec}}}; removed is {kind: set of ids}
        whose latest event is a removal. A later add (a reinstall anywhere)
        takes an item off removed again."""
        wanted, removed = {}, {}
        try:
            lines = self.registry_log().read_text(encoding="utf-8").splitlines()
        except OSError:
            return wanted, removed
        for line in lines:
            try:
                event = json.loads(line)
                kind, item_id = event["kind"], event["id"]
                if event.get("removed"):
                    wanted.get(kind, {}).pop(item_id, None)
                    removed.setdefault(kind, set()).add(item_id)
                else:
                    wanted.setdefault(kind, {}).setdefault(item_id, {})[event["os"]] = event.get("spec", {})
                    removed.get(kind, set()).discard(item_id)
            except (ValueError, KeyError, TypeError, AttributeError):
                continue  # half-written line from an interrupted append
        return wanted, removed

    def append_events(self, events):
        if not events:
            return
        path = self.registry_log()
        path.parent.mkdir(parents=True, exist_ok=True)
        # A power cut mid-append can leave a last line without its newline;
        # start on a fresh line so only that one event is lost (and it is
        # re-recorded next run, since it never parsed).
        sep = ""
        if path.exists() and path.stat().st_size:
            with open(path, "rb") as fh:
                fh.seek(-1, os.SEEK_END)
                sep = "" if fh.read(1) == b"\n" else "\n"
        with open(path, "a", encoding="utf-8") as fh:
            fh.write(sep + "\n".join(json.dumps(e) for e in events) + "\n")

    def installed_here(self):
        """{kind: {id: spec}}; a kind is None when its config can't be read."""
        plugins_dir = self.claude / "plugins"
        known = read_json_or_none(plugins_dir / "known_marketplaces.json")
        markets = None
        if known is not None:
            markets = {}
            for name, spec in known.items():
                source = dict(spec.get("source", {})) if isinstance(spec, dict) else {}
                if self.os == "linux" and source.get("source") == "directory":
                    # Registry paths are in Windows form; Linux-only dirs can't be shared.
                    source["path"] = self.to_windows(source.get("path", ""))
                    if not source["path"]:
                        continue
                markets[name] = source
        installed = read_json_or_none(plugins_dir / "installed_plugins.json", "plugins")
        return {
            "plugin": None if installed is None else {p: {} for p in installed},
            "marketplace": markets,
            "mcp": read_json_or_none(self.home / ".claude.json", "mcpServers"),
            "skill": self.skills_here(),
        }

    def skills_here(self):
        """Skill names in ~/.claude/skills. One skill-update is swapping
        (its folder is briefly gone) still counts as here. On Windows
        ~/.claude/skills is a junction to the shared dir, so that is read."""
        exclude = set(self.manifest.get("perEntryExclude", [])) | ALWAYS_EXCLUDE
        if self.os == "windows":
            local_dir = self.root / "skills"
            if not local_dir.is_dir():
                return None
            names = {e.name for e in local_dir.iterdir() if e.is_dir() and not e.name.startswith(".")
                     and e.name not in exclude and not e.name.endswith(".materializing")}
        else:
            local_dir = self.claude / "skills"
            if local_dir.is_symlink() or not local_dir.is_dir():
                return None
            names = {e.name for e in local_dir.iterdir()
                     if not e.name.startswith(".") and e.name not in exclude and (e.is_symlink() or e.is_dir())}
        names |= {p.name[len("swap-"):-len(".json")] for p in (self.root / "_sync" / "tmp").glob("swap-*.json")}
        return {n: {} for n in names}

    def sync_removals(self, mode=None):
        """Spread uninstalls, then record what is installed here.

        Gone since last time = uninstalled here: recorded as removed for
        every OS and user. Removed elsewhere and still here = uninstalled
        here too (MCP servers and skills now, plugins by `plugins` in the
        background). mode "confirm" lets a held mass removal through;
        "restore" drops it, so the items are reinstalled/relinked instead."""
        wanted, removed = self.read_registry()
        current = self.installed_here()
        state = self.read_state()
        seen = state.get("seen") if isinstance(state.get("seen"), dict) else None
        held_before = state.get("held", {}) if isinstance(state.get("held"), dict) else {}
        stamp = time.strftime("%Y-%m-%dT%H:%M:%S")
        events, record, new_seen, held = [], {}, {}, {}
        drop_mcp, drop_skills = [], []
        for kind in KINDS:
            here = current[kind]
            if here is None:  # unreadable right now: change nothing
                if seen and kind in seen:
                    new_seen[kind] = seen[kind]
                if kind in held_before:
                    held[kind] = held_before[kind]
                continue
            # First run here (or for this kind): nothing counts as uninstalled.
            before = set(seen[kind]) if seen and kind in seen else set(here)
            if mode == "restore":
                before -= set(held_before.get(kind, ()))
            gone = sorted(before - set(here) - removed.get(kind, set()))
            if gone and mode != "confirm" and (len(gone) > MASS_REMOVAL or (len(before) >= 4 and not here)):
                held[kind] = gone
                if gone != held_before.get(kind):
                    log(f"{len(gone)} {kind}(s) disappeared at once; NOT spreading that to other OSes/users. "
                        f"If you meant it: claude-shared removals --confirm (undo: --restore)")
            else:
                for item_id in gone:
                    events.append({"at": stamp, "by": self.who, "kind": kind, "id": item_id, "removed": True})
                    wanted.get(kind, {}).pop(item_id, None)
                    removed.setdefault(kind, set()).add(item_id)
                    log(f"{kind} {item_id} uninstalled here; removing it on every OS and user")
            if kind == "skill":
                # Also finishes a removal a crash interrupted.
                drop_skills += [n for n in before - set(here) if n in removed.get(kind, ())]
            stale = set(here) & before & removed.get(kind, set())
            if kind == "mcp":
                drop_mcp = sorted(stale)
            elif kind == "skill":
                drop_skills += sorted(stale)
            keep = set(here) - stale if kind in ("mcp", "skill") else set(here)
            new_seen[kind] = sorted(keep | set(held.get(kind, ())))
            if kind == "skill":
                # Only reinstalls of a removed skill need an event.
                record[kind] = {n: {} for n in set(here) - before if n in removed.get(kind, ())}
            else:
                record[kind] = {i: spec for i, spec in here.items() if i not in stale}
        for kind, items in record.items():
            for item_id, spec in items.items():
                if wanted.get(kind, {}).get(item_id, {}).get(self.os) != spec:
                    events.append({"at": stamp, "by": self.who, "os": self.os, "kind": kind, "id": item_id, "spec": spec})
        # Log first: if the power goes now, the next run finishes the job.
        self.append_events(events)
        if drop_mcp:
            path = self.home / ".claude.json"
            data = read_json_or_none(path)
            if data is not None and isinstance(data.get("mcpServers"), dict):
                for name in drop_mcp:
                    data["mcpServers"].pop(name, None)
                write_json(path, data)
                log(f"removed MCP servers uninstalled elsewhere: {', '.join(drop_mcp)}")
        for name in sorted(set(drop_skills)):
            self.remove_skill(name)
        state = self.read_state()
        state["seen"] = new_seen
        state["held"] = held
        self.write_state(state)

    def remove_skill(self, name):
        local = self.claude / "skills" / name
        if self.os == "windows":
            pass  # ~/.claude/skills is the shared dir itself; trashing below is enough
        elif local.is_symlink():
            local.unlink()
        elif local.is_dir():
            self.stash(local, f"skills/{name}")
        shared = find_ci(self.root / "skills", name)
        if shared.exists() and not shared.is_symlink():
            # Same drive: a rename, so a power cut leaves it in one place or the other.
            trash = self.root / "_sync" / "trash" / "skills" / f"{shared.name}@{time.strftime('%Y%m%d-%H%M%S')}"
            trash.parent.mkdir(parents=True, exist_ok=True)
            os.rename(shared, trash)
            log(f"skill {name} removed everywhere; kept in {trash} for {TRASH_DAYS} days")

    def purge_trash(self):
        cutoff = time.time() - TRASH_DAYS * 86400
        trash = self.root / "_sync" / "trash"
        # Sessions deleted elsewhere wait in trash/sessions/<project>/ (drive_sync.set_sessions_aside).
        for entry in [*(trash / "skills").glob("*@*"), *(trash / "sessions").glob("*/*@*")]:
            try:
                at = time.mktime(time.strptime(entry.name.rsplit("@", 1)[1], "%Y%m%d-%H%M%S"))
            except ValueError:
                continue
            if at < cutoff:
                if entry.is_file() and not is_link(entry):
                    entry.unlink()  # a session transcript
                else:
                    remove_tree(entry)

    def removals(self, mode):
        if mode:
            self.sync_removals(mode)
            if mode == "restore" and self.os == "linux":
                self.link_shared_entries()
        held = self.read_state().get("held") or {}
        if not any(held.values()):
            print("no uninstalls are held")
        for kind, items in held.items():
            print(f"held {kind}: {', '.join(items)}")

    # Per machine and user: what failed or can't run here, so it is
    # reported once instead of on every session.
    def state_file(self):
        return self.root / "_sync" / "state" / f"{self.who.replace(':', '-')}.json"

    def read_state(self):
        return read_json(self.state_file())

    def write_state(self, data):
        self.state_file().parent.mkdir(parents=True, exist_ok=True)
        write_json(self.state_file(), data)

    @staticmethod
    def linux_server(spec):
        """A Windows MCP entry rewritten for Linux, or None if it can't run here."""
        if "url" in spec:
            return spec
        spec = json.loads(json.dumps(spec))
        args = list(spec.get("args", []))
        if str(spec.get("command", "")).lower() in ("cmd", "cmd.exe") and args[:1] == ["/c"] and len(args) > 1:
            spec["command"], spec["args"] = args[1], args[2:]
        command = str(spec.get("command", ""))
        if not command or "\\" in command or "/" in command or command.lower().endswith(".exe"):
            return None
        if any(WINDOWS_ABS.match(str(a)) for a in spec.get("args", [])) or not shutil.which(command):
            return None
        return spec

    @staticmethod
    def windows_server(spec):
        """A NixOS MCP entry rewritten for Windows, or None if it can't run here."""
        if "url" in spec:
            return spec
        command = str(spec.get("command", ""))
        if not command or "\\" in command or "/" in command:
            return None
        if any(re.match(r"^/(mnt|home|nix|run|etc)/", str(a)) for a in spec.get("args", [])) or not shutil.which(command):
            return None
        spec = json.loads(json.dumps(spec))
        if command in CMD_SHIMMED:
            spec["command"], spec["args"] = "cmd", ["/c", command] + list(spec.get("args", []))
        return spec

    def runnable(self, spec):
        """The spec as it can start here, or None.

        The registry keeps one spec per OS, not per user, and a spec may name
        a file in the home of whoever recorded it
        (C:\\Users\\a\\.local\\bin\\tool.exe). Such a path is looked for
        under this user's home, then by name on PATH."""
        if not isinstance(spec, dict):
            return None
        if "url" in spec:
            return spec
        command = str(spec.get("command", ""))
        if not command:
            return None
        if "\\" not in command and "/" not in command:
            return spec if shutil.which(command) else None
        if os.path.exists(command):
            return spec
        spec = json.loads(json.dumps(spec))
        in_home = re.match(r"^(?:[A-Za-z]:[\\/]Users[\\/][^\\/]+|/home/[^/]+)[\\/](.+)$", command)
        if in_home:
            mine = self.home.joinpath(*re.split(r"[\\/]", in_home.group(1)))
            if mine.exists():
                spec["command"] = str(mine)
                return spec
        name = re.sub(r"\.(exe|cmd|bat)$", "", re.split(r"[\\/]", command)[-1], flags=re.I)
        found = shutil.which(name)
        if not found:
            return None
        if self.os == "windows" and found.lower().endswith((".cmd", ".bat")):
            spec["command"], spec["args"] = "cmd", ["/c", name] + list(spec.get("args", []))
        else:
            spec["command"] = name
        return spec

    def import_mcp(self):
        """Add MCP servers recorded elsewhere that are missing here, when they can run here."""
        wanted = self.read_registry()[0].get("mcp", {})
        if not wanted:
            return
        path = self.home / ".claude.json"
        data = read_json_or_none(path)
        if data is None:
            return  # unreadable right now: never replace it with a near-empty file
        servers = data.setdefault("mcpServers", {})
        state = self.read_state()
        reported = set(state.get("mcpUnsupported", []))
        added, unsupported = [], []
        for name, specs in wanted.items():
            if name in servers:
                continue
            convert = self.windows_server if self.os == "windows" else self.linux_server
            declared = self.manifest.get("mcpServers", {}).get(name)
            declared = declared.get(self.os) if isinstance(declared, dict) else None
            # What this OS runs (if it can start for this user), then what
            # shared.json declares for this OS, then another OS's spec rewritten.
            converted = self.runnable(specs.get(self.os)) or self.runnable(declared) or next(
                (c for c in map(convert, specs.values()) if c is not None), None)
            if converted is None:
                unsupported.append(name)
                continue
            servers[name] = converted
            added.append(name)
        if added:
            write_json(path, data)
            log(f"added MCP servers from the registry: {', '.join(added)}")
        for name in sorted(set(unsupported) - reported):
            log(f"MCP server {name} can't run here; add a '{self.os}' entry for it in shared.json")
        if set(unsupported) != reported:
            state["mcpUnsupported"] = sorted(unsupported)
            self.write_state(state)

    # ── Codex (CLI and desktop app share ~/.codex) ──────────────────────
    def codex_config(self):
        """~/.codex/config.toml parsed; None when missing or unreadable."""
        path = self.home / ".codex" / "config.toml"
        if not path.is_file():
            return None
        try:
            import tomllib
            data = tomllib.loads(path.read_text(encoding="utf-8"))
        except (OSError, ValueError, ImportError):
            return None
        return data if isinstance(data, dict) else None

    def codex_server_specs(self):
        """{name: spec} of Codex's MCP servers; None when unreadable."""
        config = self.codex_config()
        servers = None if config is None else config.get("mcp_servers", {})
        return servers if isinstance(servers, dict) else None

    def codex_servers(self):
        """MCP server names in ~/.codex/config.toml; None when unreadable."""
        servers = self.codex_server_specs()
        return None if servers is None else set(servers)

    @staticmethod
    def claude_server(spec):
        """A Codex MCP entry as Claude writes it, or None when it can't be
        carried over as is (auth headers or env passthrough are per-agent)."""
        if not isinstance(spec, dict) or spec.get("enabled") is False:
            return None
        if CODEX_ONLY_MCP_KEYS & set(spec):
            return None
        if spec.get("url"):
            return {"type": "http", "url": spec["url"]}
        if not spec.get("command"):
            return None
        out = {"command": spec["command"], "args": [str(a) for a in spec.get("args", [])]}
        if spec.get("env"):
            out["env"] = {str(k): str(v) for k, v in spec["env"].items()}
        return out

    def import_codex_mcp(self):
        """Two-way MCP. A server only Codex has goes into ~/.claude.json, and
        sync_removals then records it for every OS and user. A shared server
        removed in Codex is removed in Claude, so that removal spreads too.
        Both are then in codexMcp: removals elsewhere leave Codex as well."""
        codex = self.codex_server_specs()
        path = self.home / ".claude.json"
        data = read_json_or_none(path) if path.exists() else {}
        if codex is None or data is None:
            return
        servers = data.setdefault("mcpServers", {})
        if not isinstance(servers, dict):
            return
        state = self.read_state()
        ours = set(state.get("codexMcp", []))
        seen = set((state.get("seen") or {}).get("mcp", [])) if isinstance(state.get("seen"), dict) else set()
        removed = self.read_registry()[1].get("mcp", set())
        changed = False
        gone = sorted(n for n in ours if n not in codex)
        if len(gone) > CODEX_MASS_REMOVAL:
            if state.get("codexMcpHeld") != gone:
                log(f"{len(gone)} shared MCP servers vanished from Codex at once; not removing them from Claude")
                state["codexMcpHeld"] = gone
                self.write_state(state)
            gone = []
        for name in gone:
            ours.discard(name)
            if servers.pop(name, None) is not None:
                changed = True
                log(f"MCP server {name} removed in Codex; removing it on every OS and user")
        unsupported = set(state.get("codexMcpUnsupported", [])) - set(state.get("codexPluginMcp", []))
        for name, spec in codex.items():
            if name in servers or name in seen or name in removed or name in state.get("codexPluginMcp", []):
                continue  # Claude has it (maybe through a plugin), had it, or it was uninstalled somewhere
            converted = self.claude_server(spec)
            if converted is None:
                if name not in unsupported and (not isinstance(spec, dict) or spec.get("enabled") is not False):
                    log(f"MCP server {name} stays Codex-only: its auth or env settings don't carry over to Claude")
                unsupported.add(name)
                continue
            servers[name] = converted
            ours.add(name)
            changed = True
            log(f"MCP server {name} from Codex added to Claude")
        if changed:
            write_json(path, data)
        state = self.read_state()
        state["codexMcp"] = sorted(ours)
        state["codexMcpUnsupported"] = sorted(unsupported)
        self.write_state(state)

    def codex_hook_notices(self):
        """Codex runs a plugin's hooks only after /hooks approval of its exact
        content, so an update silently switches them off (claude-mem stopped
        recording Codex sessions that way). Approving stays with the user;
        this only says when it is needed: the plugin's version moved while
        its trusted hook hashes did not."""
        config = self.codex_config()
        if config is None:
            return []
        hooks = (config.get("hooks") or {}).get("state") or {}
        state = self.read_state()
        known = state.get("codexHooks", {}) if isinstance(state.get("codexHooks"), dict) else {}
        notes, current = [], {}
        for plugin, opts in (config.get("plugins") or {}).items():
            if not isinstance(opts, dict) or not opts.get("enabled"):
                continue
            trusted = sorted(str(v.get("trusted_hash", "")) for k, v in hooks.items()
                             if k.startswith(plugin + ":") and isinstance(v, dict))
            version = self.codex_plugin_version(config, plugin)
            # claude-mem 15.18+ bundles no hooks (its old trust entries linger): nothing to approve.
            if not trusted or version is None or not self.codex_plugin_version(config, plugin, hooks=True):
                continue
            trust = hashlib.sha256("\n".join(trusted).encode()).hexdigest()[:16]
            before = known.get(plugin)
            if isinstance(before, dict) and before.get("version") != version and before.get("trust") == trust:
                notes.append(f"AgentSync: Codex plugin {plugin.split('@')[0]} {before.get('version')} -> {version}: "
                             "its hooks stay off until the user runs /hooks in Codex and approves them.")
                current[plugin] = before  # keep asking until approved
            else:
                current[plugin] = {"version": version, "trust": trust}
        user_notes, user_current = self.codex_user_hook_notices(hooks, state.get("codexUserHooks"))
        notes += user_notes
        if current != known or user_current != state.get("codexUserHooks"):
            state["codexHooks"] = current
            state["codexUserHooks"] = user_current
            self.write_state(state)
        for note in notes:
            log(note)
        return notes

    def codex_user_hook_notices(self, trust_state, known):
        """Hooks in ~/.codex/hooks.json (where claude-mem 15.18+ puts its Codex
        hooks). Codex keys their approval "<file path>:<event>:<group>:<hook>"
        and stores only trusted_hash, so a hook needs /hooks when it has no
        entry, or when its definition changed while its trusted_hash did not.
        Returns (notices, {key: {"def": hash, "trust": trusted_hash}})."""
        path = self.home / ".codex" / "hooks.json"
        hooks = read_json(path).get("hooks") if path.is_file() else None
        if not isinstance(hooks, dict):
            return [], {}
        known = known if isinstance(known, dict) else {}
        trusted = {}
        for key, value in trust_state.items():
            parts = key.rsplit(":", 3)  # the file path itself may hold a drive colon
            if len(parts) == 4 and os.path.normcase(parts[0]) == os.path.normcase(str(path)) \
                    and isinstance(value, dict):
                trusted[":".join(parts[1:])] = str(value.get("trusted_hash", ""))
        pending, current = [], {}
        for event, groups in hooks.items():
            snake = re.sub(r"(?<!^)(?=[A-Z])", "_", event).lower()
            for gi, group in enumerate(groups if isinstance(groups, list) else []):
                handlers = group.get("hooks") if isinstance(group, dict) else None
                for hi, handler in enumerate(handlers if isinstance(handlers, list) else []):
                    key = f"{snake}:{gi}:{hi}"
                    definition = hashlib.sha256(json.dumps([group.get("matcher"), handler],
                                                           sort_keys=True).encode()).hexdigest()[:16]
                    trust = trusted.get(key)
                    before = known.get(key) if isinstance(known.get(key), dict) else None
                    if trust is None:
                        pending.append(event)
                    elif before and before.get("def") != definition and before.get("trust") == trust:
                        pending.append(event)
                        current[key] = before  # keep asking until approved
                    else:
                        current[key] = {"def": definition, "trust": trust}
        notes = []
        count = len(pending)
        if count:
            what = ", ".join(sorted(set(pending)))
            notes.append(f"AgentSync: {count} hook{'s' if count > 1 else ''} in ~/.codex/hooks.json "
                         f"({what}) {'are' if count > 1 else 'is'} new or changed and "
                         f"{'stay' if count > 1 else 'stays'} off until the user "
                         "runs /hooks in Codex and approves them.")
        return notes, current

    def codex_plugin_version(self, config, plugin, hooks=False):
        """Version of plugin "name@marketplace" in its local marketplace folder.
        With hooks=True: whether its manifest's hooks file declares any hook."""
        name, _, market = plugin.partition("@")
        source = ((config.get("marketplaces") or {}).get(market) or {})
        if source.get("source_type") != "local" or not source.get("source"):
            return None
        folder = Path(str(source["source"]).removeprefix("\\\\?\\"))
        entries = read_json(folder / ".agents" / "plugins" / "marketplace.json").get("plugins", [])
        for entry in entries if isinstance(entries, list) else []:
            if isinstance(entry, dict) and entry.get("name") == name:
                rel = (entry.get("source") or {}).get("path", f"./{name}")
                meta = read_json(folder / rel / ".codex-plugin" / "plugin.json")
                if hooks:
                    declared = meta.get("hooks")
                    return isinstance(declared, str) and bool(read_json(folder / rel / declared).get("hooks"))
                version = meta.get("version")
                return str(version) if version else None
        return None

    def codex_missing(self):
        """(add, drop): Claude's MCP servers here that Codex lacks, and ones
        this added to Codex that were since uninstalled somewhere. Servers of
        enabled Claude plugins count too (spec {"codexArgs": [...]}); one
        whose plugin was disabled or removed is dropped."""
        have = self.codex_servers()
        servers = read_json_or_none(self.home / ".claude.json", "mcpServers")
        if have is None or servers is None:
            return {}, []
        state = self.read_state()
        failed = state.get("failed", {})
        recent = {k for k, at in failed.items() if time.time() - at < RETRY_SECONDS}
        removed = self.read_registry()[1].get("mcp", set())
        add = {n: spec for n, spec in servers.items() if n not in have and n not in removed
               and f"codex:{n}" not in recent and isinstance(spec, dict) and (spec.get("url") or spec.get("command"))}
        drop = [n for n in state.get("codexMcp", []) if n in removed and n in have]
        plugin_mcp = self.codex_plugin_parts(self.codex_config() or {})[1]
        for name, args in plugin_mcp.items():
            if name not in have and name not in add and name not in removed and f"codex:{name}" not in recent:
                add[name] = {"codexArgs": args}
        drop += [n for n in state.get("codexPluginMcp", []) if n in have and n not in plugin_mcp and n not in drop]
        return add, drop

    def claude_plugins(self):
        """{plugin id: install folder} for the plugins enabled in Claude here."""
        installed = read_json(self.home / ".claude" / "plugins" / "installed_plugins.json").get("plugins") or {}
        enabled = read_json(self.home / ".claude" / "settings.json").get("enabledPlugins") or {}
        found = {}
        for pid, entries in installed.items():
            if enabled.get(pid) and isinstance(entries, list) and entries and isinstance(entries[0], dict):
                folder = Path(str(entries[0].get("installPath", "")))
                if folder.is_dir():
                    found[pid] = folder
        return found

    def codex_plugin_parts(self, config):
        """Plan section 3: share components, not bundles. For each Claude plugin
        enabled here whose native plugin Codex does not have enabled, returns
        (skills {link name: ("plugin:skill", folder)}, mcp {name: `codex mcp
        add` args}, unsupported {plugin id: [parts Codex can't use]})."""
        native = {k.split("@")[0] for k, o in (config.get("plugins") or {}).items()
                  if isinstance(o, dict) and o.get("enabled")}
        skills, mcp, unsupported = {}, {}, {}
        for pid, folder in sorted(self.claude_plugins().items()):
            name = pid.split("@")[0]
            if name in native:
                continue
            missing = [part for part in ("commands", "agents")
                       if (folder / part).is_dir() and any((folder / part).iterdir())]
            meta = read_json(folder / ".claude-plugin" / "plugin.json")
            if read_json(folder / "hooks" / "hooks.json").get("hooks") or meta.get("hooks"):
                missing.append("hooks")
            if (folder / "skills").is_dir():
                for entry in sorted((folder / "skills").iterdir()):
                    if (entry / "SKILL.md").is_file():
                        skills[f"{name}-{entry.name}"] = (f"{name}:{entry.name}", entry)
            servers = read_json(folder / ".mcp.json")
            servers = servers.get("mcpServers", servers) if isinstance(servers, dict) else {}
            for server, spec in sorted(servers.items()):
                args = codex_mcp_args(spec, folder)
                if args is None:
                    missing.append(f"mcp:{server}")
                else:
                    mcp[server] = args
            if missing:
                unsupported[pid] = missing
        return skills, mcp, unsupported

    def link_codex_plugin_skills(self):
        """Link the skills of enabled Claude plugins into ~/.codex/skills as
        <plugin>-<skill>, picked by the same codexSkills rule (matched on the
        "plugin:skill" name Claude calls them by). Records what Codex can't
        use per plugin in state "codexPluginUnsupported". Only links this made
        are ever removed."""
        config = self.codex_config()
        skills_dir = self.home / ".codex" / "skills"
        if config is None or not skills_dir.is_dir() or is_link(skills_dir):
            return
        parts, _, unsupported = self.codex_plugin_parts(config)
        rule = self.manifest.get("codexSkills")
        if isinstance(rule, dict):
            import fnmatch
            used = {n.lower() for n in self.recent_skill_use(int(rule["usedDays"]))} if rule.get("usedDays") else set()

            def matches(link, full, key):
                return any(fnmatch.fnmatchcase(x.lower(), str(p).lower())
                           for p in rule.get(key, []) for x in (link, full))
            parts = {link: v for link, v in parts.items()
                     if (v[0].lower() in used or matches(link, v[0], "include")) and not matches(link, v[0], "exclude")}
        state = self.read_state()
        ours = state.get("codexPluginSkills", {}) if isinstance(state.get("codexPluginSkills"), dict) else {}
        kept, added, dropped = {}, 0, 0
        for link, target in ours.items():
            path = skills_dir / link
            want = parts.get(link)
            if is_link(path) and want and os.path.normcase(os.readlink(path).removeprefix("\\\\?\\")) \
                    == os.path.normcase(str(want[1])):
                kept[link] = target
                continue
            if is_link(path):  # plugin disabled, skill unused or plugin updated: link only
                (os.rmdir if os.name == "nt" else os.unlink)(path)
                dropped += 1
        for link, (_, folder) in sorted(parts.items()):
            if link in kept or os.path.lexists(skills_dir / link):
                continue
            try:
                if os.name == "nt":
                    import _winapi
                    _winapi.CreateJunction(str(folder), str(skills_dir / link))
                else:
                    (skills_dir / link).symlink_to(folder)
                kept[link] = str(folder)
                added += 1
            except OSError as exc:
                log(f"could not link plugin skill {link} into Codex: {exc}")
                break
        if added or dropped:
            log(f"Codex plugin skills: {added} linked, {dropped} unlinked")
        if kept != ours or unsupported != state.get("codexPluginUnsupported"):
            state = self.read_state()
            state["codexPluginSkills"] = kept
            state["codexPluginUnsupported"] = unsupported
            self.write_state(state)

    def sync_codex_mcp(self, codex_bin="codex"):
        codex_bin = shutil.which(codex_bin)
        add, drop = self.codex_missing()
        if not codex_bin or not (add or drop):
            return
        state = self.read_state()
        ours = set(state.get("codexMcp", []))
        from_plugins = set(state.get("codexPluginMcp", []))
        for name in drop:
            if subprocess.run([codex_bin, "mcp", "remove", name], capture_output=True).returncode == 0:
                ours.discard(name)
                from_plugins.discard(name)
                log(f"removed MCP server {name} from Codex (uninstalled, or its Claude plugin is off)")
        for name, spec in add.items():
            if spec.get("codexArgs"):
                if subprocess.run([codex_bin, "mcp", "add", name, *spec["codexArgs"]],
                                  capture_output=True).returncode == 0:
                    from_plugins.add(name)
                    log(f"added MCP server {name} from a Claude plugin to Codex")
                else:
                    state.setdefault("failed", {})[f"codex:{name}"] = time.time()
                    log(f"could not add plugin MCP server {name} to Codex; retrying in {RETRY_SECONDS // 3600}h")
                continue
            if spec.get("url"):
                argv = [codex_bin, "mcp", "add", name, "--url", spec["url"]]
            else:
                env = [arg for k, v in (spec.get("env") or {}).items() for arg in ("--env", f"{k}={v}")]
                argv = [codex_bin, "mcp", "add", name, *env, "--", spec["command"], *map(str, spec.get("args", []))]
            if subprocess.run(argv, capture_output=True).returncode == 0:
                ours.add(name)
                log(f"added MCP server {name} to Codex")
            else:
                state.setdefault("failed", {})[f"codex:{name}"] = time.time()
                log(f"could not add MCP server {name} to Codex; retrying in {RETRY_SECONDS // 3600}h")
        state["codexMcp"] = sorted(ours)
        state["codexPluginMcp"] = sorted(from_plugins)
        self.write_state(state)

    def link_codex_skills(self):
        """Codex reads ~/.codex/skills (its own live in .system there): link
        each shared skill in. A real folder of the same name is Codex's own
        and is left alone; a link to a skill that is gone is dropped."""
        codex = self.home / ".codex"
        skills, shared_dir = codex / "skills", self.root / "skills"
        if not codex.is_dir() or not shared_dir.is_dir() or is_link(skills):
            return
        skills.mkdir(exist_ok=True)
        exclude = set(self.manifest.get("perEntryExclude", [])) | ALWAYS_EXCLUDE
        exclude |= self.read_registry()[1].get("skill", set())
        wanted = {e.name for e in shared_dir.iterdir() if not e.name.startswith(".") and e.name not in exclude
                  and not e.name.endswith(".materializing") and (e / "SKILL.md").is_file()}
        added = dropped = 0
        state = self.read_state()
        previous = os.path.normcase(state.get("codexSkillsRoot", ""))
        removed = self.read_registry()[1].get("skill", set())
        adopted = set(state.get("codexAdopted", []))
        for entry in list(skills.iterdir()):
            if not is_link(entry):
                if self.adopt_codex_skill(entry, shared_dir, exclude | removed):
                    added += 1
                    adopted.add(entry.name)
                    wanted.add(entry.name)  # in the store now; its new link must stay
                else:
                    wanted.discard(entry.name)
                continue
        if adopted != set(state.get("codexAdopted", [])):
            state = self.read_state()
            state["codexAdopted"] = sorted(adopted)
            self.write_state(state)
        wanted = self.codex_skill_selection(wanted, adopted)
        for entry in list(skills.iterdir()):
            if not is_link(entry):
                continue
            target = os.readlink(entry).removeprefix("\\\\?\\")
            parent = os.path.normcase(os.path.dirname(target))
            if parent == previous and previous != os.path.normcase(str(shared_dir)):
                # The store moved (tools/move_store.py): relink below.
                (os.rmdir if os.name == "nt" else os.unlink)(entry)
            elif parent != os.path.normcase(str(shared_dir)):
                wanted.discard(entry.name)  # someone else's link
            elif entry.name in wanted:
                wanted.discard(entry.name)
            else:
                # Removes the link only, never the skill behind it.
                (os.rmdir if os.name == "nt" else os.unlink)(entry)
                dropped += 1
        for name in sorted(wanted):
            try:
                if os.name == "nt":
                    import _winapi
                    _winapi.CreateJunction(str(shared_dir / name), str(skills / name))
                else:
                    (skills / name).symlink_to(shared_dir / name)
                added += 1
            except OSError as exc:
                log(f"could not link skill {name} into Codex: {exc}")
                break
        if added or dropped:
            log(f"Codex skills: {added} linked, {dropped} unlinked")
        if state.get("codexSkillsRoot") != str(shared_dir):
            state = self.read_state()
            state["codexSkillsRoot"] = str(shared_dir)
            self.write_state(state)

    def codex_skill_selection(self, names, adopted):
        """Which shared skills Codex gets. Codex fits only about 2% of its
        context window of skill names and descriptions; with all ~650 shared
        skills it drops every description and leaves skills out. Without
        "codexSkills" in shared.json: all of them. With it: skills used in
        the last usedDays days (Skill tool calls in the store's transcripts),
        plus "include" globs, minus "exclude" globs. Skills made in Codex
        always stay."""
        import fnmatch
        rule = self.manifest.get("codexSkills")
        if not isinstance(rule, dict):
            return set(names)

        def matches(name, key):
            return any(fnmatch.fnmatchcase(name.lower(), str(p).lower()) for p in rule.get(key, []))
        used = self.recent_skill_use(int(rule["usedDays"])) if rule.get("usedDays") else set()
        used = {n.split(":")[-1].lower() for n in used}
        picked = {n for n in names if n.lower() in used or matches(n, "include")}
        picked = {n for n in picked if not matches(n, "exclude")}
        return picked | (set(names) & adopted)

    def recent_skill_use(self, days):
        """Skill names called in the store's Claude transcripts within days.
        Last-use times are kept in state; only transcripts changed since the
        last scan are read again."""
        state = self.read_state()
        uses = state.get("skillUse", {}) if isinstance(state.get("skillUse"), dict) else {}
        last_scan = state.get("skillUseScan", 0)
        cutoff = time.time() - days * 86400
        now = time.time()
        for path in (self.root / "projects").glob("*/*.jsonl"):
            try:
                mtime = path.stat().st_mtime
                if mtime <= max(last_scan, cutoff):
                    continue
                with open(path, encoding="utf-8", errors="ignore") as fh:
                    for line in fh:
                        if '"Skill"' not in line:
                            continue
                        try:
                            content = (json.loads(line).get("message") or {}).get("content") or []
                        except ValueError:
                            continue
                        for part in content if isinstance(content, list) else []:
                            if isinstance(part, dict) and part.get("name") == "Skill" and part.get("type") == "tool_use":
                                name = str((part.get("input") or {}).get("skill", ""))
                                if name:
                                    uses[name] = max(uses.get(name, 0), mtime)
            except OSError:
                continue
        uses = {n: at for n, at in uses.items() if at > now - 365 * 86400}
        state = self.read_state()
        state["skillUse"], state["skillUseScan"] = uses, now
        self.write_state(state)
        return {n for n, at in uses.items() if at > cutoff}

    def adopt_codex_skill(self, entry, shared_dir, skip):
        """Two-way skills: a real skill folder made in Codex whose name the
        store lacks goes into the store (so Claude and every other OS/user
        get it) and is linked back. Codex's .system, a folder being edited,
        one uninstalled somewhere and a name the store already has stay put.
        The original is kept in backups, not deleted."""
        name = entry.name
        if (name.startswith(".") or name in skip or not entry.is_dir() or not (entry / "SKILL.md").is_file()
                or find_ci(shared_dir, name).exists() or recently_active(entry)):
            return False
        # Copy beside, then rename: a crash leaves only a .materializing folder, which nothing reads.
        stage = shared_dir / f"{name}.materializing"
        if stage.exists():
            remove_tree(stage)
        copy_tree(entry, stage)
        os.rename(stage, shared_dir / name)
        kept = self.backup / "codex-skills" / name
        kept.parent.mkdir(parents=True, exist_ok=True)
        shutil.move(str(entry), str(kept))
        if os.name == "nt":
            import _winapi
            _winapi.CreateJunction(str(shared_dir / name), str(entry))
        else:
            entry.symlink_to(shared_dir / name)
        log(f"skill {name} made in Codex is now shared (original kept in {kept})")
        return True

    # ── whole-directory links (agents, plans, ...) ──────────────────────
    def sync_link_dirs(self):
        for name in self.manifest.get("linkDirs", []):
            target = self.root / name
            target.mkdir(parents=True, exist_ok=True)
            local = self.claude / name
            if local.is_dir() and not local.is_symlink():
                self.adopt(local, target, name)
            else:
                self.link(local, target)

    # ── links outside ~/.claude (claude-mem's database) ─────────────────
    def sync_home_links(self):
        for local_name, shared_name in self.manifest.get("homeLinkDirs", {}).items():
            target = self.root / shared_name
            target.mkdir(parents=True, exist_ok=True)
            local = self.home / local_name
            if local.is_dir() and not local.is_symlink():
                # A live worker holds the SQLite db open; moving it corrupts it.
                if any(local.glob("*worker.pid")):
                    log(f"skipping {local}: stop the claude-mem worker first (claude-mem stop)")
                    continue
                self.adopt(local, target, shared_name)
            else:
                self.link(local, target)

    # ── per-entry links (skills) ────────────────────────────────────────
    def mirror(self, store_path, dest):
        """Copy a Nix-pinned skill into the shared dir so Windows gets it."""
        marker = dest / ".nix-mirror"
        if dest.exists() and not marker.exists():
            return
        if marker.exists() and marker.read_text(encoding="utf-8") == store_path:
            return
        if dest.exists():
            shutil.rmtree(dest)
        copy_tree(store_path, dest)
        marker.write_text(store_path, encoding="utf-8")

    # ── claude.ai account skills ────────────────────────────────────────
    def local_plugins(self):
        """(plugin names, skill names) provided by locally installed plugins."""
        plugins, skills = set(), set()
        for key, entries in read_json(self.claude / "plugins" / "installed_plugins.json").get("plugins", {}).items():
            plugins.add(key.split("@")[0])
            for entry in entries:
                found = Path(entry.get("installPath", "")) / "skills"
                if found.is_dir():
                    skills.update(p.name for p in found.iterdir())
        return plugins, skills

    def account_skills(self):
        """{shared name: source dir} for skills a claude.ai login syncs in.

        Claude keeps these per account (skills/synced/<org>_<account>,
        plugins/synced/...), so they vanish on switching accounts. Skipped:
        Anthropic's built-ins (every account has them) and anything a locally
        installed plugin already provides.
        """
        have_plugins, have_skills = self.local_plugins()
        found = {}
        for root in (self.claude / "skills" / "synced", self.root / "skills" / "synced"):
            for manifest in sorted(root.glob("*/manifest.json")):
                for skill in read_json(manifest).get("skills", []):
                    name = str(skill.get("name", ""))
                    src = manifest.parent / name
                    if skill.get("source") == "plugin" and name not in have_skills and (src / "SKILL.md").is_file():
                        found.setdefault(name, src)
        for account in sorted((self.claude / "plugins" / "synced").glob("*/")):
            for meta in sorted(account.glob("*.meta.json")):
                plugin = account / meta.name[:-len(".meta.json")]
                name = read_json(plugin / ".claude-plugin" / "plugin.json").get("name") or plugin.name
                if name in have_plugins:
                    continue
                for skill in sorted((plugin / "skills").glob("*/SKILL.md")):
                    # Prefixed: plugin skills have generic names (start, update).
                    found.setdefault(f"{name}-{skill.parent.name}", skill.parent)
        return found

    def sync_account_skills(self):
        """Copy account skills into the shared skills dir so every login,
        user and OS has them. Adds and updates only, never deletes."""
        shared_dir = self.root / "skills"
        removed = self.read_registry()[1].get("skill", set())
        for name, src in self.account_skills().items():
            if not re.fullmatch(r"[A-Za-z0-9][A-Za-z0-9._-]*", name):
                continue  # names come from a server manifest; stay inside skills/
            if name in removed:
                continue  # uninstalled somewhere; the account copy doesn't bring it back
            dest = find_ci(shared_dir, name)
            marker = dest / ACCOUNT_MARKER
            if dest.exists() and not marker.exists():
                continue  # an unrelated skill already has this name
            # Content hash: the same skill synced on both OSes has different mtimes.
            digest = hashlib.sha256()
            files = {f.relative_to(src).as_posix(): f for f in src.rglob("*") if f.is_file()}
            for rel in sorted(files):  # ordinal order, matching hook.ps1
                digest.update(rel.encode() + b"\0" + files[rel].read_bytes())
            stamp = digest.hexdigest()
            if marker.exists() and marker.read_text(encoding="utf-8") == stamp:
                continue
            # Marker first (with no hash): an interrupted copy is redone next run.
            try:
                dest.mkdir(parents=True, exist_ok=True)
                marker.write_text("copying", encoding="utf-8")
                copy_tree(src, dest)
                marker.write_text(stamp, encoding="utf-8")
            except OSError as exc:
                log(f"could not copy account skill {name}: {exc}")
                continue
            log(f"shared account skill {name}")

    # ── skills linked from elsewhere (npx skills -> ~/.agents/skills) ───
    def share_linked_skills(self):
        """Copy skills that ~/.claude/skills links to outside the shared dir
        (e.g. `npx skills add`, which keeps the real files in ~/.agents) into
        the shared dir, so Windows gets them. '.linked-from' records the
        source (same marker hook.ps1 uses); later updates there flow in on
        the next session. Adds and updates files only, never deletes."""
        shared_dir = self.root / "skills"
        local_dir = self.claude / "skills"
        if local_dir.is_symlink() or not local_dir.is_dir():
            return
        removed = self.read_registry()[1].get("skill", set())
        for entry in sorted(local_dir.iterdir()):
            if not entry.is_symlink() or entry.name.startswith(".") or entry.name in removed:
                continue
            real = os.path.realpath(entry)
            if real.startswith(("/nix/store/", str(self.root) + "/")) or not os.path.isfile(os.path.join(real, "SKILL.md")):
                continue
            dest = find_ci(shared_dir, entry.name)
            marker = dest / ".linked-from"
            if (dest / ".skill-source").exists() and not marker.exists():
                # skill-update found its upstream and keeps the shared copy
                # current; use that instead of the older linked copy (which
                # stays where it is).
                self.link(entry, dest)
                log(f"skill {entry.name} now uses the shared, auto-updated copy")
                continue
            ours = marker.is_file() and marker.read_text(encoding="utf-8").strip() == real
            # .nix-mirror: copied from a skill Nix used to pin; free to take over.
            if dest.exists() and not ours and not (dest / ".nix-mirror").exists():
                continue  # a different skill of this name, or one Windows keeps up to date
            if not ours:
                # Marker first: an interrupted copy is finished next run.
                dest.mkdir(parents=True, exist_ok=True)
                marker.write_text(real, encoding="utf-8")
            changed = 0
            for root, _dirs, files in os.walk(real, followlinks=True):
                out = dest / os.path.relpath(root, real)
                out.mkdir(parents=True, exist_ok=True)
                for f in files:
                    src = os.path.join(root, f)
                    if not (out / f).is_file() or not filecmp.cmp(src, out / f, shallow=False):
                        shutil.copyfile(src, out / f)
                        changed += 1
            if changed:
                log(f"skill {entry.name} copied from {real} so Windows can use it ({changed} file(s))")

    def repair_skill_links(self):
        """Windows: skills installed as links to C: become real folders NixOS
        can read. '.linked-from' remembers the source so later updates there
        still flow in."""
        skills = self.claude / "skills"
        if not skills.is_dir():
            return
        # Finish a swap a crash interrupted: the copy is complete once it has
        # its marker; if the link is already gone, move the copy into place.
        for tmp in list(skills.glob("*.materializing")):
            live = skills / tmp.name[:-len(".materializing")]
            if not live.exists() and (tmp / ".linked-from").exists():
                os.rename(tmp, live)
                log(f"recovered skill {live.name} after an interrupted copy")
            elif live.exists():
                remove_tree(tmp)  # our own stale copy; the original is untouched
        for item in sorted(skills.iterdir()):
            marker = item / ".linked-from"
            if is_link(item):
                source = os.readlink(item).removeprefix("\\\\?\\")
                if not source or not os.path.exists(source):
                    continue
                tmp = skills / f"{item.name}.materializing"
                if robocopy(source, tmp, "/E") >= 8:
                    log(f"could not copy skill {item.name} from {source}")
                    continue
                # Marker inside the copy before the swap: it also tells a later run the copy is complete.
                (tmp / ".linked-from").write_text(source, encoding="utf-8")
                os.rmdir(item)  # removes the link only
                os.rename(tmp, item)
                log(f"skill {item.name} copied from {source} so NixOS can use it")
            elif marker.is_file():
                source = marker.read_text(encoding="utf-8", errors="replace").lstrip("\ufeff").strip()
                if os.path.exists(source):
                    robocopy(source, item, "/MIR", "/XF", ".linked-from")

    def windows_skill_update(self):
        """Refresh shared skills from upstream (same script NixOS runs). It
        checks each repo at most daily and returns at once otherwise. Runs
        with bun, or node (every Windows user has it) when bun is missing."""
        updater = self.root / "_sync" / "skill-update.ts"
        if not updater.is_file():
            return
        runtime, pre = shutil.which("bun"), []
        if not runtime and (self.home / ".bun" / "bin" / "bun.exe").is_file():
            runtime = str(self.home / ".bun" / "bin" / "bun.exe")
        if not runtime and shutil.which("node"):
            runtime, pre = shutil.which("node"), ["--experimental-strip-types", "--no-warnings"]
        if not runtime:
            state = self.read_state()
            if not state.get("noRuntimeLogged"):
                log("skill updates need bun or node; neither is installed for this user "
                    "(another user or NixOS still updates the shared skills)")
                state["noRuntimeLogged"] = True
                self.write_state(state)
            return
        out = self.root / "_sync" / "state" / f"skill-update-{self.who.split(':', 1)[1]}"
        out.parent.mkdir(parents=True, exist_ok=True)
        argv = [runtime, *pre, str(updater), "--shared", str(self.root), "--manifest", str(self.root / "_sync" / "shared.json"),
                "--lock", str(self.home / ".agents" / ".skill-lock.json")]
        with open(f"{out}.out", "w", encoding="utf-8") as so, open(f"{out}.err", "w", encoding="utf-8") as se:
            subprocess.Popen(argv, stdin=subprocess.DEVNULL, stdout=so, stderr=se, **detached())

    def sync_entry_dirs(self):
        for name in self.manifest.get("perEntryDirs", []):
            shared_dir = self.root / name
            shared_dir.mkdir(parents=True, exist_ok=True)
            local_dir = self.claude / name
            if local_dir.is_symlink():
                continue
            local_dir.mkdir(parents=True, exist_ok=True)
            # Claude-managed per install (claude.ai skill sync); never adopt.
            exclude = set(self.manifest.get("perEntryExclude", []))
            for entry in list(local_dir.iterdir()):
                if entry.name in exclude:
                    continue
                if entry.is_symlink():
                    real = os.path.realpath(entry)
                    if real.startswith("/nix/store/"):
                        self.mirror(real, shared_dir / entry.name)
                    elif not entry.exists() and os.readlink(entry).startswith(str(shared_dir)):
                        entry.unlink()  # deleted on the other OS
                elif entry.is_dir():
                    self.adopt(entry, find_ci(shared_dir, entry.name), f"{name}/{entry.name}")
        self.share_linked_skills()
        self.link_shared_entries()

    def link_shared_entries(self):
        """Link entries added on the other OS (cheap; runs on every launch).
        Not ones that were here before: gone now means uninstalled here,
        which the hook spreads (relinking would undo it)."""
        exclude = set(self.manifest.get("perEntryExclude", []))
        exclude |= self.read_registry()[1].get("skill", set())
        seen = self.read_state().get("seen")
        if isinstance(seen, dict):
            exclude |= set(seen.get("skill", []))
        for name in self.manifest.get("perEntryDirs", []):
            shared_dir = self.root / name
            local_dir = self.claude / name
            if not shared_dir.is_dir() or local_dir.is_symlink():
                continue
            local_dir.mkdir(parents=True, exist_ok=True)
            for entry in shared_dir.iterdir():
                local = local_dir / entry.name
                if entry.name not in exclude and not entry.name.startswith(".") \
                        and not local.exists() and not local.is_symlink():
                    local.symlink_to(entry)

    # ── projects (sessions + auto-memory) ───────────────────────────────
    def shared_project(self, linux_path):
        wpath = self.to_windows(linux_path)
        if wpath is None:
            return None
        lkey, wkey = encode(linux_path), encode(wpath)
        if len(lkey) > MAX_KEY or len(wkey) > MAX_KEY:
            log(f"path too long to share: {linux_path}")
            return None
        return lkey, find_ci(self.root / "projects", wkey)

    def sync_projects(self):
        local_dir = self.claude / "projects"
        shared_dir = self.root / "projects"
        local_dir.mkdir(parents=True, exist_ok=True)
        shared_dir.mkdir(parents=True, exist_ok=True)
        # Linux sessions created before sharing (or by an unwrapped claude).
        for entry in list(local_dir.iterdir()):
            if entry.is_symlink():
                if not entry.exists() and os.readlink(entry).startswith(str(shared_dir)):
                    entry.unlink()
                continue
            cwd = session_cwd(entry) if entry.is_dir() else None
            pair = self.shared_project(cwd) if cwd else None
            if pair and pair[0] == entry.name:
                self.adopt(entry, pair[1], f"projects/{entry.name}")
        # Sessions that exist only in the shared dir (started on Windows).
        for entry in shared_dir.iterdir():
            cwd = session_cwd(entry) if entry.is_dir() else None
            linux_path = self.from_windows(cwd) if cwd else None
            if linux_path is None:
                continue
            local = local_dir / encode(linux_path)
            if encode(self.to_windows(linux_path)).lower() == entry.name.lower() \
                    and not local.exists() and not local.is_symlink():
                local.symlink_to(entry)

    def prepare(self, cwd):
        if not self.healthy():
            return
        self.link_shared_entries()
        pair = self.shared_project(os.path.realpath(cwd))
        if pair is None:
            return
        lkey, target = pair
        target.mkdir(parents=True, exist_ok=True)
        local = self.claude / "projects" / lkey
        local.parent.mkdir(parents=True, exist_ok=True)
        if local.is_dir() and not local.is_symlink():
            self.adopt(local, target, f"projects/{lkey}")
        else:
            self.link(local, target)

    def hook(self, payload):
        """SessionStart/SessionEnd hook. Never prints to stdout: that becomes session context.
        main() prints os_context() and then self.notices."""
        end = payload.get("hook_event_name") == "SessionEnd"
        if end and self.os == "linux":
            self.drive_push()
            return
        if not end:
            self.drive_pull()
            self.local_model()
        if not end:
            self.session_sync(payload)
            return
        try:
            self.session_sync(payload)
        finally:
            # After session_sync: skills installed this session are real files
            # by now. Pushed even if the sync failed, so the session is backed up.
            self.drive_push()

    def drive(self, action, *extra):
        """Exchange state with Google Drive (transport/drive_sync.py) once
        drive.json is set up: pull when a session starts, push when it ends."""
        config = self.home / ".local" / "state" / "agentsync" / "drive.json"
        script = self.root / "agent-sync" / "transport" / "drive_sync.py"
        if not config.exists() or not script.exists():
            return
        # Transfers take minutes; the session must not wait. drive_sync locks against overlap.
        # It writes its own log (--log): a stdout handle shared with the child wrote at a
        # stale offset on Windows, so overlapping runs overwrote each other's lines.
        # stderr only catches a crash before drive_sync's own handler runs.
        with open(config.parent / f"drive-{action}.err", "a", encoding="utf-8") as err:
            subprocess.Popen([sys.executable, str(script), action, "--config", str(config),
                              "--root", str(self.root), "--log", str(config.parent / f"drive-{action}.log"),
                              *extra],
                             stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=err, **detached())

    def local_model(self):
        """Start the local memory model proxy (agent-sync/memory/local_model.py)
        when this machine installed one. The proxy is tiny; the model itself
        runs only while claude-mem sends it a request."""
        config = self.home / ".local" / "state" / "agentsync" / "local-model.json"
        script = self.root / "agent-sync" / "memory" / "local_model.py"
        if not config.exists() or not script.exists() or os.environ.get("CLAUDE_SHARED_FOREGROUND") == "1":
            return
        try:
            subprocess.run([sys.executable, str(script), "start"], stdin=subprocess.DEVNULL,
                           stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=15)
        except (OSError, subprocess.SubprocessError) as exc:
            log(f"local model: {exc}")

    def drive_push(self):
        self.drive("push")

    def drive_pull(self):
        # What another OS or user pushed: live next session. Sessions start
        # in bursts (subagents, resumes); one pull per quarter hour is enough.
        self.drive("pull", "--min-interval", "900")

    def session_sync(self, payload):
        if self.os == "windows":
            # ~/.claude/{projects,skills,...} are junctions into the shared dir
            # (bootstrap.ps1), so there is nothing to link per project.
            self.repair_skill_links()
            self.import_codex_mcp()  # before sync_removals: it records what this changed
            self.sync_removals()
            self.sync_account_skills()
        else:
            self.prepare(payload.get("cwd") or os.getcwd())
            if not self.healthy():
                return
            self.import_codex_mcp()
            self.sync_removals()
            self.sync_account_skills()
            self.share_linked_skills()
            self.link_shared_entries()
        self.import_mcp()
        self.purge_trash()
        self.link_codex_skills()
        self.link_codex_plugin_skills()
        if payload.get("hook_event_name") != "SessionEnd":
            self.notices += self.codex_hook_notices()
        markets, plugins = self.missing()
        if markets or plugins or any(self.unwanted()) or any(self.codex_missing()):
            if os.environ.get("CLAUDE_SHARED_FOREGROUND") == "1":  # tests
                self.plugins("claude")
                return
            # Installs take minutes; finish in the background, live next session.
            if self.os == "windows":
                plugin_log = self.root / "_sync" / "hook-windows.log"
            else:
                state = self.home / ".local" / "state" / "claude-shared"
                state.mkdir(parents=True, exist_ok=True)
                plugin_log = state / "plugins.log"
            argv = [sys.executable, sys.argv[0]] + sys.argv[1:sys.argv.index("hook")] + ["plugins"]
            with open(plugin_log, "a", encoding="utf-8") as out:
                subprocess.Popen(argv, stdin=subprocess.DEVNULL, stdout=out, stderr=out, **detached())
            log(f"installing/uninstalling in background: {', '.join(list(markets) + plugins) or 'removals or Codex MCP servers'}")
        if self.os == "windows":
            self.windows_skill_update()
        elif self.skill_updater:
            # Checks upstream at most daily per repo; returns at once otherwise.
            state = self.home / ".local" / "state" / "claude-shared"
            state.mkdir(parents=True, exist_ok=True)
            with open(state / "skill-update.out", "a", encoding="utf-8") as out:
                subprocess.Popen([self.skill_updater], stdin=subprocess.DEVNULL, stdout=out, stderr=out, **detached())

    def sync(self):
        self.merge_settings()
        self.merge_mcp()
        if not self.healthy():
            return
        self.root.mkdir(parents=True, exist_ok=True)
        self.sync_link_dirs()
        self.sync_home_links()
        self.sync_removals()
        self.sync_account_skills()
        self.sync_entry_dirs()
        self.sync_projects()
        self.import_mcp()

    def status(self):
        print(f"shared root : {self.root} ({'ok' if self.healthy() else 'UNAVAILABLE'})")
        locals_ = [self.claude / n for n in self.manifest.get("linkDirs", []) + self.manifest.get("perEntryDirs", []) + ["projects"]]
        locals_ += [self.home / n for n in self.manifest.get("homeLinkDirs", {})]
        for local in locals_:
            name = local.name
            kind = f"-> {os.readlink(local)}" if local.is_symlink() else "local dir (per-entry links)"
            print(f"  {name:13} {kind}")
        projects = self.claude / "projects"
        if projects.is_dir():
            shared = sorted(p.name for p in projects.iterdir() if p.is_symlink())
            print(f"shared projects ({len(shared)}):")
            for name in shared:
                print(f"  {name} -> {os.readlink(projects / name)}")


def os_context(os_name="linux"):
    """One line telling this session which OS it runs on, so it doesn't try the other one's commands."""
    if os_name == "windows":
        return (f"Session OS: Windows, user {os.environ.get('USERNAME', '?')}. Dual-boot with NixOS; the shared drive "
                "is E:\\ here (/mnt/E_Drive on NixOS). Use Windows commands and paths (PowerShell, or Git Bash for "
                "the Bash tool); never NixOS/Linux-only commands (nix, nixos-rebuild, systemctl, /etc, /mnt/E_Drive "
                "paths). Don't re-check the OS.")
    name = "NixOS" if os.path.exists("/etc/NIXOS") else platform.system()
    return (f"Session OS: {name} (Linux), user {os.environ.get('USER', '?')}. Dual-boot with Windows; "
            "E: is /mnt/E_Drive here. Use Linux/bash commands and paths only; never Windows commands "
            "(powershell, cmd, .ps1, winget, C:\\ paths). Don't re-check the OS.")


def main():
    parser = argparse.ArgumentParser(prog="claude-shared")
    parser.add_argument("--shared", required=True)
    parser.add_argument("--manifest", required=True)
    parser.add_argument("--map", action="append", default=[], help="MOUNTPOINT=LETTER")
    parser.add_argument("--claude-dir", default="~/.claude")
    parser.add_argument("--home", default="~")
    parser.add_argument("--hook-command", help="command registered as the SessionStart hook")
    parser.add_argument("--skill-updater", help="command that refreshes shared skills from upstream (skill-update.ts)")
    parser.add_argument("--os", choices=("linux", "windows"), default="windows" if os.name == "nt" else "linux",
                        help="which side this is (windows: run by hook.ps1)")
    sub = parser.add_subparsers(dest="cmd", required=True)
    sub.add_parser("sync")
    sub.add_parser("status")
    sub.add_parser("hook")
    plug = sub.add_parser("plugins")
    plug.add_argument("--claude", default="claude")
    rem = sub.add_parser("removals")
    rem.add_argument("--confirm", dest="mode", action="store_const", const="confirm")
    rem.add_argument("--restore", dest="mode", action="store_const", const="restore")
    prep = sub.add_parser("prepare")
    prep.add_argument("cwd", nargs="?", default=os.getcwd())
    args = parser.parse_args()

    global LOG_FILE
    if args.os == "windows":
        LOG_FILE = Path(args.shared) / "_sync" / "hook-windows.log"
    if args.cmd == "hook":
        ignore_interrupts()
        print(os_context(args.os), flush=True)  # the only hook stdout: it becomes this session's context
    try:
        # Inside the try: an unreadable manifest means "do nothing this time".
        shared = Shared(args)
        if args.cmd in ("sync", "prepare", "hook", "plugins") and sharing_off(shared.claude):
            return 0  # sandbox: nothing here is shared or recorded
        if args.cmd == "sync":
            shared.sync()
        elif args.cmd == "prepare":
            shared.prepare(args.cwd)
        elif args.cmd == "hook":
            payload = {}
            if sys.stdin and not sys.stdin.isatty():  # a terminal run has no payload to wait for
                try:
                    payload = json.load(sys.stdin)
                except ValueError:
                    payload = {}
            shared.hook(payload if isinstance(payload, dict) else {})
            for note in shared.notices:  # after os_context: also session context
                print(note, flush=True)
        elif args.cmd == "plugins":
            shared.plugins(args.claude)
        elif args.cmd == "removals":
            shared.removals(args.mode)
        else:
            shared.status()
    except Exception as exc:  # never block claude or a rebuild
        log(f"{args.cmd} failed: {exc}")
        return 0 if args.cmd not in ("status", "removals") else 1
    except KeyboardInterrupt:
        # Only outside a hook (hooks ignore Ctrl+C); every write is atomic, so
        # the next run picks up from whole files.
        log(f"{args.cmd} interrupted; nothing half-written, the next run finishes it")
        return 0 if args.cmd == "hook" else 130
    return 0


if __name__ == "__main__":
    sys.exit(main())
