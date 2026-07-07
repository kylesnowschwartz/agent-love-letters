#!/usr/bin/env bash
# Unit tests for the love-letters CLI. Everything runs against a throwaway
# LOVE_LETTERS_DIR and throwaway git repos; nothing touches real config.
set -euo pipefail

BIN="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/bin/love-letters"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

export LOVE_LETTERS_DIR="$WORK/mailboxes"
export HOME_REAL="$HOME"

REPO_A="$WORK/repo-a"
REPO_B="$WORK/repo-b"
git init -q "$REPO_A"
git init -q "$REPO_B"

PASS=0; FAIL=0
ok()   { PASS=$((PASS+1)); printf 'ok   %s\n' "$1"; }
fail() { FAIL=$((FAIL+1)); printf 'FAIL %s\n     %s\n' "$1" "${2:-}"; }

assert_contains() { # name haystack needle
  case "$2" in *"$3"*) ok "$1" ;; *) fail "$1" "expected to contain: $3 | got: $2" ;; esac
}
assert_empty() { # name value
  [ -z "$2" ] && ok "$1" || fail "$1" "expected empty, got: $2"
}
assert_eq() { # name actual expected
  [ "$2" = "$3" ] && ok "$1" || fail "$1" "expected: $3 | got: $2"
}

# --- send ------------------------------------------------------------------

(cd "$REPO_A" && "$BIN" send --to "$REPO_B" --subject "the cache" "Beware the cache layer." 2>/dev/null)
key="$(printf '%s' "$(cd "$REPO_B" && pwd -P)" | tr '/' '-')"
count="$(find "$LOVE_LETTERS_DIR/$key/new" -name '*.md' | wc -l | tr -d ' ')"
assert_eq "send creates one pending letter" "$count" "1"

letter="$(find "$LOVE_LETTERS_DIR/$key/new" -name '*.md' | head -1)"
assert_contains "letter records sender repo" "$(cat "$letter")" "from: $(cd "$REPO_A" && pwd -P)"
assert_contains "letter records subject" "$(cat "$letter")" "subject: the cache"

echo "A letter from stdin." | (cd "$REPO_A" && "$BIN" send --to "$REPO_B" 2>/dev/null)
count="$(find "$LOVE_LETTERS_DIR/$key/new" -name '*.md' | wc -l | tr -d ' ')"
assert_eq "stdin body accepted, two pending" "$count" "2"

if (cd "$REPO_A" && "$BIN" send --to "$REPO_B" </dev/null 2>/dev/null); then
  fail "empty letter rejected" "send succeeded with empty body"
else
  ok "empty letter rejected"
fi

if "$BIN" send --to "$WORK/nonexistent" "hi" 2>/dev/null; then
  fail "nonexistent recipient rejected" "send succeeded"
else
  ok "nonexistent recipient rejected"
fi

# Sending to a subdirectory should land in the repo-toplevel mailbox.
mkdir -p "$REPO_B/deep/dir"
(cd "$REPO_A" && "$BIN" send --to "$REPO_B/deep/dir" "Subdir-addressed." 2>/dev/null)
count="$(find "$LOVE_LETTERS_DIR/$key/new" -name '*.md' | wc -l | tr -d ' ')"
assert_eq "subdir address resolves to repo toplevel" "$count" "3"

# --- peek / deliver --------------------------------------------------------

peeked="$(cd "$REPO_B" && "$BIN" peek)"
assert_contains "peek shows letters" "$peeked" "Beware the cache layer."
count="$(find "$LOVE_LETTERS_DIR/$key/new" -name '*.md' | wc -l | tr -d ' ')"
assert_eq "peek does not consume" "$count" "3"

delivered="$(cd "$REPO_B" && "$BIN" deliver)"
assert_contains "deliver shows count" "$delivered" "3 love letters"
assert_contains "deliver shows all bodies" "$delivered" "A letter from stdin."
count="$(find "$LOVE_LETTERS_DIR/$key/new" -name '*.md' | wc -l | tr -d ' ')"
assert_eq "deliver consumes pending" "$count" "0"
count="$(find "$LOVE_LETTERS_DIR/$key/cur" -name '*.md' | wc -l | tr -d ' ')"
assert_eq "delivered letters archived to cur" "$count" "3"

second="$(cd "$REPO_B" && "$BIN" deliver)"
assert_empty "second deliver is silent (once-only)" "$second"

empty_repo_deliver="$(cd "$REPO_A" && "$BIN" deliver)"
assert_empty "deliver with no mailbox is silent" "$empty_repo_deliver"

# --- deliver --json --------------------------------------------------------

(cd "$REPO_A" && "$BIN" send --to "$REPO_B" --subject "json test" "Structured." 2>/dev/null)
json="$(cd "$REPO_B" && "$BIN" deliver --json)"
assert_eq "json deliver: subject" "$(jq -r '.[0].subject' <<<"$json")" "json test"
assert_eq "json deliver: body" "$(jq -r '.[0].body' <<<"$json")" "Structured."

# --- list -------------------------------------------------------------------

listing="$("$BIN" list)"
assert_contains "list shows recipient repo" "$listing" "$(cd "$REPO_B" && pwd -P)"
assert_contains "list shows counts" "$listing" "0 pending, 4 delivered"

# --- hook adapter ------------------------------------------------------------

(cd "$REPO_A" && "$BIN" send --to "$REPO_B" --subject "hook test" "Via the hook." 2>/dev/null)
hook_out="$(printf '{"session_id":"t","cwd":"%s","hook_event_name":"SessionStart","source":"startup"}' "$REPO_B" | "$BIN" hook claude)"
assert_eq "hook emits SessionStart JSON" "$(jq -r '.hookSpecificOutput.hookEventName' <<<"$hook_out")" "SessionStart"
assert_contains "hook context contains letter" "$(jq -r '.hookSpecificOutput.additionalContext' <<<"$hook_out")" "Via the hook."

hook_again="$(printf '{"cwd":"%s"}' "$REPO_B" | "$BIN" hook claude)"
assert_empty "hook is silent when mailbox empty" "$hook_again"

hook_nocwd="$(printf '{}' | "$BIN" hook claude)"
assert_empty "hook is silent without cwd" "$hook_nocwd"

hook_badcwd="$(printf '{"cwd":"/nope/nope"}' | "$BIN" hook claude)"
assert_empty "hook is silent for missing cwd dir" "$hook_badcwd"

# --- install / uninstall (against a fake HOME) -------------------------------

FAKE_HOME="$WORK/fake-home"
mkdir -p "$FAKE_HOME/.claude" "$FAKE_HOME/.codex" "$FAKE_HOME/.pi/agent/extensions"
printf '{"model":"opus"}\n' > "$FAKE_HOME/.claude/settings.json"
printf '{"hooks":{"Stop":[{"hooks":[{"type":"command","command":"existing"}]}]}}\n' > "$FAKE_HOME/.codex/hooks.json"

HOME="$FAKE_HOME" "$BIN" install all 2>/dev/null
installed="$(jq -r '.hooks.SessionStart[0].hooks[0].command' "$FAKE_HOME/.claude/settings.json")"
assert_contains "claude install adds hook" "$installed" "hook claude"
assert_eq "claude install preserves settings" "$(jq -r '.model' "$FAKE_HOME/.claude/settings.json")" "opus"
assert_eq "codex install preserves existing hooks" "$(jq -r '.hooks.Stop[0].hooks[0].command' "$FAKE_HOME/.codex/hooks.json")" "existing"
assert_contains "codex install adds SessionStart" "$(jq -r '.hooks.SessionStart[0].hooks[0].command' "$FAKE_HOME/.codex/hooks.json")" "hook codex"
[ -L "$FAKE_HOME/.pi/agent/extensions/agent-love-letters" ] && ok "pi install creates symlink" || fail "pi install creates symlink" "no symlink"

HOME="$FAKE_HOME" "$BIN" install claude 2>/dev/null
n="$(jq '.hooks.SessionStart | length' "$FAKE_HOME/.claude/settings.json")"
assert_eq "install is idempotent" "$n" "1"

HOME="$FAKE_HOME" "$BIN" uninstall all 2>/dev/null
assert_eq "claude uninstall removes hook" "$(jq '.hooks.SessionStart // [] | length' "$FAKE_HOME/.claude/settings.json")" "0"
assert_eq "codex uninstall keeps other hooks" "$(jq -r '.hooks.Stop[0].hooks[0].command' "$FAKE_HOME/.codex/hooks.json")" "existing"
[ ! -e "$FAKE_HOME/.pi/agent/extensions/agent-love-letters" ] && ok "pi uninstall removes symlink" || fail "pi uninstall removes symlink" "still there"

# --- install --project (repo-local claude settings) --------------------------

PROJ="$WORK/proj"
git init -q "$PROJ"
(cd "$PROJ" && "$BIN" install claude --project 2>/dev/null)
assert_contains "project install writes repo settings" \
  "$(jq -r '.hooks.SessionStart[0].hooks[0].command' "$PROJ/.claude/settings.json")" "hook claude"
(cd "$PROJ" && "$BIN" install claude --project 2>/dev/null)
assert_eq "project install is idempotent" "$(jq '.hooks.SessionStart | length' "$PROJ/.claude/settings.json")" "1"
(cd "$PROJ" && "$BIN" uninstall claude --project 2>/dev/null)
assert_eq "project uninstall removes hook" "$(jq '.hooks.SessionStart // [] | length' "$PROJ/.claude/settings.json")" "0"
if "$BIN" install codex --project 2>/dev/null; then
  fail "--project rejected for codex" "install succeeded"
else
  ok "--project rejected for codex"
fi

# --- summary -----------------------------------------------------------------

printf '\n%d passed, %d failed\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ]
