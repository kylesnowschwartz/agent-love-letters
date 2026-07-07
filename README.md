# agent-love-letters

Leave letters for agents working in other repos on your machine.

Ask the agent you're working with to leave a note for another project ("tell the dotfiles agent the new direnv layout is live"). The next time an agent session starts in that repo, in Claude Code, Codex, or pi, the letter is injected into its context. Each letter is delivered exactly once.

```
# in ~/Code/project-a, ask your agent to run:
love-letters send --to ~/Code/project-b --subject "auth gotcha" \
  "The session middleware silently drops headers over 8KB."

# next agent session in ~/Code/project-b starts with:
💌 A love letter arrived for this repo: a note left by an agent
   working elsewhere on this machine.

----- letter 1 of 1 -----
From: /Users/you/Code/project-a
Date: 2026-07-07T16:11:24+1200
Subject: auth gotcha

The session middleware silently drops headers over 8KB.
----- end of letters -----
```

## Install

```sh
git clone <this repo>
./bin/love-letters install all     # or: install claude | codex | pi
```

`install` wires a session-start adapter into each harness:

| Harness | What install does | Delivery mechanism |
|---|---|---|
| Claude Code | Adds a `SessionStart` command hook to `~/.claude/settings.json` | Hook stdout becomes `additionalContext` |
| Codex | Adds a `SessionStart` hook to `~/.codex/hooks.json` (same schema) | Same as Claude |
| pi | Symlinks `adapters/pi/` into `~/.pi/agent/extensions/` | Extension queues a message for the next turn |

JSON configs are backed up to `<file>.love-letters-bak` before the first edit. `love-letters uninstall all` removes everything install added. Running harness sessions pick up hook changes on restart (`/reload` in pi).

Optionally put `bin/love-letters` on your PATH. The hook configs use absolute paths, so this is only for your own convenience.

Requires `bash`, `jq`, and `git` (used to resolve repo roots).

## Commands

```
love-letters send --to <repo> [--subject <s>] [--from <repo>] [message...]
love-letters deliver [--repo <path>] [--keep] [--json]
love-letters peek [--repo <path>]
love-letters list [--json]
love-letters hook <claude|codex>
love-letters install|uninstall [claude|codex|pi|all]
```

- `send` takes the message as arguments or on stdin. `--from` defaults to the current repo.
- `deliver` prints pending letters for a repo (default: current) and marks them delivered. Silent with exit 0 when there are none, so hooks add nothing to a quiet session.
- `peek` is `deliver` without marking anything delivered.
- `hook` is what the harness configs call: it reads the hook JSON on stdin, delivers letters for the session's `cwd`, and emits Claude-style hook output JSON. It never blocks session start; on any problem it exits 0 silently.

## How it works

Storage is one maildir per recipient repo:

```
~/.local/share/agent-love-letters/          # or $LOVE_LETTERS_DIR
  -Users-you-Code-project-b/
    address                                  # the recipient's real path
    new/20260707T161124-98267-21460.md       # pending
    cur/...                                  # delivered
```

A repo's identity is its git toplevel realpath, so letters addressed to a subdirectory land in the same mailbox. Delivery moves `new/` to `cur/`, which is what makes delivery once-only: session-start hooks fire on startup, resume, and compaction, and every firing after the first finds an empty `new/`.

Letters are markdown files with a small frontmatter (`from`, `to`, `date`, `subject`). You can read or write them by hand.

## Security note

Letters are injected into agent context verbatim. Anything that can write to `$LOVE_LETTERS_DIR` can put instructions in front of your agents. The directory is only as trustworthy as the local processes you run, which on a single-user machine means: your own agents.

## Tests

```sh
./test/run-tests.sh
```

Runs against a throwaway `LOVE_LETTERS_DIR` and throwaway git repos. Nothing touches real config; install/uninstall are tested against a fake `$HOME`.
