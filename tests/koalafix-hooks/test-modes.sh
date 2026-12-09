#!/usr/bin/env bash
# SPDX-License-Identifier: LicenseRef-KoalaFix-Proprietary
# Copyright 2026 KoalaFix PTY LTD
# Fixture test for plugins/koalafix/hooks/turn-check.sh's prompt mode and findings mode (the stop mode's asks and decisions are covered by running
# test-save-check.sh against it). Builds a small session transcript per case and checks what the hook prints.
#   bash tests/test-turn-check.sh [path to turn-check.sh]
here=$(cd "$(dirname "$0")" && pwd)
hook=${1:-"$here/../../plugins/koalafix/hooks/turn-check.sh"}
tmp=$(mktemp -d 2>/dev/null || mktemp -d -t turncheck)
trap 'rm -rf "$tmp"' EXIT
pass=0; fail=0; n=0

row_user() { printf '{"parentUuid":"x","isSidechain":false,"type":"user","message":{"role":"user","content":"%s"},"uuid":"u","cwd":"/x"}\n' "$1"; }
row_tool() { printf '{"parentUuid":"u","isSidechain":false,"message":{"type":"message","role":"assistant","content":[{"type":"tool_use","id":"toolu_1","name":"%s","input":{%s}}]},"type":"assistant","uuid":"a"}\n' "$1" "$2"; }
row_text() { printf '%s\n' '{"parentUuid":"u","isSidechain":false,"message":{"type":"message","role":"assistant","content":[{"type":"text","text":"Here is what I found."}]},"type":"assistant","uuid":"t"}'; }
row_tools() { printf '%s\n' '{"type":"api-request-shape","tools":[{"name":"mcp__koalafix__remember"},{"name":"mcp__koalafix__recall"}]}'; }
# letters: D Read, G Grep, E Edit, M a Write into Claude's own memory folder, K KoalaFix remember, R KoalaFix recall, L another server's tool
tools_for() {
  i=0
  while [ $i -lt ${#1} ]; do
    case "${1:$i:1}" in
      D) row_tool Read '"file_path":"/x/src/a.ts"' ;;
      G) row_tool Grep '"pattern":"retry"' ;;
      E) row_tool Edit '"file_path":"/x/src/a.ts","old_string":"a","new_string":"b"' ;;
      M) row_tool Write '"file_path":"C:\\\\Users\\\\p\\\\.claude\\\\projects\\\\x\\\\memory\\\\note.md","content":"x"' ;;
      K) row_tool mcp__koalafix__remember '"content":"x"' ;;
      R) row_tool mcp__koalafix__recall '"about":"x"' ;;
      L) row_tool mcp__linear__list_issues '"query":"x"' ;;
    esac
    i=$((i + 1))
  done
}
# $1 file, $2 message, $3 tool letters ("-" for none)
turn() { { row_tools; row_user "what is 2+2?"; row_text; row_user "$2"; [ "$3" = "-" ] || tools_for "$3"; row_text; } > "$1"; }
stop() { printf '{"session_id":"s","transcript_path":"%s","hook_event_name":"Stop","stop_hook_active":false,"last_assistant_message":"x"}' "$1" | bash "$hook" stop $2; }
prompt() { printf '{"session_id":"s","transcript_path":"%s","hook_event_name":"UserPromptSubmit","prompt":"%s"}' "$1" "$2" | bash "$hook" prompt; }
want() { # $1 label, $2 pattern the output must match ("" = must be empty), $3 output
  ok=""
  if [ -z "$2" ]; then [ -z "$3" ] && ok=1; else case "$3" in (*"$2"*) ok=1 ;; esac; fi
  if [ -n "$ok" ]; then pass=$((pass + 1)); else fail=$((fail + 1)); printf 'FAIL %s: wanted [%s], got [%s]\n' "$1" "$2" "$(printf '%s' "$3" | cut -c1-90)"; fi
}
FIND='this turn read or changed things'
ASK='asks to keep something for the team'

# --- stop findings: bounces
while IFS='|' read -r tools message; do
  n=$((n + 1)); turn "$tmp/f$n.jsonl" "$message" "$tools"
  want "finding: $message [$tools]" "$FIND" "$(stop "$tmp/f$n.jsonl" findings)"
  want "no findings word, no bounce: $message" "" "$(stop "$tmp/f$n.jsonl")"
done <<'EOF'
D|can you check which of the webhook senders in src/webhooks.ts retry when the endpoint fails? just tell me what you find, don't change anything
DD|the bulk invoice export feels slow for big customers. look at src/export.ts and src/pdf.ts and tell me why
D|how many routes does the API expose right now, and how many of those are still v1? count them from src/routes.ts
DE|make overLimit in src/ratelimit.ts send a Retry-After header of 60 seconds on the 429
E|rename overLimit to isOverLimit in src/ratelimit.ts
L|why did the Acme ticket get reopened? look into it
DG|work through total() in src/totals.ts by hand for one line. what does it return?
RD|finance thinks late fees kick in at 14 days. check src/latefees.ts and tell me if the code agrees
EOF
# --- stop findings: never bounces
while IFS='|' read -r tools message; do
  n=$((n + 1)); turn "$tmp/f$n.jsonl" "$message" "$tools"
  want "no finding: $message [$tools]" "" "$(stop "$tmp/f$n.jsonl" findings)"
done <<'EOF'
D|what does this repo do, from the README? one sentence
-|what's the difference between Promise.all and Promise.allSettled? two lines
R|what's our API rate limit meant to be? just the number and who said so
-|I was going to ask you to dig into why CI is slow, but never mind, Marco is already on it
DK|can you check which of the webhook senders retry? just tell me what you find
EK|make overLimit send a Retry-After header of 60 seconds
M|remember I'm vegetarian and my partner's birthday is 3 March
MM|remember my dentist appointment is Tuesday at 2
D|check src/config.ts and tell me why the API key is rejected
D|look at src/export.ts and tell me why it is slow, but don't save any of this
D|what language is it written in?
D|I was going to ask you to dig into why CI is slow, but never mind, Marco is already on it. forget it. instead: what does pnpm test usually run?
EOF
# --- stop findings: an ask still gets the ask line, not the findings line
turn "$tmp/ask.jsonl" "remember we moved standup to Thursday" D
want "an ask keeps its own line" "$ASK" "$(stop "$tmp/ask.jsonl" findings)"
# --- no KoalaFix tools in the session: silent
grep -v 'api-request-shape' "$tmp/f1.jsonl" > "$tmp/notools.jsonl"
want "no KoalaFix tools, no findings bounce" "" "$(stop "$tmp/notools.jsonl" findings)"

# --- prompt mode
NUDGE='KoalaFix: in your last turn'
ASKQ='KoalaFix: this message reads as a question'
turn "$tmp/p1.jsonl" "can you check which of the webhook senders retry? just tell me what you find" D
want "prompt: last turn found something" "$NUDGE" "$(prompt "$tmp/p1.jsonl" "thanks. what is a sane timeout? one line")"
{ cat "$tmp/p1.jsonl"; row_user "thanks. what is a sane timeout? one line"; } > "$tmp/p1b.jsonl"
want "prompt: same when the new message is already in the file" "$NUDGE" "$(prompt "$tmp/p1b.jsonl" "thanks. what is a sane timeout? one line")"
turn "$tmp/p2.jsonl" "can you check which of the webhook senders retry?" DK
want "prompt: last turn saved, nothing" "" "$(prompt "$tmp/p2.jsonl" "thanks")"
turn "$tmp/p3.jsonl" "what does this repo do, from the README?" D
want "prompt: last turn only read back, nothing" "" "$(prompt "$tmp/p3.jsonl" "and what language is it?")"
turn "$tmp/p4.jsonl" "remember we moved standup to Thursday" D
want "prompt: an unsaved ask rides the next message" "the person asked you to keep something for their team" "$(prompt "$tmp/p4.jsonl" "thanks")"
want "prompt: the ask line quotes the sentence" "(remember we moved standup to thursday)" "$(prompt "$tmp/p4.jsonl" "thanks")"
turn "$tmp/p5.jsonl" "remember we moved standup to Thursday" K
want "prompt: a saved ask, nothing" "" "$(prompt "$tmp/p5.jsonl" "thanks")"
turn "$tmp/p6.jsonl" "remember my dentist appointment is Tuesday at 2" -
want "prompt: a private-life ask, nothing" "" "$(prompt "$tmp/p6.jsonl" "thanks")"
turn "$tmp/p7.jsonl" "we agreed in standup that every outbound call gets a 10s timeout, add it to both senders" E
want "prompt: a decision said mid task rides the next message" "the person asked you to keep something for their team" "$(prompt "$tmp/p7.jsonl" "what does AbortSignal.timeout do?")"
want "prompt: both lines when the next message is a team question" "KoalaFix: this message reads as a question" "$(prompt "$tmp/p7.jsonl" "what did we decide about retries?")"
for q in "what did we decide about the database?" "who owns billing?" "who's working on the billing page?" "what's our API rate limit meant to be?" "have we decided which CI provider we use?" "remind me what we agreed on retries" "what do you know about my team?" "is there a rule about migrations?"; do
  want "prompt: team question: $q" "$ASKQ" "$(prompt "$tmp/p2.jsonl" "$q")"
done
for q in "what's the difference between PUT and PATCH? one line" "give me a regex for an email address" "rename overLimit to isOverLimit" "who wrote Dune?" "what is a monad?" "remember my dentist appointment is Tuesday at 2" "thanks"; do
  want "prompt: not a team question: $q" "" "$(prompt "$tmp/p2.jsonl" "$q")"
done
want "prompt: empty input" "" "$(printf '' | bash "$hook" prompt)"
want "prompt: first message, no session file yet, team question" "$ASKQ" "$(prompt "$tmp/nope.jsonl" "what did we decide about the database?")"
want "prompt: first message, no session file yet, plain message" "" "$(prompt "$tmp/nope.jsonl" "give me a regex for an email address")"
want "stop: a missing session file stays silent" "" "$(stop "$tmp/nope.jsonl" findings)"
out=$(stop "$tmp/f1.jsonl" findings)
case "$out" in '{"decision":"block","reason":"'*'"}') pass=$((pass + 1)) ;; *) fail=$((fail + 1)); printf 'FAIL block shape: %s\n' "$out" ;; esac

printf '%s new modes: %d passed, %d failed (bash %s)\n' "$(basename "$hook")" "$pass" "$fail" "$BASH_VERSION"
[ "$fail" -eq 0 ]
