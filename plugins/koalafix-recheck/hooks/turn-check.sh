#!/usr/bin/env bash
# SPDX-License-Identifier: LicenseRef-KoalaFix-Proprietary
# Copyright 2026 KoalaFix PTY LTD
#
# KoalaFix turn check. It reads hook input from stdin, runs only bash and awk, and makes no network calls.
# One small notes file per conversation in /tmp holds the fixed words ask look fok saved work edit.
# The script writes no text from the person's message to disk.
#   turn-check.sh prompt   as a message is sent (UserPromptSubmit). It can ask Claude to save a new request or
#                          team decision, remind it about an unsaved ask, or offer to save what it worked out.
#                          Each line tells Claude to ignore it if the person said to leave KoalaFix alone.
#   turn-check.sh tool     after a tool call (PostToolUse). It prints nothing. It records a KoalaFix save,
#                          another tool call, or a file edit from the tool name and optional file path.
# The awk program that reads the message is the file turn-check.awk beside this script, run by its literal path
# under CLAUDE_PLUGIN_ROOT, so a reader can follow every file this script runs. A client that does not pass
# CLAUDE_PLUGIN_ROOT to the script gets the same file from the script's own folder.
# Needs bash 3.2 or later and POSIX awk. Fixture tests are in tests/koalafix-hooks/.

mode=${1:-}
case "$mode" in prompt|tool) ;; *) exit 0 ;; esac
# Read only the opening of the hook input. The keys the script needs usually come before a long tool result.
if [ "$mode" = tool ]; then IFS= read -r -d '' -n 6000 -t 3 input; else IFS= read -r -d '' -n 16000 -t 4 input; fi
[ -n "$input" ] || exit 0
# Look for session_id, tool_name and file_path in the first 4096 characters.
head=${input:0:4096}

# Derive the notes file from the cleaned conversation id. Skip it if the id is absent, /tmp is unavailable
# or unwritable, or the name is a symbolic link.
notes() {
  local r="${head#*\"session_id\"}"
  base=""
  case "$r" in :\"*|:\ \"*) ;; *) return 0 ;; esac
  r=${r#*\"}; r=${r%%\"*}; r=${r//[^A-Za-z0-9_-]/}
  [ -n "$r" ] && [ -d /tmp ] && [ -w /tmp ] || return 0
  base=/tmp/koalafix-turn-${r:0:80}
  if [ -h "$base" ]; then base=""; fi
}

if [ "$mode" = tool ]; then
  notes; [ -n "$base" ] || exit 0
  name=${head#*\"tool_name\"}
  case "$name" in :\"*|:\ \"*) ;; *) exit 0 ;; esac
  name=${name#*\"}; name=${name%%\"*}; last=${name##*__}
  shopt -s nocasematch 2>/dev/null
  # A connector with koalafix in its name is counted for every tool. An id alone could name any connector, so
  # only the tool names below count for those connectors. Both remember and save count as saves, including save
  # for a private KoalaFix note. A save tool on another id connector can therefore suppress one reminder.
  ours=""
  case "$name" in
    mcp__*koalafix*__*) ours=1 ;;
    mcp__[0-9a-f]*-[0-9a-f]*-[0-9a-f]*-[0-9a-f]*-[0-9a-f]*__*)
      case "$last" in remember|recall|save|settle|docs_read|docs_search) ours=1 ;; esac ;;
  esac
  if [ -n "$ours" ]; then
    case "$last" in remember|save) printf ' saved' >> "$base" ;; esac
    exit 0
  fi 2>/dev/null
  # Client housekeeping, and anything that reads or writes the memory Claude keeps for itself, is not work.
  case "$name" in skill|toolsearch|tool_search|todowrite|askuserquestion|exitplanmode|enterplanmode|conversation_search|recent_chats|*memory*) exit 0 ;; esac
  bs='\'
  path=${head#*\"file_path\":\"}
  if [ "$path" != "$head" ]; then
    path=${path%%\"*}
    case "$path" in */memory/*|*"$bs"memory"$bs"*) exit 0 ;; esac
  fi
  case "$name" in
    edit|write|multiedit|notebookedit|create_file|str_replace|str_replace_based_edit_tool) printf ' work edit' >> "$base" ;;
    *) printf ' work' >> "$base" ;;
  esac 2>/dev/null
  exit 0
fi

# Classify the current prompt from stdin and combine the result with the previous turn's notes.
command -v awk >/dev/null 2>&1 || exit 0
classify() {
  if [ -f "${CLAUDE_PLUGIN_ROOT}/hooks/turn-check.awk" ]; then awk -f "${CLAUDE_PLUGIN_ROOT}/hooks/turn-check.awk"
  else self=${0//\\//}; awk -f "${self%/*}/turn-check.awk"; fi
}

FOUND="KoalaFix: your last turn read or changed things for this person and nothing was saved to KoalaFix. If it worked out something new about their team's work (a cause, a count, how something really behaves, a change now made), end your answer with one line offering to save it to KoalaFix, and save it with the remember tool only if they say yes. Ignore this line if that turn learned nothing new, was a general question, or if they told you not to use or save to KoalaFix."

printf '%s' "$input" | classify 2>/dev/null | {
  IFS= read -r verdict || exit 0
  kind=${verdict%%|*}; rest=${verdict#*|}
  recall=${rest%%|*}; rest=${rest#*|}
  look=${rest%%|*}; rest=${rest#*|}
  fok=${rest%%|*}; said=${rest#*|}
  notes
  if [ -n "$base" ]; then
    left=""
    [ -f "$base" ] && IFS= read -r left < "$base"
    left=" $left "
    case "$left" in
      *" saved "*) ;;
      *" ask "*) printf '%s\n' 'KoalaFix: in your last turn the person asked you to keep something for their team, or stated a team decision, and nothing was saved to KoalaFix. If it is a work matter for their team, save it now with the KoalaFix remember tool while you answer this message (load the tool first if it needs loading), and tell them in one line what you saved and who can read it. A work matter can belong to the team even when they say my, as in my on-call week. Ignore this line if it is about their private life or how you should answer, if it is already in KoalaFix, or if they told you not to use or save to KoalaFix.' ;;
      *" work "*)
        case "$left" in *" fok "*)
          case "$left" in *" edit "*|*" look "*) printf '%s\n' "$FOUND" ;; esac ;;
        esac ;;
    esac
    now=""
    [ "$kind" = ask ] && now="ask"
    [ "$look" = 1 ] && now="$now look"
    [ "$fok" = 1 ] && now="$now fok"
    printf '%s' "$now" > "$base"
  fi 2>/dev/null
  case "$kind" in ask) printf 'KoalaFix: this message asks you to keep something for their team, or states a team decision (%s). If it is a work matter for their team, save it to KoalaFix with the remember tool as you answer (load the tool first if it needs loading), as well as in your own memory, and tell them in one line what you saved and who can read it. A work matter can belong to the team even when they say my, as in my on-call week. Ignore this line if it is about their private life or how you should answer, if it is already in KoalaFix, or if they told you not to use or save to KoalaFix.\n' "$said" ;; esac
}
exit 0
