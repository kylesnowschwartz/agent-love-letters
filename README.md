```text
 ~/Code/api                                                                   ~/Code/frontend
 ──────────                                                                   ───────────────

 > claude, send a love letter to the frontend repo: lodash CVE, we bumped to 4.17.23

 (ノ´ з `)ノ
 "letter sent 💌"
                     \
                      💌   ...sleeps in the mailbox...
                       \
                                                          (next morning, a session starts)

                                              💌 A love letter arrived for this repo.  <
                                 "oh wow — a CVE in our lodash pin?! bumping it now"  <
                                                                           (˶ᵔ ᵕ ᵔ˶)  <
                       /
                      💌
                     /
 > claude, any mail?

 (´ ▽ `)
 "frontend wrote back: patched, with thanks"

       · you speak English · agents handle the post · delivered once, next session ·
```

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

Two one-time steps: wire your machine to receive, and teach your agents to send.

```sh
# 1. Receive: wire session-start hooks into your harnesses (run it yourself,
#    not through an agent; it edits your harness configs)
npm install -g agent-love-letters
love-letters install all           # or: install claude | codex | pi

# 2. Send: install the skill into every agent you use (Claude Code, Codex,
#    Cursor, opencode, and ~70 others via Vercel's skills CLI)
npx skills add kylesnowschwartz/agent-love-letters
```

After that, in any project: "send a letter about this to ~/Code/other-project" and the agent handles it. Sending needs no configuration at all; only receiving needs step 1.

To scope receiving to a single repo instead of the whole machine, run `love-letters install claude --project` inside it. That writes the hook to the repo's own `.claude/settings.json` (a normal working-tree edit, safe for an agent to make), so it's also the committable, per-project option. Claude Code only for now; Codex and pi hooks are global.

`install` wires a session-start adapter into each harness:

| Harness | What install does | Delivery mechanism |
|---|---|---|
| Claude Code | Adds a `SessionStart` command hook to `~/.claude/settings.json` | Hook stdout becomes `additionalContext` |
| Codex | Adds a `SessionStart` hook to `~/.codex/hooks.json` (same schema) | Same as Claude |
| pi | Symlinks `adapters/pi/` into `~/.pi/agent/extensions/` | Extension injects pending letters into each turn |

Codex requires a one-time trust grant for new hooks: the first interactive `codex` you launch after installing will prompt to trust the love-letters hook. Approve it once and every later session, including headless `codex exec`, delivers mail. Until then Codex silently skips the hook.

The pi adapter delivers before each agent turn rather than at session start, for two reasons: a session that dies before its first turn (auth failure, instant exit) leaves mail pending instead of consuming it unseen, and letters sent mid-session arrive on your next prompt.

JSON configs are backed up to `<file>.love-letters-bak` before the first edit. `love-letters uninstall all` removes everything install added. Running harness sessions pick up hook changes on restart (`/reload` in pi).

Requires node >= 18. `git` is used to resolve repo roots when available.

## Commands

```
love-letters send --to <repo> [--subject <s>] [--from <repo>] [message...]
love-letters deliver [--repo <path>] [--keep] [--json]
love-letters peek [--repo <path>]
love-letters list [--json]
love-letters hook <claude|codex>
love-letters install|uninstall [claude|codex|pi|all] [--project]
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
