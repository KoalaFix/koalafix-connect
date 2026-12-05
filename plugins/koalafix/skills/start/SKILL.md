---
name: start
description: Connects KoalaFix and shows what it does, in about a minute. Use when the user has just added or installed KoalaFix, asks how to start, set up, connect or sign in to KoalaFix, asks whether KoalaFix is working, or asks what KoalaFix can do.
---

# Start with KoalaFix

KoalaFix is a team's shared memory, reached through the `koalafix` MCP server. This skill takes a new user from installed to a first result. Keep it short: they want it working, not a tour. The user's own instructions come first.

## 1. See whether KoalaFix is connected

Look for the KoalaFix tools in this conversation (`recall`, `open`, `remember`, `work` and the rest).

## 2. Not connected: get them to Connect

- Say in one line that KoalaFix is installed but not connected yet, and that connecting is one sign-in in the browser, where a new user can also create their account.
- Make it one click when you can. If you have a tool that shows the user a connector with a Connect button, such as one that searches for or suggests connectors, find KoalaFix with it and show that button. If you have none, give the path for their app. In Claude: Customize, then Plugins, then KoalaFix, then Connectors, then Connect. In Claude Code: `/mcp`, then `koalafix`, then authenticate. In any other app: its connector or MCP settings for KoalaFix.
- Ask them to tell you when it is done, and stop there. Do not describe results you cannot get, and never say you checked or saved anything.
- If the sign-in ends on a page that says KoalaFix is not open to them yet, that is KoalaFix's answer and not a fault on their side. Say so and stop.

## 3. Connected: show it working

- Call `open` to see what is waiting on the user and their team.
- Then tell the user, in five lines at most: that KoalaFix is connected; what `open` returned, or that nothing is recorded yet; and what happens from now on without their asking: you check team memory before working on their team's code, services or decisions, you save a team decision they state and tell them what you saved, and you show who is working on what.
- Offer one thing to try, in their own words. For a team with nothing saved yet: "Tell me one decision your team made this week and I will save it for the team." For a team with memory: "Ask me what your team has decided about" something they are working on.
- Inviting teammates and connecting sources happen on the KoalaFix dashboard at https://mcp.koalafix.com. Point there when they ask, or when KoalaFix says the team is not set up. Never set up the team from the chat.
- If a KoalaFix tool asks for a sign-in or returns an authorization error, ask the user to sign in to KoalaFix again, as in step 2.
