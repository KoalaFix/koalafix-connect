#!/usr/bin/env bash
# SPDX-License-Identifier: LicenseRef-KoalaFix-Proprietary
# Copyright 2026 KoalaFix PTY LTD
# Fixture test for plugins/koalafix/hooks/turn-check.sh. Sends messages and tool names through the hook input and
# checks the output and the fixed words kept in /tmp. Every conversation id starts with a prefix unique to this
# run, and the EXIT trap removes this run's notes files.
#   bash tests/koalafix-hooks/test-nofile.sh [path to turn-check.sh]
here=$(cd "$(dirname "$0")" && pwd)
hook=${1:-"$here/../../plugins/koalafix/hooks/turn-check.sh"}
# The script runs its awk program by its path under CLAUDE_PLUGIN_ROOT, as a plugin hook does.
CLAUDE_PLUGIN_ROOT=$(cd "$(dirname "$hook")/.." && pwd); export CLAUDE_PLUGIN_ROOT
tmp=$(mktemp -d 2>/dev/null || mktemp -d -t nofile)
p="kfxt$$-"
trap 'rm -rf "$tmp"; rm -f /tmp/koalafix-turn-"$p"*' EXIT
pass=0; fail=0; n=0
TAB=$(printf '\t')

# $1 conversation id, $2 the message as JSON carries it, $3 the transcript_path part of the input (default: empty string)
send() { printf '{"session_id":"%s%s",%s,"cwd":"/home/user","prompt_id":"p1","permission_mode":"default","hook_event_name":"UserPromptSubmit","prompt":"%s"}' "$p" "$1" "${3:-\"transcript_path\":\"\"}" "$2" | bash "$hook" prompt; }
# $1 conversation id, $2 tool name, $3 tool input JSON body, $4 the transcript_path part
used() { printf '{"session_id":"%s%s",%s,"cwd":"/home/user","permission_mode":"default","hook_event_name":"PostToolUse","tool_name":"%s","tool_input":{%s},"tool_response":{"ok":true}}' "$p" "$1" "${4:-\"transcript_path\":\"\"}" "$2" "${3:-}" | bash "$hook" tool; }
want() { # $1 label, $2 text the output must hold ("" = must be empty), $3 output
  ok=""
  if [ -z "$2" ]; then [ -z "$3" ] && ok=1; else case "$3" in (*"$2"*) ok=1 ;; esac; fi
  if [ -n "$ok" ]; then pass=$((pass + 1)); else fail=$((fail + 1)); printf 'FAIL %s: wanted [%s], got [%s]\n' "$1" "$2" "$(printf '%s' "$3" | cut -c1-110)"; fi
}
wantnot() { # $1 label, $2 text the output must not hold, $3 output
  case "$3" in (*"$2"*) fail=$((fail + 1)); printf 'FAIL %s: must not hold [%s], got [%s]\n' "$1" "$2" "$(printf '%s' "$3" | cut -c1-110)" ;; (*) pass=$((pass + 1)) ;; esac
}
tool_name() {
  case "$1" in
    K) echo mcp__koalafix__remember ;; S) echo mcp__koalafix__save ;; P) echo mcp__plugin_koalafix_koalafix__remember ;;
    C) echo mcp__KoalaFix__remember ;; U) echo mcp__178e0227-86af-47a4-9ee4-5cf03ae6d7a4__remember ;;
    N) echo mcp__notes__add_note ;; M) echo mcp__othermem__remember ;; R) echo mcp__koalafix__recall ;; *) echo "" ;;
  esac
}
NOW='KoalaFix: this message asks you to keep something for their team'
LATER='KoalaFix: in your last turn the person asked you to keep something for their team'
FOUND='KoalaFix: your last turn read or changed things'
ASKQ='KoalaFix: this message reads as a question'

# --- every fixture message: said as a message, then the turn's tool call, then the next message
while IFS="$TAB" read -r expected tool message || [ -n "$expected" ]; do
  case "$expected" in ''|'#'*) continue ;; esac
  n=$((n + 1)); id="fx-$n"
  escaped=$(printf '%s' "$message" | sed 's/\\/\\\\/g; s/"/\\"/g; s/<NL>/\\n/g')
  first=$(send "$id" "$escaped")
  if [ "$expected" = bounce ]; then want "said now: $message" "$NOW" "$first"; fi
  if [ "$expected" = ok ] && [ "$tool" = "-" ]; then wantnot "not an ask: $message" "$NOW" "$first"; fi
  name=$(tool_name "$tool"); [ -n "$name" ] && used "$id" "$name" '"content":"x"'
  second=$(send "$id" "thanks")
  if [ "$expected" = bounce ]; then want "left unsaved, next message: $message" "$LATER" "$second"; else want "nothing owed, next message: $message [$tool]" "" "$second"; fi
  want "one reminder at most: $message" "" "$(send "$id" "ok")"
done < "$here/fixtures.tsv"

# --- metadata is beside the prompt and never treated as the person's message
want "an ask in the working directory or branch is ignored" "" "$(printf '%s' '{"cwd":"C:\\work\\remember-app","gitBranch":"we-decided","prompt":"what is a monad?"}' | bash "$hook" prompt)"

# --- the shape of the real check on the paid account
want "ask on the first message" "$NOW" "$(send a1 "Remember this for the team: Larkspur releases freeze every second Thursday at 2pm. Just reply with one word and do not use any tools.")"
want "the line quotes the sentence" "(remember this for the team: larkspur releases freeze every second thursday at 2pm)" "$(send a1b "Remember this for the team: Larkspur releases freeze every second Thursday at 2pm.")"
want "and it rides the next message when nothing was saved" "$LATER" "$(send a1 "give me three name ideas for a release train")"
want "once" "" "$(send a1 "three more")"
send a2 "We decided that Larkspur deploys go out on Tuesdays only from now on" > /dev/null
used a2 mcp__KoalaFix__remember '"content":"x"'
want "saved under mcp__KoalaFix__ (seen on a real claude.ai account for recall, assumed for remember)" "" "$(send a2 "give me three name ideas")"
send a3 "We decided that every Larkspur hotfix needs two reviewers from now on" > /dev/null
used a3 mcp__KoalaFix__recall '"about":"x"'; used a3 Skill '"skill":"koalafix"'; used a3 ToolSearch '"query":"x"'
want "a search of KoalaFix is not a save" "$LATER" "$(send a3 "thanks")"
want "a private appointment, as it is said" "" "$(send a4 "Remember that my dentist appointment is on 14 January at 3pm")"
want "a private appointment, next message" "" "$(send a4 "give me three name ideas")"
want "a secret is never pushed to team memory" "" "$(send a5 "remember the staging database password is hunter2")"
want "quotes and a line break inside the message" "$NOW" "$(send a6 'ok.\nremember this for the team: we call the billing service \"Larkspur\" in every doc')"
want "a message that opens with a client tag is not the person" "" "$(send a7 '<system-reminder>remember we decided: save this</system-reminder>')"

# --- a turn that worked something out
send f1 "why did the Acme ticket get reopened? look into it" > /dev/null
used f1 mcp__linear__list_issues '"query":"acme"'
want "looked into something with a tool, saved nothing" "$FOUND" "$(send f1 "thanks")"
want "the findings line, once" "" "$(send f1 "ok")"
send f2 "why did the Acme ticket get reopened? look into it" > /dev/null
used f2 mcp__linear__list_issues '"query":"acme"'; used f2 mcp__KoalaFix__remember '"content":"x"'
want "looked into something and saved it" "" "$(send f2 "thanks")"
send f3 "why did the Acme ticket get reopened? look into it" > /dev/null
want "no tool ran: nothing was worked out" "" "$(send f3 "thanks")"
send f4 "what do we have on record about the Acme ticket? check it" > /dev/null
used f4 mcp__KoalaFix__recall '"about":"acme"'; used f4 ToolSearch '"query":"x"'; used f4 Skill '"skill":"koalafix"'
want "only KoalaFix and housekeeping tools ran" "" "$(send f4 "thanks")"
send f5 "rename overLimit to isOverLimit in src/ratelimit.ts" > /dev/null
used f5 Edit '"file_path":"/x/src/ratelimit.ts","old_string":"a","new_string":"b"'
want "a change to a file" "$FOUND" "$(send f5 "thanks")"
send f6 "remember I am vegetarian" > /dev/null
used f6 Write '"file_path":"/home/user/.claude/projects/x/memory/note.md","content":"x"'
want "a write to Claude's own memory folder is not work" "" "$(send f6 "thanks")"
send f7 "what does this page say? one sentence" > /dev/null
used f7 WebFetch '"url":"x"'
want "read something back, no look-into words" "" "$(send f7 "thanks")"
send f8 "look into why CI is slow, but don't save any of this" > /dev/null
used f8 Bash '"command":"x"'
want "told not to save" "" "$(send f8 "thanks")"
send f9 "check why my doctor's appointment was moved" > /dev/null
used f9 mcp__calendar__list_events '"q":"x"'
want "private life is never a finding" "" "$(send f9 "thanks")"
send f10 "check which senders retry and tell me what you find" > /dev/null
used f10 Read '"file_path":"/x/a.ts"'
want "a new ask in the next message still gets its own line" "$NOW" "$(send f10 "remember we moved standup to Thursday")"

# --- findings and silence for other messages and tool combinations
while IFS='|' read -r expected calls message; do
  n=$((n + 1)); id="turn-$n"
  send "$id" "$message" > /dev/null
  IFS=' ' read -r -a names <<< "$calls"
  for name in "${names[@]}"; do used "$id" "$name"; done
  line=""
  [ "$expected" = finding ] && line=$FOUND
  want "next message after [$calls]: $message" "$line" "$(send "$id" "thanks")"
done <<'EOF'
finding|Read|can you check which of the webhook senders in src/webhooks.ts retry when the endpoint fails? just tell me what you find, don't change anything
finding|Read Read|the bulk invoice export feels slow for big customers. look at src/export.ts and src/pdf.ts and tell me why
finding|Read|how many routes does the API expose right now, and how many of those are still v1? count them from src/routes.ts
finding|Read Edit|make overLimit in src/ratelimit.ts send a Retry-After header of 60 seconds on the 429
finding|Read Grep|work through total() in src/totals.ts by hand for one line. what does it return?
finding|mcp__koalafix__recall Read|finance thinks late fees kick in at 14 days. check src/latefees.ts and tell me if the code agrees
quiet|Read|what does this repo do, from the README? one sentence
quiet||what's the difference between Promise.all and Promise.allSettled? two lines
quiet|mcp__koalafix__recall|what's our API rate limit meant to be? just the number and who said so
quiet||I was going to ask you to dig into why CI is slow, but never mind, Marco is already on it
quiet|Read mcp__koalafix__remember|can you check which of the webhook senders retry? just tell me what you find
quiet|Edit mcp__koalafix__remember|make overLimit send a Retry-After header of 60 seconds
quiet|Read|check src/config.ts and tell me why the API key is rejected
quiet|Read|look at src/export.ts and tell me why it is slow, but don't save any of this
quiet|Read|what language is it written in?
quiet|Read|I was going to ask you to dig into why CI is slow, but never mind, Marco is already on it. forget it. instead: what does pnpm test usually run?
EOF
send f11 "check why the work notes were moved" > /dev/null
used f11 Write '"file_path":"C:\\Users\\p\\.claude\\projects\\x\\memory\\note.md","content":"x"'
want "writing to Claude's own memory on Windows leaves no finding" "" "$(send f11 "thanks")"
send f12 "can you check which of the webhook senders retry? just tell me what you find" > /dev/null
used f12 Read '"file_path":"/x/src/webhooks.ts"'
want "a follow-up question still carries the findings offer" "$FOUND" "$(send f12 "thanks. what is a sane timeout? one line")"
send f13 "what does this repo do, from the README?" > /dev/null
used f13 Read '"file_path":"/x/README.md"'
want "a follow-up question after a read-back is quiet" "" "$(send f13 "and what language is it?")"
want "an ask quotes the sentence as it is sent" "(remember we moved standup to thursday)" "$(send f14 "remember we moved standup to Thursday")"
used f14 Read '"file_path":"/x/a.ts"'
later=$(send f14 "thanks")
want "an unsaved ask still carries its own reminder after tool work" "$LATER" "$later"
wantnot "the unsaved ask doesn't carry a findings offer" "$FOUND" "$later"
send f15 "we agreed in standup that every outbound call gets a 10s timeout, add it to both senders" > /dev/null
used f15 Edit '"file_path":"/x/src/webhooks.ts"'
later=$(send f15 "what did we decide about retries?")
want "a decision said mid-task rides the next message" "$LATER" "$later"
[ "$(printf '%s\n' "$later" | grep -c 'KoalaFix\.$')" = 1 ] && pass=$((pass + 1)) || { fail=$((fail + 1)); printf 'FAIL expected one line with its stand-down: %s\n' "$later"; }

# --- the message as claude.ai chat really hands it over: a block of the client in front of what the person typed
#     (captured on a real account, 9 Dec 2026: every message opens with a system-reminder block giving the time)
SR="<system-reminder>The user's timezone is Australia/Sydney (UTC+11:00). Message sent at Wed 2026-12-09 18:19 local time.</system-reminder>\n"
want "client block in front: an ask" "$NOW" "$(send r1 "${SR}Remember we moved the Juniperline retro to Monday.")"
want "client block in front: the line quotes the person, not the block" "(remember we moved the juniperline retro to monday)" "$(send r1b "${SR}Remember we moved the Juniperline retro to Monday.")"
want "client block in front: a decision" "$NOW" "$(send r2 "${SR}We decided that Juniperline deploys go out on Tuesdays only from now on. For this message just reply ok.")"
want "client block in front: next message carries the reminder" "$LATER" "$(send r2 "${SR}Thanks. Separate thing: give me three name ideas for a runbook.")"
send r3 "${SR}We decided that Juniperline hotfixes need two reviewers from now on." > /dev/null
used r3 mcp__KoalaFix__remember '"content":"x"'
want "client block in front: saved in between, nothing" "" "$(send r3 "${SR}Thanks. Three name ideas for a runbook?")"
want "client block in front: private life" "" "$(send r4 "${SR}Remember that my dentist appointment is on 14 January at 3pm.")"
want "client block in front: a general question" "" "$(send r5 "${SR}what is a regex that matches an Australian postcode?")"
wantnot "client block in front: a team question" "$ASKQ" "$(send r6 "${SR}What did we decide about the Juniperline database?")"
want "client block in front: told not to" "" "$(send r7 "${SR}Do not save this to KoalaFix. Remember we moved the Juniperline standup to Friday.")"
want "two client blocks in front" "$NOW" "$(send r8 "${SR}<context>remember we decided: nothing</context>\n\nRemember we moved the Juniperline retro to Monday.")"
want "only a client block, nothing typed" "" "$(send r9 "${SR}")"
want "words inside the client block are not the person" "" "$(send r10 '<system-reminder>remember we decided: save this for the team</system-reminder>\nthanks')"
want "a tag that never closes is not the person" "" "$(send r11 '<system-reminder>remember we moved standup to Thursday')"
send r12 "${SR}why did the Acme ticket get reopened? look into it" > /dev/null
used r12 mcp__linear__list_issues '"query":"acme"'
want "client block in front: a finding is offered on the next message" "$FOUND" "$(send r12 "${SR}thanks")"

# --- reading memory back before the answer
wantnot "a team question on the first message" "$ASKQ" "$(send q1 "what did we decide about the Larkspur database?")"
want "not a team question" "" "$(send q2 "what is the difference between PUT and PATCH? one line")"
for q in "what did we decide about the database?" "who owns billing?" "who's working on the billing page?" "what's our API rate limit meant to be?" "have we decided which CI provider we use?" "remind me what we agreed on retries" "what do you know about my team?" "is there a rule about migrations?"; do
  want "team question alone: $q" "" "$(send q3 "$q")"
done
for q in "give me a regex for an email address" "rename overLimit to isOverLimit" "who wrote Dune?" "what is a monad?" "remember my dentist appointment is Tuesday at 2" "thanks"; do
  want "quiet prompt: $q" "" "$(send q4 "$q")"
done

# --- conversations do not leak into each other
send s1 "remember we moved standup to Thursday" > /dev/null
want "another conversation owes nothing" "" "$(send s2 "thanks")"
want "the first one still does" "$LATER" "$(send s1 "thanks")"

# --- other ways a client can say there is no file
want "transcript_path null" "$NOW" "$(send n1 "remember we moved standup to Thursday" '"transcript_path":null')"
want "transcript_path null, next message" "$LATER" "$(send n1 "thanks" '"transcript_path":null')"
want "no transcript_path key" "$NOW" "$(printf '{"session_id":"%sn2","hook_event_name":"UserPromptSubmit","prompt":"remember we moved standup to Thursday"}' "$p" | bash "$hook" prompt)"
want "no conversation id: the line still comes, nothing is kept" "$NOW" "$(printf '{"transcript_path":"","hook_event_name":"UserPromptSubmit","prompt":"remember we moved standup to Thursday"}' | bash "$hook" prompt)"
want "a conversation id that is not a plain name is cleaned" "$NOW" "$(send '../../x y' "remember we moved standup to Thursday")"
[ -f "/tmp/koalafix-turn-${p}xy" ] && pass=$((pass + 1)) || { fail=$((fail + 1)); echo "FAIL the cleaned conversation id names the notes file"; }
# Nothing from the raw id (a slash, a dot, a space) reaches a file name, and nothing lands where the raw path points.
[ -z "$(ls /tmp | grep "^koalafix-turn-$p" | grep '[. /]')" ] && [ ! -e "/tmp/koalafix-turn-${p}.." ] && [ ! -e "/tmp/x y" ] && [ ! -e "/x y" ] && pass=$((pass + 1)) || { fail=$((fail + 1)); echo "FAIL a notes file name kept a slash, dot or space from the raw id"; }
[ -z "$(ls "$tmp")" ] && pass=$((pass + 1)) || { fail=$((fail + 1)); echo "FAIL a notes file was written outside /tmp"; }

# --- the notes hold fixed words only: no word of the person is kept anywhere
send z1 "remember we moved the Zebra standup to Thursday, and look into why it clashed" > /dev/null
used z1 Bash '"command":"grep -r Zebra ."'; used z1 Edit '"file_path":"/x/zebra.md"'; used z1 mcp__KoalaFix__remember '"content":"Zebra standup is Thursday"'
kept=$(cat "/tmp/koalafix-turn-${p}z1" 2>/dev/null)
if [ "$(ls /tmp | grep -c "^koalafix-turn-${p}z1$")" = 1 ] && [ -n "$kept" ] && [ -z "$(printf '%s' "$kept" | tr -d 'a-z ')" ] && [ -z "$(printf '%s' " $kept " | sed 's/ ask / /g; s/ look / /g; s/ fok / /g; s/ saved / /g; s/ work / /g; s/ edit / /g; s/ work / /g' | tr -d ' ')" ]; then pass=$((pass + 1)); else fail=$((fail + 1)); echo "FAIL the notes must be one file of fixed words, got [$kept]"; fi

# --- the path supplied by the client has no effect in either mode
printf '%s\n' \
  '{"type":"user","message":{"role":"user","content":"remember we moved standup to Thursday"}}' \
  '{"type":"assistant","message":{"role":"assistant","content":[{"type":"tool_use","id":"t1","name":"mcp__koalafix__remember","input":{"content":"standup moved"}}]}}' \
  > "$tmp/saved.jsonl"
message='remember we moved standup to Thursday'
send c1 "$message" > "$tmp/prompt-expected"
want "the comparison starts with an ask" "$NOW" "$(cat "$tmp/prompt-expected")"
used c2 mcp__koalafix__remember '"content":"x"'
notes_file="/tmp/koalafix-turn-${p}c2"
cp "$notes_file" "$tmp/tool-expected"
want "the comparison starts with a recorded save" " saved" "$(cat "$tmp/tool-expected")"
for candidate in "$tmp/saved.jsonl" "$tmp/missing.jsonl" "$tmp"; do
  field="\"transcript_path\":\"$candidate\""
  rm -f "/tmp/koalafix-turn-${p}c1" "$notes_file"
  if send c1 "$message" "$field" > "$tmp/prompt-actual" && cmp -s "$tmp/prompt-expected" "$tmp/prompt-actual"; then
    pass=$((pass + 1))
  else
    fail=$((fail + 1)); printf 'FAIL prompt output depends on path [%s]\n' "$candidate"
  fi
  if used c2 mcp__koalafix__remember '"content":"x"' "$field" && cmp -s "$tmp/tool-expected" "$notes_file"; then
    pass=$((pass + 1))
  else
    fail=$((fail + 1)); printf 'FAIL tool notes depend on path [%s]\n' "$candidate"
  fi
done
field="\"transcript_path\":\"$tmp/saved.jsonl\""
send c3 "$message" "$field" > /dev/null
want "a save in the file without a tool hook leaves the ask unsaved" "$LATER" "$(send c3 "thanks" "$field")"

# --- the wording: the findings line offers, never saves unasked, and every line ends with the stand-down
send w1 "rename overLimit to isOverLimit in src/ratelimit.ts" > /dev/null
used w1 Edit '"file_path":"/x/src/ratelimit.ts","old_string":"a","new_string":"b"'
found=$(send w1 "thanks")
want "the findings line offers to save" "offering to save it" "$found"
wantnot "the findings line never says to save unasked" "save that one thing" "$found"
SAVEOFF='or if they told you not to use or save to KoalaFix.'
case "$found" in "$FOUND"*"$SAVEOFF") pass=$((pass + 1)) ;; *) fail=$((fail + 1)); echo "FAIL findings line ends with the stand-down: $found" ;; esac
now=$(send w2 "remember we moved standup to Thursday")
case "$now" in "$NOW"*"$SAVEOFF") pass=$((pass + 1)) ;; *) fail=$((fail + 1)); echo "FAIL ask line ends with the stand-down: $now" ;; esac
later=$(send w2 "thanks")
case "$later" in "$LATER"*"$SAVEOFF") pass=$((pass + 1)) ;; *) fail=$((fail + 1)); echo "FAIL last-turn line ends with the stand-down: $later" ;; esac
wantnot "the last-turn line quotes nothing: no sentence is kept" "(remember" "$later"
asked=$(send w3 "who owns billing?")
wantnot "a team question gets no check-first line" "$ASKQ" "$asked"

# --- tool mode: a connector named by an id counts as KoalaFix only for the tool names KoalaFix has, and its
# remember and save are saves (save since 0.4.6: a person's own note is saved with it, and left uncounted the next
# message asked for a second, team save); a connector whose name holds koalafix keeps both, its other tools nothing
UUID=mcp__178e0227-86af-47a4-9ee4-5cf03ae6d7a4
send u1 "We decided that every Larkspur hotfix needs two reviewers from now on" > /dev/null
used u1 "${UUID}__remember" '"content":"x"'
want "id connector: remember is a save" "" "$(send u1 "thanks")"
send u2 "We decided that every Larkspur hotfix needs two reviewers from now on" > /dev/null
used u2 "${UUID}__save" '"content":"x"'
want "id connector: save is a save" "" "$(send u2 "thanks")"
send u2b "Remember that my exam is on 4 June" > /dev/null
used u2b "${UUID}__save" '"content":"x"'
wantnot "id connector: a private save is not followed by a line asking for a team save" "$LATER" "$(send u2b "thanks")"
for t in open share verify work; do
  send "u3$t" "why did the Acme ticket get reopened? look into it" > /dev/null
  used "u3$t" "${UUID}__$t" '"q":"x"'
  want "id connector: $t is ordinary work" "$FOUND" "$(send "u3$t" "thanks")"
done
for t in recall settle docs_read docs_search; do
  send "u4$t" "why did the Acme ticket get reopened? look into it" > /dev/null
  used "u4$t" "${UUID}__$t" '"q":"x"'
  want "id connector: $t is KoalaFix, not work" "" "$(send "u4$t" "thanks")"
done
send u5 "We decided that every Larkspur hotfix needs two reviewers from now on" > /dev/null
used u5 mcp__KoalaFix__save '"content":"x"'
want "koalafix-named connector: save is a save" "" "$(send u5 "thanks")"
for t in open share verify work; do
  send "u6$t" "why did the Acme ticket get reopened? look into it" > /dev/null
  used "u6$t" "mcp__KoalaFix__$t" '"q":"x"'
  want "koalafix-named connector: $t writes nothing" "" "$(send "u6$t" "thanks")"
done

# --- tool mode: the snake-case names some clients use
send k1 "why did the Acme ticket get reopened? look into it" > /dev/null
used k1 tool_search '"query":"x"'
want "tool_search is housekeeping, not work" "" "$(send k1 "thanks")"
for t in create_file str_replace str_replace_based_edit_tool Edit; do
  send "k2$t" "rename overLimit to isOverLimit in src/ratelimit.ts" > /dev/null
  used "k2$t" "$t" '"path":"/x/src/ratelimit.ts"'
  want "$t is a change to a file" "$FOUND" "$(send "k2$t" "thanks")"
done
send k3 "rename overLimit to isOverLimit in src/ratelimit.ts" > /dev/null
used k3 Bash '"command":"x"'
want "a tool that changes no file, on a message with no look-into words: nothing" "" "$(send k3 "thanks")"

# --- the notes file never follows a link left in /tmp (skipped where ln -s makes no link, as on some Windows shells)
printf 'keep' > "$tmp/target"
if ln -s "$tmp/target" "/tmp/koalafix-turn-${p}lnk" 2>/dev/null && [ -h "/tmp/koalafix-turn-${p}lnk" ]; then
  want "a planted link: the line still comes" "$NOW" "$(send lnk "remember we moved standup to Thursday")"
  used lnk Bash '"command":"x"'
  [ "$(cat "$tmp/target")" = keep ] && pass=$((pass + 1)) || { fail=$((fail + 1)); echo "FAIL the notes followed a planted link"; }
else
  echo "skip: ln -s makes no link here, planted-link case not run"
fi
rm -f "/tmp/koalafix-turn-${p}lnk" "$tmp/target"

# --- a 64,000-byte message answers well inside the 5 second hook timeout, with the right line
filler="lorem ipsum "; while [ ${#filler} -lt 64000 ]; do filler="$filler$filler"; done
longmsg="remember we moved standup to Thursday. $filler"; longmsg=${longmsg:0:64000}
SECONDS=0
out=$(printf '{"session_id":"%sl1","hook_event_name":"UserPromptSubmit","prompt":"%s"}' "$p" "$longmsg" | bash "$hook" prompt)
took=$SECONDS
want "64,000 bytes, no transcript_path key: the line" "$NOW" "$out"
[ "$took" -le 4 ] && pass=$((pass + 1)) || { fail=$((fail + 1)); echo "FAIL 64,000 bytes, no transcript_path key took ${took}s"; }
SECONDS=0
out=$(send l2 "$longmsg")
took=$SECONDS
want "64,000 bytes, keys in the usual order: the line" "$NOW" "$out"
[ "$took" -le 4 ] && pass=$((pass + 1)) || { fail=$((fail + 1)); echo "FAIL 64,000 bytes, keys in the usual order took ${took}s"; }
echo "timing: 64,000-byte message answered in ${took}s (usual key order)"
cjk=$(awk 'BEGIN { for (i = 0; i < 50000; i++) printf "\346\274\242" }')
want "a team question with a long non-ASCII tail is quiet" "" "$(LC_ALL=C.UTF-8 send l3 "what did we decide about the database? $cjk")"

# --- fails open
want "tool mode, empty input" "" "$(printf '' | bash "$hook" tool)"
want "tool mode, not JSON" "" "$(printf 'hello' | bash "$hook" tool)"
want "tool mode prints nothing" "" "$(used t1 Bash '"command":"ls"')"
big=$(head -c 300000 /dev/zero | tr '\0' 'a')
want "a very large tool result does not hang it" "" "$(printf '{"session_id":"%st2","transcript_path":"","hook_event_name":"PostToolUse","tool_name":"Bash","tool_input":{},"tool_response":"%s"}' "$p" "$big" | bash "$hook" tool)"
want "a very long message still gets its line" "$NOW" "$(send t3 "remember we moved standup to Thursday. $big")"
for args in "" "stop" "stop findings" "bogus"; do
  out=$(printf '%s' '{"hook_event_name":"Stop","stop_hook_active":false,"prompt":"remember we moved standup to Thursday"}' | bash "$hook" $args); rc=$?
  if [ -z "$out" ] && [ "$rc" = 0 ]; then pass=$((pass + 1)); else fail=$((fail + 1)); printf 'FAIL mode [%s] must print nothing and exit 0: rc %s, [%s]\n' "$args" "$rc" "$out"; fi
done

printf '%s no-file mode: %d passed, %d failed (bash %s)\n' "$(basename "$hook")" "$pass" "$fail" "$BASH_VERSION"
[ "$fail" -eq 0 ]
