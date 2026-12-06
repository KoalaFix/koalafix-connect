---
name: start
description: Connects KoalaFix and shows what it does, in about a minute. Use when the user has just added or installed KoalaFix, asks how to start, set up, connect or sign in to KoalaFix, asks whether KoalaFix is working, or asks what KoalaFix can do.
---

# Start with KoalaFix

KoalaFix is a team's shared memory, reached through the `koalafix` MCP server. This skill takes a new user from installed to a first result. Keep it short: they want it working, not a tour. The user's own instructions come first.

## 1. See whether KoalaFix is connected

Call `open`. KoalaFix is installed but not connected when you do not have its tools (`recall`, `open`, `remember`, `work` and the rest) in this conversation, or when `open` answers with a sign-in, authorization or 401 error: in Claude the tools are listed before the user signs in, and the first call is what asks for the sign-in. Otherwise it is connected: go to step 3 with what `open` returned.

## 2. Not connected: get them to Connect

- Say in one line that KoalaFix is installed but not connected yet, and that connecting is one sign-in in the browser, where a new user can also create their account.
- Where you have Claude's `suggest_connectors` tool, show the Connect button in the same turn: call it with uuids `["46d88a7e-43fc-4a5c-b5dd-dc9954d1ae36"]`, the KoalaFix connector in Claude's directory (the same server as this plugin), and keywords `["team"]`. If the tool is not loaded yet, load it first. If that uuid is refused, call `search_mcp_registry` with `["koalafix"]` and pass the `directoryUuid` of its KoalaFix result instead. Pass the directory uuid, never the plugin's server name. If it returns no connector, give the Claude link below instead.
- Without it, if you have another tool that shows a connector with a Connect button, show KoalaFix's. If you have none, give the way for their app. In Claude: the link https://claude.ai/directory/46d88a7e-43fc-4a5c-b5dd-dc9954d1ae36, which opens KoalaFix in Claude's directory, then Add, then Connect. In Claude Code: `/mcp`, then `koalafix`, then authenticate. In any other app: its connector or MCP settings for KoalaFix.
- Ask them to tell you when it is done, and stop there. Do not describe results you cannot get, and never say you checked or saved anything.
- If the sign-in ends on a page that says KoalaFix is not open to them yet, that is KoalaFix's answer and not a fault on their side. Say so and stop.

## 3. Connected: show it working

- Tell the user, in five lines at most: that KoalaFix is connected; what `open` returned in step 1 (what is waiting on them and their team), or that nothing is recorded yet; and what happens from now on without their asking: you check team memory before working on their team's code, services or decisions, you save a team decision they state and tell them what you saved, and you show who is working on what.
- Offer one thing to try, in their own words. For a team with nothing saved yet: "Tell me one decision your team made this week and I will save it for the team." For a team with memory: "Ask me what your team has decided about" something they are working on.
- Inviting teammates and connecting sources happen on the KoalaFix dashboard at https://mcp.koalafix.com. Point there when they ask, or when KoalaFix says the team is not set up. Never set up the team from the chat.
- If a KoalaFix tool asks for a sign-in or returns an authorization error, ask the user to sign in to KoalaFix again, as in step 2.
