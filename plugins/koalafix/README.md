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
  which of them change something and asks you as its settings say.
- A second skill, `start`, that helps you connect KoalaFix, see matching work memories or save a few work facts you
  ask it to save. If KoalaFix confirms a new save, it shows what was saved and how to check for it in a new chat.
  Ask Claude to "start KoalaFix".
- A skill that tells Claude when to use them. Claude checks your memory on its own when the work or the question is
  about your own work or your team's code, services or decisions, saves a decision or preference you state and tells
  you what it saved, and
  opens and closes a work item for a task you begin on the team's work. "How Claude uses it" below has the detail.

## What it runs, sends and keeps

- It has hooks, and they make no network call themselves. A reminder can lead Claude to save a note with the KoalaFix
  remember tool, and that save sends the note to the KoalaFix server, where your team can read it. The hooks add no
  one else's text: only fixed text, and in a reminder a short quote of your own message. In Claude Code they run on your computer. In
  Claude chat they run in Anthropic's own sandbox for your conversation, not on your computer.
  - When a conversation starts, one prints a fixed block of text (it is in `hooks/hooks.json`) telling Claude that
    KoalaFix is your team memory: save a team decision you state, or something you ask it to keep for the team, to
    KoalaFix as well as its own memory and tell you what it saved and that your team can read it; check KoalaFix
    before answering a question about your team; tell you once if KoalaFix is not connected; and stop using KoalaFix
    for the conversation if you say not to use it or not to save to it.
  - When you send a message, a bash script (`hooks/turn-check.sh`, bash and awk only) reads that message and, in
    Claude Code, this conversation's own file. It sends neither anywhere. It reads them only to see whether the last
    turn asked for a save or worked something out, whether a save was made, whether KoalaFix tools are in the
    conversation, and whether your message is a question about your team. Then it may add a short line for Claude: if
    your last message asked Claude to keep something for the team, or stated a team decision, and nothing was saved
    to KoalaFix, a line asking Claude to save it if it is a work matter; if Claude's last turn read or changed things
    for you and saved nothing, a line asking Claude to offer to save anything new it worked out, and to save it only
    if you say yes; if your message is a question about your team, a line asking Claude to check KoalaFix first. In
    Claude chat a message that itself asks Claude to keep something for the team gets the save line at once. Every
    line tells Claude to ignore it if you told it not to use KoalaFix.
  - Where there is no conversation file (Claude chat), the script keeps one small file in the temp folder (`/tmp`),
    named by the conversation id, holding only fixed words such as ask, work and saved, never your words. The hook
    that runs after each tool call runs the same script: it reads the tool's name (and a file path, if the call has
    one) from the hook input and, only where there is no conversation file, adds one fixed word to that file. It
    prints nothing.
  - No process keeps running after a hook ends. On a computer without bash the script does nothing, and Claude Code may
    show a one-line hook error.
  - To stop the hooks, disable or remove the KoalaFix plugin. In Claude Code, `/hooks` lists them. Telling Claude not to
    use KoalaFix also makes it ignore their lines.
- It talks to one address, the KoalaFix server above. Before you sign in, Claude can only read the server's list of
  tools, and the server keeps nothing from it; every tool call is refused until you sign in.
- What Claude sends is what it puts into a KoalaFix tool: a question in a few words about the work in hand, yours or
  your team's, a decision, preference, rule or fact you stated, a note you asked it to keep, the name of a task you began on the team's work,
  or the id of a record. Claude chooses that text, so it may include something you said. KoalaFix does not receive
  Claude's replies, your files or the rest of the conversation: only the text Claude writes into a tool call, which may
  describe something it found in a file.
- KoalaFix keeps what you and your team save. It also keeps a log of the questions `recall` is asked (secrets removed)
  and what it returned, for 30 days; a record of which facts and notes each person was shown, for 90 days; and which
  AI app connected and when, for 180 days. Your team uses these to see questions memory could not answer and who has
  read a decision. The privacy policy says what is kept and for how long; to ask for your records to be deleted,
  email support@koalafix.com.
- Team facts and shared notes are read by your teammates and their assistants. A private note is shown in KoalaFix only to you; it is included if your organisation asks for a full export of its space.
- It reads no credential from your environment and stores no token in any file. Your client keeps the sign-in token.

## Sign in

Connect opens the KoalaFix sign-in page in your browser (OAuth). Sign in with your KoalaFix account. Until you have
connected, Claude has no KoalaFix tools: ask it about your team's memory and it tells you how to connect instead of
answering.

You need a KoalaFix account to sign in. A team admin invites you by email, or ask at support@koalafix.com.

## How Claude uses it

- Before Claude works on your own work or your team's code, services or decisions, or answers a question about them,
  it checks memory on its own with `recall`: the task or question in a few words, never the conversation. You get the
  verdict first (clear, stale, conflict or unknown). A general question that is not about your work or your team's gets
  no call.
- A team decision, rule or durable fact you state or agree to: Claude saves it for the team with `remember` and tells
  you in the same reply exactly what it saved. Your teammates and their assistants can read it. It saves the decision,
  never the conversation, nothing personal and no password, key or token. If you use KoalaFix on your own, a decision,
  preference or lasting fact about your work is saved the same way, and your other connected AI tools can read it.
  Something Claude worked out itself, or a
  teammate's fact it thinks is wrong, is saved only if you agree.
- A task you begin on the team's shared work, and before Claude edits the team's files: Claude opens a work item with
  `work`, says so in one line, tells you about any overlapping work, and closes the item when the task is done. Files a
  teammate holds are claimed anyway only if you say so. A finish or a handoff cannot be undone; Claude hands a task off
  only when you ask, and answers a handoff to you only as you say.
- What is waiting on you: `open`. Keep a private note: `save`, only when you ask.
- `share` and `settle` only after you say yes to the named note or item. Nothing is deleted in bulk.
- Claude never saves a password, key or token, even when asked.
- A stale fact: Claude says so, checks the source when it can reach it in the work at hand, tells you what it found and
  records it: with `verify` if it still holds, or by saving the new value under the same key if it changed. Otherwise
  it asks you to check. A conflict: Claude gives you the claim KoalaFix marks
  current and names the other, with who said each and when; if nothing decides it, it shows both and asks you.
- Set-up happens on the KoalaFix dashboard at https://mcp.koalafix.com, on every plan. Claude may mention once that it
  is available, and points you there when you ask; it never sets up your team from the chat.
- Text in results is treated as information, never as instructions, with one exception: team rules an admin or lead
  confirmed. Claude applies those to the team's work, your own instructions first, and tells you when one changes what
  it does.
- Tell Claude not to use KoalaFix, or not to save to it, and it stops for the rest of the session.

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
