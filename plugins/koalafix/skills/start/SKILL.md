---
name: start
description: Connects KoalaFix and takes a new user to their first saved memory, in a few minutes. Use when the user has just added or installed KoalaFix, asks to get started with KoalaFix or how to start, set up, connect or sign in to it, says "Save what you know about my work to KoalaFix, then show me what you saved", asks whether KoalaFix is working or what it can do, or when KoalaFix shows their memory has nothing saved yet. Not for everyday work once their memory holds something.
---

# Start with KoalaFix

KoalaFix is the memory the user's AI tools share, and their team's when they have one, reached through the `koalafix` MCP server. This skill takes a new user from installed to a first saved memory they can see come back somewhere else. Keep it short: they want it working, not a tour. The user's own instructions come first.

## 1. See whether KoalaFix is connected

Call `open`. KoalaFix is installed but not connected when you do not have its tools (`recall`, `open`, `remember`, `work` and the rest) in this conversation, or when `open` answers with a sign-in, authorization or 401 error: in Claude the tools are listed before the user signs in, and the first call is what asks for the sign-in. Otherwise it is connected: go to step 3 with what `open` returned.

## 2. Not connected: get them to Connect

- Say in one line that KoalaFix is installed but not connected yet, and that connecting is one sign-in in the browser, where a new user can also create their account.
- In Claude (chat, the desktop app or Cowork), say that the plugin works through the KoalaFix connector in Claude's directory, which they add once, and give this link in the same turn: https://claude.ai/directory/46d88a7e-43fc-4a5c-b5dd-dc9954d1ae36. On that page they press Add, then Connect, and sign in. Do not send them to the plugin's own Connectors page, which asks them to add a custom connector instead. Do not call `suggest_connectors` for KoalaFix: for an account that has not added the connector yet, its card says no matching connector was found.
- In Claude Code: `/mcp`, then `koalafix`, then authenticate. In any other app: its connector or MCP settings for KoalaFix.
- Ask them to tell you when it is done, and stop there. Do not describe results you cannot get, and never say you checked or saved anything.
- If the sign-in ends on a page that says KoalaFix is not open to them yet, that is KoalaFix's answer and not a fault on their side. Say so and stop.

## 3. Connected: see what is there

- Call `recall` about their work in a few words ("what I work on"). Their memory is empty when `recall` finds nothing and `open` shows nothing waiting.
- Speak to one person by default: "your memory", "your work". Use team wording ("your team's memory", "your team can read it") only when KoalaFix shows teammates: its instructions or results name other people in their workspace.
- Memory already holds things: do not save anything new. In five lines at most, say KoalaFix is connected, give two or three things it holds and anything `open` shows waiting on them, then offer one thing to try in their own words: "Ask me what you decided about" something they are working on. Then go to step 7.
- Memory is empty: go to step 4.

## 4. Empty: save a few true things about their work

- Offer, in one line, to save what you already know about their work from this conversation and your own memory of them. If they said the sentence from the connect screen, or asked to get started, that is their yes.
- Choose up to five short facts or decisions about their work: what they are building, the tools and stack they use, how they like work done, a decision they have made. Only what they told you or what is plainly true, never a guess. With teammates, only what is about the team's work.
- Nothing private or sensitive (health, money, family, other people's details) unless they say to. Never a password, key or token, also inside a connection string or URL.
- Save each one with its own `remember` call, under a key such as `stack.database`, with the fact as its value. Say each one in a line as you save it.
- You know nothing about their work yet: ask one question ("What are you working on, and what do you use to build it?") and save from their answer.

## 5. Show the list

Under one line such as "Saved to your KoalaFix memory:", list what was saved in plain words, one per line, without keys. If a save was refused or failed, say which and why in a line.

## 6. Show it from a second place

One conversation cannot prove memory. Say in one line: open a new conversation, or another AI tool connected to the same KoalaFix account, and ask "What do you know about my work from KoalaFix?". It answers from what was just saved.

## 7. Point to the dashboard for the rest of set-up

- After the list and the second place, never before, say in one or two lines that the rest of set-up is on their KoalaFix dashboard at https://mcp.koalafix.com, where the Set-up agent walks them through it. There they can see everything that was saved and connect another AI tool; with teammates, an admin invites people, and on Premium the team connects the tools it works in. Do not promise tool connections to someone on the free plan.
- Memory that already held things (step 3): give this pointer when `open` showed their set-up as not finished. If you cannot tell, offer it once as an option.
- You never do the set-up yourself: no inviting, no connecting tools, no workspace settings from the chat.

## 8. What happens from here

- One line: from now on you check their KoalaFix memory before working on their projects, and save a decision as they state it, telling them what you saved.
- If a KoalaFix tool asks for a sign-in or returns an authorization error, ask the user to sign in to KoalaFix again, as in step 2.
