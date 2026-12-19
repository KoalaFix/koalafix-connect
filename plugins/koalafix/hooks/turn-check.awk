# SPDX-License-Identifier: LicenseRef-KoalaFix-Proprietary
# Copyright 2026 KoalaFix PTY LTD
#
# The awk program of the KoalaFix turn check (turn-check.sh runs it with awk -f). It reads the hook input on stdin,
# finds the message just sent, and prints one line: ask or none, recall or -, look, fok, and the sentence that asks.
# It opens no file, runs no command and makes no network call.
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
