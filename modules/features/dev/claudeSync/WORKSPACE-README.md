# AgentSync store

This folder is an AgentSync **store**: the private runtime data that Claude
Code and Codex share, plus the project that maintains it.

**Start here:** [agent-sync/README.md](agent-sync/README.md) — how it works,
install, daily use. All other guides: [agent-sync/docs/](agent-sync/docs/README.md).

| Location | Purpose | Put in Git? |
|---|---|---|
| `agent-sync/` | Source, tests and every document | Yes (its own repo) |
| `_sync/` | Generated scripts, install registry, per-user state, logs, Codex data | No |
| `projects/`, `file-history/` | Claude conversations and edit history | No |
| `claude-mem/` | Memory database, logs and worker state | No |
| `skills/`, `agents/`, `commands/`, `plans/` | Installed capabilities and content | No |
| `CLAUDE.md`, `AGENTS.md`, this file | Generated from `agent-sync/` | Sources only |

`~/.claude` and `~/.codex` link into this folder. Google Drive carries its
contents to the other OS and users.

Do not delete junctions recursively, restore databases over running apps, or
upload this folder by hand. Change code and documents only in `agent-sync/`,
then run `python agent-sync/tools/install_compat.py`.

This file is generated from `agent-sync/docs/workspace.md`.
