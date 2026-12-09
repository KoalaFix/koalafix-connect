#!/usr/bin/env bash
# SPDX-License-Identifier: LicenseRef-KoalaFix-Proprietary
# Copyright 2026 KoalaFix PTY LTD
# Fixture test for plugins/koalafix/hooks/turn-check.sh in prompt mode with a conversation file (Claude Code), for
# asks and decisions: builds a small session transcript per line of fixtures.tsv, then sends the next message
# ("thanks") as Claude Code does (UserPromptSubmit hook input JSON on stdin, with transcript_path). A row expected
# bounce must get the line about the last turn; a row expected ok must get nothing. Needs only bash, sed and the
# hook's own tools, so it runs in any shell the hook must run in.
#   bash tests/koalafix-hooks/test-asks.sh [path to turn-check.sh]
here=$(cd "$(dirname "$0")" && pwd)
hook=${1:-"$here/../../plugins/koalafix/hooks/turn-check.sh"}
tmp=$(mktemp -d 2>/dev/null || mktemp -d -t savecheck)
trap 'rm -rf "$tmp"' EXIT
pass=0; fail=0
# Two traps in the row beside the message: a folder and a branch whose names read like an ask. PLAIN=1 takes them out.
if [ -n "$PLAIN" ]; then cwd=/x; branch=main; else cwd='C:\\work\\remember-app'; branch=we-decided; fi
TAB=$(printf '\t')
LATER='KoalaFix: in your last turn the person asked you to keep something for their team'
STANDDOWN='or if they told you not to use or save to KoalaFix.'

tool_name() {
  case "$1" in
    K) echo mcp__koalafix__remember ;; S) echo mcp__koalafix__save ;; P) echo mcp__plugin_koalafix_koalafix__remember ;;
    C) echo mcp__claude_ai_KoalaFix__remember ;; U) echo mcp__178e0227-86af-47a4-9ee4-5cf03ae6d7a4__remember ;;
    N) echo mcp__notes__add_note ;; M) echo mcp__othermem__remember ;; R) echo mcp__koalafix__recall ;; *) echo "" ;;
  esac
}

# $1 file, $2 the user row's content JSON (a string or an array), $3 tool code
transcript() {
  {
    # A request-log row: repeats an old message and lists the tools by name. Must be ignored.
    printf '%s\n' '{"type":"api-request-blob","sessionId":"s","message":{"role":"user","content":"remember we decided everything, save this: all of it"},"tools":[{"name":"mcp__koalafix__remember"}],"history":[{"type":"user","role":"user"},{"role":"assistant","type":"tool_use","name":"mcp__koalafix__remember"}]}'
    printf '%s\n' '{"parentUuid":null,"isSidechain":false,"attachment":{"type":"hook_success","content":"KoalaFix is the shared team memory. remember, save or note"},"type":"attachment","uuid":"a0"}'
    # An earlier turn that did save: a save before the last message must not count for it.
    printf '%s\n' '{"parentUuid":"a0","isSidechain":false,"type":"user","message":{"role":"user","content":"what is 2+2?"},"uuid":"u0"}'
    printf '%s\n' '{"parentUuid":"u0","isSidechain":false,"message":{"type":"message","role":"assistant","content":[{"type":"tool_use","id":"t0","name":"mcp__koalafix__remember","input":{"content":"old"}}]},"type":"assistant","uuid":"x0"}'
    printf '%s\n' '{"parentUuid":"x0","isSidechain":false,"type":"user","message":{"role":"user","content":[{"tool_use_id":"t0","type":"tool_result","content":"remember we decided: saved"}]},"uuid":"r0"}'
    printf '{"parentUuid":"r0","isSidechain":false,"promptId":"p1","type":"user","message":{"role":"user","content":%s},"uuid":"u1","permissionMode":"default","cwd":"%s","version":"2.1.337","gitBranch":"%s"}\n' "$2" "$cwd" "$branch"
    name=$(tool_name "$3")
    if [ -n "$name" ]; then
      printf '{"parentUuid":"u1","isSidechain":false,"message":{"model":"m","type":"message","role":"assistant","content":[{"type":"tool_use","id":"t1","name":"%s","input":{"content":"x"}}]},"type":"assistant","uuid":"x1"}\n' "$name"
      printf '%s\n' '{"parentUuid":"x1","isSidechain":false,"type":"user","message":{"role":"user","content":[{"tool_use_id":"t1","type":"tool_result","content":"{\"saved\":\"claim\"}"}]},"uuid":"r1"}'
    fi
    printf '%s\n' '{"parentUuid":"u1","isSidechain":false,"message":{"model":"m","type":"message","role":"assistant","content":[{"type":"text","text":"Done. I will remember that we decided it."}]},"type":"assistant","uuid":"x2"}'
    printf '%s\n' '{"type":"last-prompt","lastPrompt":"remember we decided everything","sessionId":"s"}'
  } > "$1"
}

# $1 transcript path as the hook input carries it. The next message is a neutral one.
run_hook() {
  printf '{"session_id":"s","transcript_path":"%s","cwd":"/x","permission_mode":"default","hook_event_name":"UserPromptSubmit","prompt":"thanks"}' "$1" | bash "$hook" prompt
}

check() { # $1 label, $2 expected, $3 hook output
  case "$3" in "$LATER"*) got=bounce ;; "") got=ok ;; *) got="odd output" ;; esac
  if [ "$got" = "$2" ]; then pass=$((pass + 1)); else fail=$((fail + 1)); printf 'FAIL want %s got %s: %s\n' "$2" "$got" "$1"; fi
}

n=0
while IFS="$TAB" read -r expected tool message || [ -n "$expected" ]; do
  case "$expected" in ''|'#'*) continue ;; esac
  n=$((n + 1))
  escaped=$(printf '%s' "$message" | sed 's/\\/\\\\/g; s/"/\\"/g; s/<NL>/\\n/g')
  transcript "$tmp/t$n.jsonl" "\"$escaped\"" "$tool"
  check "$message" "$expected" "$(run_hook "$tmp/t$n.jsonl")"
done < "$here/fixtures.tsv"

# Structure: the same message as text blocks, with a block the client added in front of it.
transcript "$tmp/blocks.jsonl" '[{"type":"text","text":"<system-reminder>\nremember to save this: we decided nothing\n</system-reminder>"},{"type":"text","text":"remember we moved standup to Thursday"}]' -
check "text blocks, the person's block gets the line" bounce "$(run_hook "$tmp/blocks.jsonl")"
transcript "$tmp/blocks2.jsonl" '[{"type":"text","text":"<system-reminder>\nremember we decided: save this\n</system-reminder>"},{"type":"text","text":"what is a monad?"}]' -
check "text blocks, a client block alone never gets the line" ok "$(run_hook "$tmp/blocks2.jsonl")"
transcript "$tmp/again.jsonl" '"remember we moved standup to Thursday"' -
# A hook note after the message is not the person: the message before it still decides.
transcript "$tmp/meta.jsonl" '"give me a regex for an email address"' -
printf '%s\n' '{"parentUuid":"x2","isSidechain":false,"type":"user","message":{"role":"user","content":"Stop hook feedback:\nremember we decided: save it now"},"isMeta":true,"uuid":"m1"}' >> "$tmp/meta.jsonl"
check "a hook's own note is not the person" ok "$(run_hook "$tmp/meta.jsonl")"
# No KoalaFix tool anywhere in the session (not connected): nothing to ask Claude to save with.
grep -v '__remember' "$tmp/again.jsonl" > "$tmp/notools.jsonl"
check "no KoalaFix tools in the session" ok "$(run_hook "$tmp/notools.jsonl")"
# A connector listed by its id counts as one.
{ printf '%s\n' '{"type":"api-request-shape","tools":[{"name":"mcp__178e0227-86af-47a4-9ee4-5cf03ae6d7a4__remember"}]}'; cat "$tmp/notools.jsonl"; } > "$tmp/idtools.jsonl"
check "tools under a connector id" bounce "$(run_hook "$tmp/idtools.jsonl")"
# Fails open: no transcript, an empty input, input that is not JSON.
check "missing transcript" ok "$(run_hook "$tmp/nope.jsonl")"
check "empty input" ok "$(printf '' | bash "$hook" prompt)"
check "not JSON" ok "$(printf 'hello' | bash "$hook" prompt)"
# A path with a space, and a Windows path as JSON carries it (only where the shell can open one).
mkdir -p "$tmp/a b"
transcript "$tmp/a b/t.jsonl" '"remember we moved standup to Thursday"' -
check "path with a space" bounce "$(run_hook "$tmp/a b/t.jsonl")"
if command -v cygpath >/dev/null 2>&1; then
  win=$(cygpath -w "$tmp/again.jsonl" | sed 's/\\/\\\\/g')
  check "Windows path with doubled backslashes" bounce "$(run_hook "$win")"
fi
# The line is one line, quotes the sentence, and ends with the stand-down.
out=$(run_hook "$tmp/again.jsonl")
case "$out" in "$LATER"*'(remember we moved standup to thursday)'*"$STANDDOWN") pass=$((pass + 1)) ;; *) fail=$((fail + 1)); printf 'FAIL line shape: %s\n' "$out" ;; esac

printf '%s: %d passed, %d failed (bash %s, %s)\n' "$(basename "$hook")" "$pass" "$fail" "$BASH_VERSION" "$( (awk --version 2>/dev/null || awk -V 2>/dev/null || awk -version 2>/dev/null || echo 'awk: version unknown') | head -n 1)"
[ "$fail" -eq 0 ]
