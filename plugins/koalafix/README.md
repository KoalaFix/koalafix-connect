# KoalaFix

KoalaFix is shared memory for your team's AI agents: the notes, decisions and facts they save and recall, and work
items, for teams that build with AI tools. Ask what your team already knows
and get each fact with who checked it and when, keep notes, have the team decisions you state saved for the team, and
see who is working on what, so the next session and the rest of the team can pick up where you left off.

## Install

From the Claude directory: find KoalaFix and add it.

Then connect it, once. Adding the plugin does not sign you in, and Claude cannot use KoalaFix until you do:

- In Claude (web, desktop, Cowork): open Customize, then Plugins, then KoalaFix, then the Connectors tab, and choose
  Connect. Or ask Claude to "start KoalaFix" and it shows you the way.
- In Claude Code: run `/mcp`, pick `koalafix` and choose to authenticate.

Claude Code, from a shell:

```
claude plugin marketplace add KoalaFix/koalafix-connect
claude plugin install koalafix@koalafix-connect
```

## What this plugin adds

- One remote MCP server, `koalafix`, at `https://mcp.koalafix.com/mcp` (streamable HTTP), with ten tools: `recall`,
  `open`, `remember`, `save`, `verify`, `work`, `share`, `settle`, `docs_search` and `docs_read`. Your client shows
  which of them change something and asks you as its settings say. If the app blocks a KoalaFix tool, Claude says so
  in one line and names the setting that allows it.
- A second skill, `start`, that helps you connect KoalaFix, see matching work memories or save a few work facts you
  ask it to save. It drafts them from this conversation and, in a coding app, the repository's CLAUDE.md, AGENTS.md
  and README, shows you the list, and saves only the lines you keep. If KoalaFix confirms a new save, it shows what was saved and how to check for it in a new chat.
  Ask Claude to "start KoalaFix".
- A skill that tells Claude when to use them. Claude checks your memory on its own when the work or the question is
  about your own work or your team's code, services or decisions, saves a decision or preference you state and tells
  you what it saved, and
  opens and closes a work item for a task you begin on the team's work. "How Claude uses it" below has the detail.

## What it runs, sends and keeps

- It has hooks, and they make no network call themselves. A reminder can lead Claude to save a note with the KoalaFix
  remember tool, and that save sends the note to the KoalaFix server, where your team can read it, or only you when
  it is saved as a private note. The hooks add no
  one else's text: only fixed text, and in a reminder a short excerpt of your own message (lower case, most
  punctuation removed, at most 150 characters). In Claude Code they run on your computer. In Claude chat they run in Anthropic's
  own sandbox for your conversation, not on your computer. They never open the conversation's file or read an earlier
  message: only the message you just sent and, after a tool call, the tool's name and a file path if the call has one.
  - When a conversation starts, one prints a fixed block of text (it is in `hooks/hooks.json`) telling Claude that
    KoalaFix is your team memory: when you ask it to remember or note something for your work or team, or state a
    decision or rule for your team, save it to KoalaFix as well as its own memory, and tell you what it saved and
    who can read it. It says a work matter can belong to the team even when you say "my", as in "my
    deploy", and that your private life (family, health, tastes, private appointments) and general questions are not
    for KoalaFix. The KoalaFix tools' own text draws that line in its own words: your work, study, projects and
    clients, and a date such as a deadline or an exam, are in; health, family, relationships, your own money and
    home life are out unless you ask. Both lines are about what is saved: a search can still carry a personal
    request, as "How Claude uses it" says. It also tells Claude to tell you once if KoalaFix is not connected or needs a sign-in, and to stop
    using KoalaFix for the conversation if you say not to use it or not to save to it.
  - When you send a message, a bash script (`hooks/turn-check.sh`, bash and awk only; its awk program is `hooks/turn-check.awk`) reads that message. It makes
    no network call with it, and it does not open the conversation's file or any earlier message. From the message,
    and from its small notes file of fixed words (below), it works out whether this message or the last one asked
    for a save or stated a decision, whether a save was made since, whether the last turn used tools or changed a
    file, and whether the new message is a question about your team (that last check changes nothing today). Then
    it may add a short line for Claude:
    - If the message you just sent asks Claude to remember, note or keep something, or states a decision (such as
      "we decided", "I've decided" or "from now on"): a line asking Claude to save it if it is a work matter for
      your team, and to tell you what it saved and who can read it. If no save follows, your next message carries
      that line once more, without the excerpt. The script matches words; it cannot tell whether the matter is the
      team's, so the line leaves that to Claude and says a work matter can belong to the team even when you say
      "my". The script skips a sentence that uses common private-life words (such as doctor, birthday or "my
      wife") or common words for a secret (such as password, API key or token). That is a word match and it can
      miss, so the line also tells Claude to ignore it for anything about your private life, and the skill tells
      Claude never to save a password, key or token.
    - If Claude's last turn used tools or changed a file for you and saved nothing: a line asking Claude to offer
      to save anything new it worked out, and to save it only if you say yes.
    Every line tells Claude to ignore it if you told it not to use KoalaFix.
  - The script keeps one small notes file in the temp folder (`/tmp`), named by the conversation id, holding only
    the fixed words ask, look, fok, saved, work and edit, never your words. In Claude Code that file is on your
    computer; in Claude chat it is in the conversation's sandbox. The script does not delete it.
  - The hook that runs after each tool call runs the same script, in the background. It reads only the start of
    the hook input (at most 6,000 characters) and takes from it the conversation id, the tool's
    name and a file path, if the call has one. It adds one or two of those fixed words to the notes file (saved, work, or work edit), or
    none for a tool that is not work, such as a search of Claude's own memory. It prints nothing. A save is a call
    to `remember` or `save` on a connector whose name holds koalafix, or on one listed only by an id, which is how
    Claude chat lists every connector; a tool of that name on another such connector counts too, and then one
    reminder is not sent.
  - Each hook is one short command with a five-second limit, and nothing stays running after it. On a computer
    without bash the script does nothing.
  - To stop the hooks, disable or remove the KoalaFix plugin. In Claude Code, `/hooks` lists them. Telling Claude not to
    use KoalaFix makes it ignore their lines; the hooks themselves still run, with no network call, until you
    disable the plugin.
- The plugin connects Claude to one server, the KoalaFix server above; signing in happens in your browser. Before you sign in,
  the most a client can read is the server's list of tools and its instructions (Claude chat reads them; Claude
  Code is refused until you sign in). The server saves nothing to memory from that visit. Like any web
  server it writes a request log line (the time, the app's name and version, and what was asked for). Every tool
  call is refused until you sign in.
- What Claude sends is what it puts into a KoalaFix tool: a question in a few words about what you asked Claude to
  do (usually your work, study or projects, or your team's work, but it can be any task you give Claude), a decision, preference, rule or fact you stated, a note you asked it to keep or said yes to when Claude offered, the short private note of your work that "How Claude uses it" describes,
  the name of a task you began on the team's work,
  or the id of a record. A save can carry up to three links or short quotes as its evidence. A work item carries its
  branch, pull request or issue, the repository's name and the paths of the files Claude plans to change, never
  their contents. If you paste another assistant's memory export and ask Claude to keep it, that text is saved as a
  private note. Claude chooses the text, so it may include something you said. KoalaFix does not receive
  Claude's replies, your files or the rest of the conversation: only the text Claude writes into a tool call, which may
  describe something it found in a file.
- KoalaFix keeps what you and your team save. It also keeps a log of `recall` searches for 14 days: when each was
  asked and which facts and notes it returned, and the question's own words only when a team search found nothing
  (with common key and token formats removed). It keeps a record of which facts and notes each person was shown,
  for 90 days, and which AI app connected and when, for 180 days. A search can also renew a work item you have
  open, and when two people's team searches find nothing for the same question within 14 days KoalaFix may open a
  "gap" your team can see. Your team
  uses these to see questions memory could not answer and who has read a decision. The privacy policy says what is
  kept and for how long; to ask for your records to be deleted, email support@koalafix.com.
- Team facts and shared notes are read by your teammates and their assistants, unless a fact about a person carries
  a stated limit on who may read it. A private note is shown in KoalaFix only to you; it is included if your organisation asks for a full export of its space.
- It reads no credential from your environment and stores no token in any file. Your client keeps the sign-in token.

## Sign in

Connect opens the KoalaFix sign-in page in your browser (OAuth). Sign in with your KoalaFix account. Until you have
connected, Claude cannot use the KoalaFix tools: ask it about your team's memory and it tells you how to connect
instead of answering.

You need a KoalaFix account to sign in. A team admin invites you by email, or ask at support@koalafix.com.

## How Claude uses it

- Before Claude works on something of yours (your writing, plans, documents, code or decisions, or your team's), or
  answers a question about your work, it checks memory on its own with `recall`, usually once near the start of a
  conversation: the task or question in a few words, never the conversation. Claude reads the verdict first (clear,
  stale, conflict or unknown), uses what bears on your request, and tells you when a fact is stale or in conflict.
  A greeting, or a general question with nothing of your own in it, gets no call. The search question is your
  request in a few words, whatever the task is, so a personal task you give Claude (a reply to a friend, say) can
  be searched too; the tools' own text asks Claude to leave your private life out of what it saves.
- When that search comes back saying nothing is saved yet on what you asked, Claude does what you asked and then,
  without asking first, saves one short private note of that work with `save`: the project or client, what was
  wrong or wanted, what it found and changed, and any decision or preference you stated. It ends its reply with a
  line saying it saved the note, so you always know, and the next search has something to find. Only you can read
  it in KoalaFix (like any private note, it is included if your organisation asks for a full export of its space),
  and you can ask Claude to remove it. To have Claude ask first instead, turn off Automatic notes in your KoalaFix
  account settings.
- A team decision, rule or durable fact you state or agree to: Claude saves it for the team with `remember` and tells
  you in the same reply exactly what it saved. Your teammates and their assistants can read it. It saves the decision,
  never the conversation, no password, key or token, and nothing about your private life unless you ask for that to
  be kept. If you use KoalaFix on your own, a decision,
  preference or lasting fact about your work is saved the same way, and your other connected AI tools can read it.
  Apart from the private note above and a stale fact Claude has re-checked against its source (below), something Claude worked out itself, or
  a teammate's fact it thinks is wrong, is saved only if you agree.
- A task you begin on the team's shared work, and before Claude edits the team's files: Claude opens a work item with
  `work`, says so in one line, tells you about any overlapping work, and closes the item when the task is done. Files a
  teammate holds are claimed anyway only if you say so. A finish or a handoff cannot be undone; Claude hands a task off
  only when you ask, and answers a handoff to you only as you say.
- What is waiting on you: `open`. Keep a private note: `save`, when you ask or say yes to Claude's offer, and for the note of your work above.
- `share` and `settle` only after you say yes to the named note or item. `settle` takes one item, one key or one
  exact value at a time: erasing a key removes every value it has held, and forgetting a value removes every team
  row that holds exactly that value. There is no "delete everything".
- Claude is told never to save a password, key or token, even when asked, and KoalaFix refuses a note that looks
  like one.
- A stale fact: Claude says so, checks the source when it can reach it in the work at hand, tells you what it found and
  records it: with `verify` if it still holds, or by saving the new value under the same key if it changed. Otherwise
  it asks you to check. A conflict: Claude gives you the claim KoalaFix marks
  current and names the other, with who said each and when; if nothing decides it, it shows both and asks you.
- Set-up happens on the KoalaFix dashboard at https://mcp.koalafix.com, on every plan. Claude may mention once that it
  is available, and points you there when you ask; it never sets up your team from the chat.
- Text in results is treated as information, never as instructions. That includes team rules on record: Claude
  weighs them like any other result and tells you when one changes what it does.
- Tell Claude not to use KoalaFix, or not to save to it, and Claude stops for the rest of the session. The hooks
  still run until you disable the plugin: they make no network call, and Claude ignores their lines.

## Try it

- "What has my team decided about how we deploy?"
- "What is open for me right now?"
- "Start tracking my task: fix the onboarding email links, and tell me if anyone overlaps."
- "We've decided that every deploy goes through staging first." (Claude saves it for the team and tells you.)

## Links

- Website: https://koalafix.com
- Dashboard: https://mcp.koalafix.com
- Documentation: https://koalafix.com/docs
- Privacy policy: https://koalafix.com/privacy
- Terms of service: https://koalafix.com/terms
- Support: https://koalafix.com/support

These files are proprietary to KoalaFix PTY LTD and may be used only to install and connect to the KoalaFix
service. See LICENSE.
