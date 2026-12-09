#!/usr/bin/env bash
# SPDX-License-Identifier: LicenseRef-KoalaFix-Proprietary
# Copyright 2026 KoalaFix PTY LTD
#
# KoalaFix turn check. It reads the hook input and this conversation's own file on this computer and sends nothing
# anywhere: no network call, no other program but awk.
#   turn-check.sh prompt   as a message is sent (UserPromptSubmit): when the last turn left something unsaved (the
#                          person asked to keep something for the team, stated a team decision, or Claude worked
#                          something out) it prints one line asking Claude to save it while it answers; when the
#                          message reads as a question about the team it prints one line asking Claude to search
#                          KoalaFix first. Otherwise it prints nothing.
#   turn-check.sh stop     at the end of a turn (Stop): sends Claude back once for an unsaved ask or decision. Not
#                          wired in hooks.json: holding a turn shows as a hook block, so the plugin uses prompt only.
# Any failure (no file, no awk, odd input) ends quietly with exit 0. Needs bash 3.2 or later and a POSIX awk; no
# GNU-only features, so it runs with macOS's own bash and awk. Fixture tests: tests/koalafix-hooks/.


IFS= read -r -d '' -t 4 input
[ -n "$input" ] || exit 0
# Mode: stop (the default), or prompt when it runs as the message is sent. A second word "findings" in stop mode also
# sends Claude back once when the turn worked something out and saved nothing.
mode=${1:-stop}
findings=${2:-}
prompt=""
if [ "$mode" = prompt ]; then
  p=${input#*\"prompt\":\"}
  [ "$p" != "$input" ] && prompt=${p%%\"*}
fi
# Already a bounce from a Stop hook: never bounce twice.
case "$input" in *'"stop_hook_active":true'*|*'"stop_hook_active": true'*) exit 0 ;; esac

# The transcript path, cut out of the JSON with the shell alone.
rest=${input#*\"transcript_path\"}
[ "$rest" != "$input" ] || exit 0
rest=${rest#*\"}
transcript=${rest%%\"*}
# A Windows path arrives with doubled backslashes inside JSON; some writers also escape the forward slash.
bs='\'
transcript=${transcript//"$bs$bs"//}
transcript=${transcript//"$bs/"//}
if [ -z "$transcript" ] || [ ! -f "$transcript" ]; then
  # No session file yet (the first message of a conversation): the prompt mode can still read the message itself.
  [ "$mode" = prompt ] || exit 0
  transcript=/dev/null
fi
command -v awk >/dev/null 2>&1 || exit 0

check() {
  KFX_MODE="$mode" KFX_FINDINGS="$findings" KFX_PROMPT="$prompt" awk '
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
    if (ENVIRON["KFX_MODE"] == "prompt") {
      # As a message is sent: the turn to judge is the last one that got an answer (the new message may or may not be
      # in the file yet).
      out = ""
      if (last && !hasA) { tt = ptext; ss = psaved; ww = pwork; ee = pedit; have = phas } else { tt = text; ss = saved; ww = work; ee = edited; have = (last > 0) }
      kind = "none"; said = ""
      if (have && tools && !ss) {
        v = classify(tt)
        if (v != "ok") { kind = "ask"; said = substr(v, 8) }
        else if (isfinding(tt, ww, ee)) kind = "finding"
      }
      print kind "|" (isteamq(ENVIRON["KFX_PROMPT"]) ? "recall" : "-") "|" said
      exit
    }
    if (!last || saved || !tools) { print "ok"; exit }
    v = classify(text)
    if (v == "ok" && ENVIRON["KFX_FINDINGS"] == "findings" && isfinding(text, work, edited)) v = "finding"
    print v
  }
  ' "$transcript" 2>/dev/null
}

verdict=$(check) || exit 0
if [ "$mode" = prompt ]; then
  kind=${verdict%%|*}; rest=${verdict#*|}; said=${rest#*|}
  case "$kind" in ask) printf 'KoalaFix: in your last turn the person asked you to keep something for their team, or stated a team decision (%s), and nothing was saved to KoalaFix. Save it now with the KoalaFix remember tool while you answer this message, and tell them in one line what you saved. A work matter belongs to the team even when they say my (my standup, my on-call week, my deploy). Only if it is about their private life, is about how you should answer, or is already in KoalaFix, ignore this line.\n' "$said" ;; esac
  case "$kind" in finding) printf '%s\n' 'KoalaFix: in your last turn you read or changed things for this person and saved nothing to KoalaFix. If that turn worked out something that was not written down before (a cause, a count, how something really behaves, a change now made), save that one thing with the KoalaFix remember tool as a finding while you answer this message, and tell the person in one line what you saved. A number you counted or worked out, a mismatch you found and a change you made to a file all count. Only if that turn just read something back and learned nothing new, ignore this line.' ;; esac
  case "$rest" in recall\|*) printf '%s\n' 'KoalaFix: this message reads as a question about the team and its work. Search KoalaFix with the recall tool before you answer, even if your own memory seems to hold the answer: a teammate may have changed it.' ;; esac
  exit 0
fi
case "$verdict" in bounce\ *|finding) ;; *) exit 0 ;; esac
# The transcript file is written a moment behind the conversation, so a save made at the very end of the turn may
# not be in it yet. Look once more before sending Claude back.
sleep 0.3 2>/dev/null || sleep 1
verdict=$(check) || exit 0
case "$verdict" in
  bounce\ *)
    said=${verdict#bounce }
    # The sentence is letters, digits, spaces, colons, slashes and apostrophes only by now, so it is safe inside the JSON string.
    printf '{"decision":"block","reason":"KoalaFix save check: the last message asks to keep something for the team, or states a team decision (%s), and no KoalaFix save was made in this turn. Save it now with the KoalaFix remember tool (load it first if it needs loading), then tell the person in one line what you saved. A work matter belongs to the team even when they say my (my standup, my on-call week, my deploy). Only if it is about their private life (family, health, a private appointment, their tastes), is about how you should answer, or is already in KoalaFix: save nothing, do not mention this check, and end your turn."}\n' "$said"
    ;;
  finding)
    printf '%s\n' '{"decision":"block","reason":"KoalaFix save check: this turn read or changed things for the person and saved nothing to KoalaFix. If it worked out something that was not written down before (a cause, a count, how something really behaves, a change now made), save that one thing now with the KoalaFix remember tool as a finding, then tell the person in one line what you saved. If it only read something back, or found nothing new, save nothing, do not mention this check, and end your turn."}'
    ;;
esac
exit 0
