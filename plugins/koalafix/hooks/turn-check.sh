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

FOUND="KoalaFix: your last turn read or changed things for this person and nothing was saved to KoalaFix. If it worked out something new about their team's work (a cause, a count, how something really behaves, a change now made), end your answer with one line offering to save it to KoalaFix, and save it with the remember tool only if they say yes. Ignore this line if that turn learned nothing new, was a general question, or if they told you not to use or save to KoalaFix."

printf '%s' "$input" | awk '
  # A JSON string, read from just after its opening quote.
  # A line break becomes " | " (a sentence end), a curly or escaped apostrophe a plain one.
  function jstr(s,    out, c, h) {
    out = ""
    while (match(s, /["\\]/)) {
      out = out substr(s, 1, RSTART - 1)
      c = substr(s, RSTART, 1)
      if (c == "\"") return out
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
    return out s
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

  { buf = buf " " $0 }
  END {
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
  }
' 2>/dev/null | {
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
