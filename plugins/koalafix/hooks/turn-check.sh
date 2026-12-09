#!/usr/bin/env bash
# SPDX-License-Identifier: LicenseRef-KoalaFix-Proprietary
# Copyright 2026 KoalaFix PTY LTD
#
# KoalaFix turn check. It reads the hook input and, in Claude Code, this conversation's own file. It sends nothing
# anywhere and makes no network call; it runs nothing but bash and awk. Where there is no conversation file it keeps
# one small temp file of fixed words, never the person's words.
# Two modes, one per hook:
#   turn-check.sh prompt   as a message is sent (UserPromptSubmit). It reads the message just sent and, where there is
#                          one, the conversation file, to see whether the last turn asked for a save or worked
#                          something out, whether a save was made, whether KoalaFix tools are in the conversation
#                          (only from the conversation file), and whether the new message is a question about the
#                          team. It may print these lines, and otherwise prints nothing:
#                          - the last turn asked to keep something for the team, or stated a team decision, and
#                            nothing was saved: one line asking Claude to save it if it is a work matter;
#                          - the last turn read or changed things and saved nothing: one line asking Claude to offer
#                            to save what it worked out, and to save it only if the person says yes;
#                          - no conversation file, and the message itself asks to keep something for the team or
#                            states a team decision: one line asking Claude to save it if it is a work matter;
#                          - the message is a question about the team: one line asking Claude to check KoalaFix first.
#                          Every line ends by telling Claude to ignore it if the person said not to use KoalaFix.
#   turn-check.sh tool     after a tool call (PostToolUse). It prints nothing. With a conversation file it leaves at
#                          once. Without one it reads the tool name (and a file path, if the call has one) from the
#                          hook input and adds one fixed word to the notes file: saved (a KoalaFix save ran), work
#                          (another tool ran), or work edit (a file was changed).
# Two ways of working. In Claude Code the hook input names the conversation file: the prompt mode reads it and the
# script writes nothing. In Claude chat every hook gets an empty transcript_path, so the prompt mode judges the message
# itself as it is sent, and the script keeps one small file in /tmp named koalafix-turn-<conversation id>, holding
# only the fixed words ask look fok saved work edit, so the next message can carry the reminder when nothing was
# saved. No word of the person is written anywhere.
# Any failure (no file, no awk, odd input) ends quietly with exit 0. Needs bash 3.2 or later and a POSIX awk; no
# GNU-only features, so it runs with macOS's own bash and awk. Fixture tests: tests/koalafix-hooks/.

mode=${1:-}
case "$mode" in prompt|tool) ;; *) exit 0 ;; esac
# Only the head of the input is read: the keys this script needs come before the long parts (a tool result, the last
# reply), and a message longer than this is judged by its opening.
if [ "$mode" = tool ]; then IFS= read -r -d '' -n 6000 -t 3 input; else IFS= read -r -d '' -n 16000 -t 4 input; fi
[ -n "$input" ] || exit 0
# The early keys (transcript_path, session_id, tool_name, file_path) are cut from the first 4096 characters only: a
# cut over the whole input is slow when the key is missing or late in a long message.
head=${input:0:4096}

# The transcript path, cut out of the JSON with the shell alone. nopath is set when the client gave no path at all:
# claude.ai chat hands every hook "transcript_path":"" (seen on a real account, 9 Dec 2026).
rest=${head#*\"transcript_path\"}
transcript=""; nopath=""
case "$rest" in :\"*|:\ \"*) rest=${rest#*\"}; transcript=${rest%%\"*} ;; esac
# A Windows path arrives with doubled backslashes inside JSON; some writers also escape the forward slash.
bs='\'
transcript=${transcript//"$bs$bs"//}
transcript=${transcript//"$bs/"//}
[ -n "$transcript" ] || nopath=1

# Where this conversation's notes are kept when there is no conversation file to read: one small file in the temp
# folder, named by the conversation id, holding only fixed words (ask look fok saved work edit) and never a word of
# the person. Sets base to its path, or leaves base empty when there is no id, /tmp is not a folder it can write in,
# or the name is already a link (never follow a link someone else left in a shared /tmp).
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
  # After a tool call, and only where there is no conversation file: note that a KoalaFix save ran, that some other
  # tool ran, or that a file was changed. With a conversation file (Claude Code) this leaves at once.
  [ -n "$nopath" ] || exit 0
  notes; [ -n "$base" ] || exit 0
  name=${head#*\"tool_name\"}
  case "$name" in :\"*|:\ \"*) ;; *) exit 0 ;; esac
  name=${name#*\"}; name=${name%%\"*}; last=${name##*__}
  shopt -s nocasematch 2>/dev/null
  # Which calls are KoalaFix. A connector whose name holds koalafix: all of its tools, and remember or save is a save.
  # A connector named only by an id could be any server, so only the tool names that are KoalaFix own count, and
  # of those only remember is a save; its other tools are ordinary work.
  ours=""
  case "$name" in
    mcp__*koalafix*__*) ours=1 ;;
    mcp__[0-9a-f]*-[0-9a-f]*-[0-9a-f]*-[0-9a-f]*-[0-9a-f]*__*)
      case "$last" in remember|recall|settle|docs_read|docs_search) ours=1 ;; esac ;;
  esac
  if [ -n "$ours" ]; then
    case "$last" in remember|save) printf ' saved' >> "$base" ;; esac
    exit 0
  fi 2>/dev/null
  # Client housekeeping, and anything that reads or writes the memory Claude keeps for itself, is not work.
  case "$name" in skill|toolsearch|tool_search|todowrite|askuserquestion|exitplanmode|enterplanmode|conversation_search|recent_chats|*memory*) exit 0 ;; esac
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

# From here on the mode is prompt: the message just sent.
prompt=""
kmode=prompt
if [ -n "$nopath" ]; then
  # No conversation file at all: the message itself is what is read, by awk from the input.
  kmode=input
else
  # A conversation file: only the opening of the message is needed (the team-question check reads 600 characters), and
  # only that much goes to awk, so a long message never makes awk fail to start.
  case "$head" in
    *\"prompt\":\"*) p=${input#*\"prompt\":\"}; prompt=${p:0:600}; prompt=${prompt%%\"*} ;;
  esac
  # No session file yet (the first message of a conversation): the message itself can still be read.
  [ -f "$transcript" ] || transcript=/dev/null
fi
command -v awk >/dev/null 2>&1 || exit 0

check() {
  KFX_MODE="$kmode" KFX_PROMPT="$prompt" awk '
  # A JSON string, read from just after its opening quote: returns the text, leaves what follows it in JREST.
  # A line break becomes " | " (a sentence end), a curly or escaped apostrophe a plain one.
  function jstr(s,    out, c, h) {
    out = ""
    while (match(s, /["\\]/)) {
      out = out substr(s, 1, RSTART - 1)
      c = substr(s, RSTART, 1)
      if (c == "\"") { JREST = substr(s, RSTART + 1); return out }
      c = substr(s, RSTART + 1, 1)
      if (c == "u") {
        h = tolower(substr(s, RSTART + 2, 4))
        out = out ((h == "2019" || h == "2018" || h == "0027") ? "\047" : " ")
        s = substr(s, RSTART + 6)
      } else {
        out = out ((c == "n" || c == "r") ? " | " : (c == "t" ? " " : c))
        s = substr(s, RSTART + 2)
      }
    }
    JREST = ""
    return out s
  }
  # What the person typed in a user line: the content string, or its text blocks. Blocks the client adds (they open
  # with a tag such as <system-reminder>) are left out.
  function usertext(line,    p, rest, out, t) {
    p = index(line, "\"message\":{")
    if (!p) return ""
    rest = substr(line, p, 24000)
    p = index(rest, "\"content\":")
    if (!p) return ""
    rest = substr(rest, p + 10)
    if (substr(rest, 1, 1) == "\"") {
      t = jstr(substr(rest, 2))
      return (t ~ /^ *</) ? "" : t
    }
    out = ""
    while ((p = index(rest, "\"text\":\"")) > 0) {
      t = jstr(substr(rest, p + 8))
      rest = JREST
      if (t !~ /^ *</) out = out " | " t
    }
    return out
  }
  # "bounce <the sentence>" when the message asks to keep something for the team or states a team decision; else "ok".
  function classify(t,    s, term, w, all, isq, keep, decided, nxt, P, Q, TEAM, ADV, WHEN) {
    t = tolower(t)
    gsub("\047", "_", t); gsub("\342\200\231", "_", t); gsub("\342\200\230", "_", t)
    gsub(/```[^`]*```/, " ", t)
    # A long message is mostly pasted material: only its opening and its close are the person talking.
    if (length(t) > 2000) t = substr(t, 1, 700) " | " substr(t, length(t) - 699)
    all = " " t " "; gsub(/[^a-z0-9_]+/, " ", all)
    if (all ~ / (dont|don_t|do not|no need to|never) (save|remember|store|record|note|keep) / || all ~ / off the record | just between us | between you and me /) return "ok"
    # A request tacked onto a statement ("..., can you ...?") and a keep verb after a comma start their own sentence.
    gsub(/,? +(so +)?(can|could|would|will) you /, " | &", t)
    gsub(/[,;:] +(and +|also +|but +|oh +|so +|then +)*(please +|pls +)?(remember|note that|keep in mind|save this|dont forget|don_t forget) /, " | &", t)

    P = "^ ((ok|okay|oh|hey|hi|also|and|so|but|then|now|right|great|thanks|thank you|cool|alright|yes|yep|yeah|sure|btw|fyi|ps|oh and|one more thing|quick one|quick note|heads up|reminder|claude|please|pls|just|can you|could you|will you|would you|i want you to|i need you to|i_d like you to|you should|you must|you need to|make sure you|make sure to|be sure to|lets|let_s|we should|we need to|we must|everyone should|everyone needs to|:) )*"
    Q = "^ ((ok|okay|so|and|but|hey|also|btw|right|now|wait|hmm|um) )*(what|whats|what_s|why|how|hows|when|where|who|whos|which|did|do|does|is|are|was|were|have|has|had|should|shall|would|will|can|could|any idea|remind me|tell me|if|suppose|imagine|whether|wondering|i wonder|not sure) "
    TEAM = "(we|we_ve|weve|we have|we had|the team|team|everyone|the whole team)"
    ADV = "((have|has|had|just|finally|all|already|now|also|both|officially) )*"
    WHEN = "(from now on|going forward|from here on|from today|starting (today|tomorrow|monday|tuesday|wednesday|thursday|friday|next (week|sprint|month|quarter|release))|as of (today|now|this (week|sprint|release))|effective (today|immediately|now))"

    while (length(t) > 0) {
      if (match(t, /[.!?|]+( |$)/)) { s = substr(t, 1, RSTART - 1); term = substr(t, RSTART, RLENGTH); t = substr(t, RSTART + RLENGTH) }
      else { s = t; term = ""; t = "" }
      w = " " s " "; gsub(/:/, " : ", w); gsub(/[^a-z0-9_:\/]+/, " ", w)
      if (w ~ /^ *$/) continue
      isq = (term ~ /\?/) || (w ~ Q)

      keep = 0
      if (w ~ (P "remember ") && w !~ (P "remember (to|when|how|what|whats|what_s|why|where|who|if|whether|me|correctly|anything|which|whose) ")) keep = 1
      if (w ~ / remember (this|that)( please)?( for (later|next time|the team|future reference|the future))? $/ && w !~ / (dont|don_t|do not|cant|can_t|cannot|didnt|didn_t|you|i|we|to) remember (this|that) /) keep = 1
      if (w ~ (P "(note|noting) (that|this|:|for later|for the team|for future|for the record|down|to self) ") || w ~ (P "(a |quick |one )*note for (later|the team|the record|future|everyone) ")) keep = 1
      if (!(isq && w !~ / (can|could|will|would) you /) && (w ~ / (keep|bear) (this |that |it )?in mind / || w ~ / (dont|don_t|do not) forget (that|this|:|we|our|the) / || w ~ / (make|take) a note / || w ~ / for the record / || w ~ / for future reference / || w ~ / (write|jot|note) (this|that|it) down /)) keep = 1
      if (w ~ (P "(save|store|record|log|add|put|keep) (this|that|it|these|those) ((down|away) )?(:|for later|for the team|for future|for next time|for the record|(to|in|into) (the |our |my |team |shared |koalafix )*(memory|koalafix|notes)) ")) keep = 1
      if (w ~ / (save|store|record|add|put|log|write|remember|keep) ([a-z0-9_\/]+ )*(to|in|into) (the |our )?(team memory|shared memory|team_s memory|teams memory|koalafix) /) keep = 1

      decided = 0
      if (!isq) {
        if (w ~ (" " TEAM " " ADV "(decided|agreed|settled on|chose|chosen|went with|gone with|standardi[sz]ed on|signed off on|committed to) ")) decided = 1
        if (w ~ / (i|i_ve|ive|i have) (have |just |finally |now )*decided /) decided = 1
        # "from now on" said to Claude about how it should answer is a preference, not a team decision.
        if (w ~ (" " WHEN " ") && w !~ / (you|your|youre|you_re|answer|answers|reply|replies|respond|responses|call me|talk|speak|spelling|emoji|emojis|tone|bullet|bullets|concise|brief|terse|verbose|shorter|longer) /) decided = 1
        # "let_s go with X" and "go with option B" are left out on purpose: said about one file they read the same as a
        # team decision, and a bounce on them made the model save a line about that file (N2 in the bench).
        if (w ~ / (we_re|we are|we_ll|we will) (going|go|sticking|stick|standardi[sz]ing|standardi[sz]e) (with|on) /) decided = 1
        if (w ~ / (that_s|thats|that is|this is) (how we_ll|how well|how we will|the plan|decided|settled|final|the decision|the rule|our rule|the convention|our convention|our policy|the policy) / || w ~ / (it_s|its|it is) (decided|settled|final|official) /) decided = 1
        if (w ~ / (decision made|final decision|decision|decided|team rule|team decision|new rule|rule|convention|policy) : / || w ~ / (the|our|a|new) (team )?(rule|convention|policy|standard|decision) is /) decided = 1
      }
      if (!keep && !decided) continue

      # "remember this:" carries its subject in the next sentence: look there too for what makes it personal.
      nxt = w
      if (w ~ /: $/ && length(t) > 0) { nxt = " " t " "; if (match(nxt, /[.!?|]+( |$)/)) nxt = substr(nxt, 1, RSTART - 1) " "; gsub(/[^a-z0-9_:\/]+/, " ", nxt); nxt = w nxt }
      # Personal things are not the team memory.
      if (nxt ~ / (dentist|doctor|doctors|doctor_s|gp|physio|therapist|appointment|birthday|anniversary|wedding|vegetarian|vegan|gluten|allergic|allergy|allergies|diet|gym|medication|meds|prescription|haircut|landlord|mortgage) / || nxt ~ / my (wife|husband|partner|partner_s|girlfriend|boyfriend|fiance|fiancee|son|daughter|kid|kids|child|children|mum|mom|mother|dad|father|brother|sister|family|parents|friend|dog|cat|car|house|flat|apartment|rent|flight|holiday|vacation|name|address|phone|number|email|favorite|favourite|pin|salary|bank)(_s|s)? / || nxt ~ / i (really |also )?(like|love|prefer|hate|enjoy|dislike) / || nxt ~ / (i_m|im|i am) (allergic|vegetarian|vegan|on a diet|married|single) / || nxt ~ / call me /) continue
      # Secrets never go to team memory: no push to save one.
      if (nxt ~ / (password|passwd|passphrase|api key|apikey|secret|secrets|token|tokens|private key|credential|credentials|connection string) /) continue

      gsub(/^ +| +$/, "", w); gsub(/_/, "\047", w); gsub(/ : /, ": ", w)
      return "bounce " substr(w, 1, 150)
    }
    return "ok"
  }

  # A turn that worked something out: it used a tool that is not one of KoalaFix (w), and either changed a file (e) or
  # the person asked it to look into something. Private-life asks, secrets and "don_t save" are never one.
  function isfinding(t, w, e,    all) {
    if (w < 1) return 0
    all = " " tolower(t) " "; gsub("\047", "_", all); gsub("\342\200\231", "_", all); gsub(/[^a-z0-9_]+/, " ", all)
    if (all ~ / (dont|don_t|do not|no need to|never) (save|remember|store|record|note|keep) / || all ~ / off the record | just between us | between you and me | never mind | nevermind | forget it | forget that | scrap that /) return 0
    if (all ~ / (password|passwd|passphrase|api key|apikey|secret|secrets|token|tokens|private key|credential|credentials|connection string) /) return 0
    if (all ~ / (dentist|doctor|doctors|doctor_s|gp|physio|therapist|appointment|birthday|anniversary|wedding|vegetarian|vegan|gluten|allergic|allergy|allergies|diet|gym|medication|meds|prescription|haircut|landlord|mortgage) / || all ~ / my (wife|husband|partner|girlfriend|boyfriend|fiance|fiancee|son|daughter|kid|kids|child|children|mum|mom|mother|dad|father|brother|sister|family|parents|friend|dog|cat|car|house|flat|apartment|rent|flight|holiday|vacation)(_s|s)? /) return 0
    if (e) return 1
    return (all ~ / (check|why|how many|how much|count|find out|look at|look into|work through|work out|compare|verify|investigate|dig into|figure out|debug|track down|what happens|is it true|tell me (if|why|whether|what you find)) /)
  }
  # A question about the team and its work, where memory should be read before the answer.
  function isteamq(p,    w) {
    if (p == "") return 0
    w = " " tolower(substr(p, 1, 600)) " "; gsub("\047", "_", w); gsub("\342\200\231", "_", w); gsub(/\\[nrt]/, " ", w); gsub(/[^a-z0-9_]+/, " ", w)
    if (w ~ / (what|whats|what_s|when|where|why|how) (did|have|had|do|does) (we|the team|they|everyone) (decide|decided|agree|agreed|settle|settled|say|said|use|do|handle|deploy|run|name|store|test|ship|release) /) return 1
    if (w ~ / (did|have|had) (we|the team) (decide|decided|agree|agreed|settle|settled|pick|picked|choose|chosen) /) return 1
    if (w ~ / (who|whos|who_s) (owns|is working on|s working on|working on|works on|is on|leads|is responsible for|looks after|runs|approves|reviews) /) return 1
    if (w ~ / what do (you|we) know about / || w ~ / remind me (what|when|who|how|why|which) / || w ~ / (what_s|whats|what is) on record /) return 1
    if (w ~ / (what|whats|what_s|when|where|which) (is |are |was |s )?(our|the team_s|the teams|my team_s|my teams) /) return 1
    if (w ~ / (is|was|are) there (a|any) (rule|rules|decision|decisions|convention|policy) /) return 1
    return 0
  }

  {
    # No conversation file: what is read here is the hook input itself, and the END block judges its message.
    if (ENVIRON["KFX_MODE"] == "input") { buf = buf " " $0; next }
    # Is there a KoalaFix remember tool in this session at all? Any row that names one says so: the request rows list
    # the tools. With none (not connected, not signed in to the app) there is nothing to send Claude back to.
    if (!tools && index($0, "__remember")) {
      l = tolower($0)
      if (l ~ /mcp__[a-z0-9_.-]*koalafix[a-z0-9_.-]*__remember/ || l ~ /mcp__[0-9a-f]+-[0-9a-f]+-[0-9a-f]+-[0-9a-f]+-[0-9a-f]+__remember/) tools = 1
    }
    # Only the conversation rows count. Rows that log a request repeat earlier messages and list every tool by name.
    if (index($0, "{\"type\":\"") == 1 && index($0, "{\"type\":\"user\"") != 1 && index($0, "{\"type\":\"assistant\"") != 1) next
    if (index($0, "\"type\":\"user\"") && index($0, "\"role\":\"user\"")) {
      # Not a message the person typed: a tool result, a hook or client note, a subagent row, a compaction summary.
      if (index($0, "\"tool_result\"") || index($0, "\"isMeta\":true") || index($0, "\"isSidechain\":true") || index($0, "\"isCompactSummary\":true")) next
      t = usertext($0)
      if (t ~ /^[ |]*$/ || t ~ /^[ |]*[Ss]top hook feedback/) next
      if (last && hasA) { phas = 1; ptext = text; psaved = saved; pwork = work; pedit = edited }
      last = NR; text = t; saved = 0; work = 0; edited = 0; hasA = 0
      next
    }
    # What the turn did besides KoalaFix: every tool call that is not one of KoalaFix, not client housekeeping and
    # not a write to the memory folder Claude keeps for itself.
    if (last && index($0, "\"role\":\"assistant\"")) {
      hasA = 1
      if (index($0, "\"type\":\"tool_use\"")) {
        l = tolower($0)
        while (match(l, /"type":"tool_use","id":"[^"]*","name":"[^"]*"/)) {
          nm = substr(l, RSTART, RLENGTH); l = substr(l, RSTART + RLENGTH)
          sub(/^.*"name":"/, "", nm); sub(/"$/, "", nm)
          if (nm ~ /^mcp__/) { if (!(index(nm, "koalafix") || nm ~ /^mcp__[0-9a-f]+-[0-9a-f]+-[0-9a-f]+-[0-9a-f]+-[0-9a-f]+__(recall|remember|save|settle|share|verify|work|open|docs_read|docs_search)$/)) work++ }
          else if (substr(l, 1, 700) ~ /"file_path":"[^"]*[\/\\]memory[\/\\]/) continue
          else if (nm ~ /^(edit|write|multiedit|notebookedit)$/) { work++; edited = 1 }
          else if (nm !~ /^(skill|toolsearch|todowrite|askuserquestion|exitplanmode|enterplanmode)$/) work++
        }
      }
    }
    # A save counts only as a call the assistant made after that message, to a KoalaFix server (by name, or a
    # connector listed by its id), with the remember or save tool. A refused call counts: the person is told why.
    if (last && !saved && index($0, "\"type\":\"tool_use\"") && index($0, "\"role\":\"assistant\"")) {
      l = tolower($0)
      while (match(l, /"name":"mcp__[^"]*__(remember|save)"/)) {
        nm = substr(l, RSTART, RLENGTH)
        if (index(nm, "koalafix") || nm ~ /mcp__[0-9a-f]+-[0-9a-f]+-[0-9a-f]+-[0-9a-f]+-[0-9a-f]+__/) { saved = 1; break }
        l = substr(l, RSTART + RLENGTH)
      }
    }
  }
  END {
    if (ENVIRON["KFX_MODE"] == "input") {
      # The message as it is sent: is it an ask or a decision, a team question, something to look into, and may a
      # finding from it be saved at all (not private life, not a secret, not told to leave it).
      p = index(buf, "\"prompt\":\""); q = 10
      if (!p) { p = index(buf, "\"prompt\": \""); q = 11 }
      if (!p) { print "none|-|0|0|"; exit }
      t = jstr(substr(buf, p + q, 30000))
      # A client can put its own blocks in front of the message: claude.ai chat opens every message with a
      # <system-reminder> block giving the time it was sent (seen on a real account, 9 Dec 2026). Those are not the
      # person talking, so whole blocks at the front are dropped. A tag that never closes is left, and stops it.
      for (kn = 0; kn < 6 && match(t, /^[ |]*<[A-Za-z_-]+>/); kn++) {
        ktag = substr(t, RSTART, RLENGTH); sub(/^[ |]*</, "", ktag); sub(/>$/, "", ktag)
        ke = index(t, "</" ktag ">")
        if (!ke) break
        t = substr(t, ke + length(ktag) + 3)
      }
      sub(/^[ |]+/, "", t)
      if (t ~ /^ *</) { print "none|-|0|0|"; exit }
      v = classify(t)
      print (v == "ok" ? "none" : "ask") "|" (isteamq(t) ? "recall" : "-") "|" isfinding(t, 1, 0) "|" isfinding(t, 1, 1) "|" (v == "ok" ? "" : substr(v, 8))
      exit
    }
    # With a conversation file, as a message is sent: the turn to judge is the last one that got an answer (the new
    # message may or may not be in the file yet).
    if (last && !hasA) { tt = ptext; ss = psaved; ww = pwork; ee = pedit; have = phas } else { tt = text; ss = saved; ww = work; ee = edited; have = (last > 0) }
    kind = "none"; said = ""
    if (have && tools && !ss) {
      v = classify(tt)
      if (v != "ok") { kind = "ask"; said = substr(v, 8) }
      else if (isfinding(tt, ww, ee)) kind = "finding"
    }
    print kind "|" (isteamq(ENVIRON["KFX_PROMPT"]) ? "recall" : "-") "|" said
  }
  ' "$1" 2>/dev/null
}

# The lines the prompt mode can print. Each ends by telling Claude to ignore it if the person said not to use KoalaFix.
RECALL='KoalaFix: this message reads as a question about the team and its work. Check KoalaFix with the recall tool before you answer, because a teammate may have changed what your own memory holds. Ignore this line if it is a general question, or if the person told you not to use KoalaFix.'
FOUND="KoalaFix: your last turn read or changed things for this person and nothing was saved to KoalaFix. If it worked out something new about their team's work (a cause, a count, how something really behaves, a change now made), end your answer with one line offering to save it to KoalaFix, and save it with the remember tool only if they say yes. Ignore this line if that turn learned nothing new, was a general question, or if they told you not to use or save to KoalaFix."

if [ "$kmode" = input ]; then
  # No conversation file. The message is judged as it is sent, and what the last turn left is read from the notes.
  printf '%s' "$input" | check - | {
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
        *" ask "*) printf '%s\n' 'KoalaFix: in your last turn the person asked you to keep something for their team, or stated a team decision, and nothing was saved to KoalaFix. If it is a work matter for their team, save it now with the KoalaFix remember tool while you answer this message (load the tool first if it needs loading), and tell them in one line what you saved and that their team can read it. A work matter can belong to the team even when they say my, as in my on-call week. Ignore this line if it is about their private life or how you should answer, if it is already in KoalaFix, or if they told you not to use or save to KoalaFix.' ;;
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
    case "$kind" in ask) printf 'KoalaFix: this message asks you to keep something for their team, or states a team decision (%s). If it is a work matter for their team, save it to KoalaFix with the remember tool as you answer (load the tool first if it needs loading), as well as in your own memory, and tell them in one line what you saved and that their team can read it. A work matter can belong to the team even when they say my, as in my on-call week. Ignore this line if it is about their private life or how you should answer, if it is already in KoalaFix, or if they told you not to use or save to KoalaFix.\n' "$said" ;; esac
    case "$recall" in recall) printf '%s\n' "$RECALL" ;; esac
  }
  exit 0
fi

# A conversation file (Claude Code): what the last turn left is read from it, and nothing is written.
check "$transcript" | {
  IFS= read -r verdict || exit 0
  kind=${verdict%%|*}; rest=${verdict#*|}; said=${rest#*|}
  case "$kind" in
    ask) printf 'KoalaFix: in your last turn the person asked you to keep something for their team, or stated a team decision (%s), and nothing was saved to KoalaFix. If it is a work matter for their team, save it now with the KoalaFix remember tool while you answer this message, and tell them in one line what you saved and that their team can read it. A work matter can belong to the team even when they say my, as in my on-call week. Ignore this line if it is about their private life or how you should answer, if it is already in KoalaFix, or if they told you not to use or save to KoalaFix.\n' "$said" ;;
    finding) printf '%s\n' "$FOUND" ;;
  esac
  case "$rest" in recall\|*) printf '%s\n' "$RECALL" ;; esac
}
exit 0
