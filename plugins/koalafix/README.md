# KoalaFix

KoalaFix is shared team memory and work items for teams that build with AI tools. Ask what your team already knows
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
- A second skill, `start`, that connects KoalaFix, saves a few true things about your work as your first memories,
  shows you the list and how to see them from a new conversation or another AI tool, then points you to the dashboard
  to finish set-up: ask Claude to "start KoalaFix".
- A skill that tells Claude when to use them. Claude checks team memory on its own when the work or the question is
  about your team's own code, services or decisions, saves a team decision you state and tells you what it saved, and
  opens and closes a work item for a task you begin on the team's work. "How Claude uses it" below has the detail.

## What it runs, sends and keeps

- It has two hooks, and both run each time you send a prompt. It has no script files and starts no background
  process.
  - In Claude Code, the text of the prompt you send (up to 2,000 characters of it) goes to the KoalaFix server's
    `recall`, which answers with what your team already knows. So every prompt you type in Claude Code reaches the
    KoalaFix server, not only what Claude chooses to send. The server searches with that text and keeps no copy of
    it: unlike a question Claude asks `recall` itself, it is not added to the 30-day log of `recall` questions. As
    with every `recall`, the server records which facts and notes you were shown, for 90 days.
    claude.ai and Cowork do not make this call (December 2026).
  - Everywhere, a `command` hook runs `echo` on your computer to print a fixed one-line reminder to use KoalaFix
    team memory. It reads nothing and sends nothing.
- It talks to one address, the KoalaFix server above. Before you sign in, Claude can only read the server's list of
  tools, and the server keeps nothing from it; every tool call, the prompt hook's included, is refused until you
  sign in.
- Apart from your prompts in Claude Code (above), what Claude sends is what it puts into a KoalaFix tool: a question in
  a few words about the team work in hand, a
  team decision, rule or fact you stated, a note you asked it to keep, the name of a task you began on the team's work,
  or the id of a record. Claude chooses that text, so it may include something you said. KoalaFix does not receive
  Claude's replies, your files or the rest of the conversation.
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

- Before Claude works on your team's own code, services or decisions, or answers a question about them, it checks team
  memory on its own with `recall`: the task or question in a few words, never the conversation (in Claude Code the
  prompt hook above has already sent your prompt). You get the verdict
  first (clear, stale, conflict or unknown). A general question that is not about your team gets no call.
- A team decision, rule or durable fact you state or agree to: Claude saves it for the team with `remember` and tells
  you in the same reply exactly what it saved. Your teammates and their assistants can read it. It saves the decision,
  never the conversation, nothing personal and no password, key or token. Something Claude worked out itself, or a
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
