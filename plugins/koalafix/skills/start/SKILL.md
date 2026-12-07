---
name: start
description: Use for explicit first-time setup or connection requests such as "start KoalaFix" or "Save what you know about my work to KoalaFix, then show me what you saved". Helps the user connect, see matching work memory or make an authorized first save. Not for everyday work, a routine status or capabilities question, or a search with no matches.
---

# Start with KoalaFix

Use the `koalafix` MCP server. Keep it short and follow the user's instructions. If this skill is loaded for ordinary work or a status or capabilities question, answer that question without starting onboarding or writing memory.

## 1. See whether KoalaFix is connected

- If `open` or `recall` is not available, say this conversation lacks the tools needed to check KoalaFix. Give the relevant connection steps below without assuming KoalaFix is installed or signed out.
- Otherwise call `open({})`. A sign-in request or sign-in error means they need to connect or reconnect; use step 2. For a different error, such as a permission denial, timeout or service failure, say what you could not check and why if known. Do not infer that they are signed out, their memory is empty, or anything was saved. Continue to step 3 only after a successful response.

## 2. Not connected: get them to Connect

- Explain the issue you actually saw. If they need to connect, have them sign in in the browser. New users can create an account if sign-up is available to them.
- If a custom KoalaFix server is already configured, use its sign-in rather than switching to the standard connector. For the standard connector in Claude (chat, the desktop app or Cowork), give the KoalaFix directory link in the same turn: https://claude.ai/directory/46d88a7e-43fc-4a5c-b5dd-dc9954d1ae36. On that page they press Add, then Connect, and sign in. Use this link rather than the plugin's own Connectors page or `suggest_connectors`.
- In Claude Code: `/mcp`, then `koalafix`, then authenticate. In any other app: its connector or MCP settings for KoalaFix.
- Ask them to tell you when it is done, and stop there. Do not describe results you cannot get, and never say you checked or saved anything.
- If the sign-in ends on a page that says KoalaFix is not open to them yet, that is KoalaFix's answer and not a fault on their side. Say so and stop.

## 3. Connected: see what is there

- Call `recall({about: "what I work on"})`. If it fails, stop before writing and handle the error as in step 1. No matches means only that this search found no matching work memory. `open` lists waiting items, not saved memory; report any relevant item separately, including an explicit set-up item. Never infer empty memory from the two results.
- Talk about "your work" and speak to one person by default. Refer to teammates only when KoalaFix shows them. Still explain where a save goes in step 4; a one-person workspace isn't a private lane.
- Matching saved facts or notes: do not save anything new in this onboarding flow. In a few lines, show up to three actual results, note anything relevant that's waiting, and suggest a follow-up about their work. Then go to step 7.
- Successful search with no matching saved facts or notes: say you did not find matching work memory, then go to step 4, whether or not there is a waiting item.

## 4. No matching work memory: offer a first save

- Say that these would be saved to the workspace's team memory, even if they're the only member now. The connect-screen sentence or another explicit request to save is authorization; a request to start, connect or check status is not. If they haven't authorized saving, offer it and wait. If `remember` is unavailable, say you can't save from this conversation.
- Choose up to five short facts or decisions the user has stated about their work, from this conversation or available memory. Don't ask them to repeat known facts. If there are none, ask "What are you working on?" and use their answer. Don't guess or include private or sensitive details, passwords, keys or tokens, including in URLs and connection strings.
- Before each write, check the proposed key with `recall({key: "booking.database"})` in the same workspace. Skip it if a key exists even without a visible current value, a similar key is reported, or it's unclear whether the key is unused. A hidden-memory warning, an ambiguous result or an error is not clearance to write. Don't change an existing value or count it as newly saved. For a sign-in error stop the batch and follow step 2; report any earlier confirmed saves first.
- Only after a clear miss for that key, make one `remember` call with `content`, the key, a value and its kind. Use `new_key: true` to keep the write from being routed to a different spelling; it is not a create-only guarantee. For example: `remember({content: "The booking site uses PostgreSQL.", key: "booking.database", value: "PostgreSQL", kind: "fact", new_key: true})`.

## 5. Show the list

- Under "Saved to KoalaFix:", list only new facts the server confirmed it saved as current, one per line in plain words without keys. Separately report skips, duplicates, disputes or challenges, refusals, and failures, with the reason when known. If the write outcome is unclear, say you couldn't confirm it and recheck the key before any retry. Don't count an uncertain or disputed result as a confirmed new save.
- If sign-in became necessary during the batch, report the results so far and ask them to reconnect (step 2). Stop there for this turn.
- No confirmed new save: say so and skip the proof instructions. Do not use a "Saved" heading. Go directly to step 7.
- At least one confirmed new save and no sign-in interruption: go to step 6.

## 6. Show it from a second place

Only after at least one confirmed new save, invite the user to open a new conversation or use another AI assistant connected to the same KoalaFix workspace and ask "What do you know about my work from KoalaFix?". This is a way to test retrieval, not a promise that it worked. Count it as verified only if a KoalaFix `recall` in that other conversation actually returns one of the saved facts. Then give the dashboard pointer; don't wait for the other conversation or imply you saw it.

## 7. Point to the dashboard for the rest of set-up

- After the save outcome and any retrieval invitation, offer the KoalaFix dashboard to review the memory they have access to or continue set-up. Use the dashboard URL KoalaFix returns for this connection if available; for the standard connector it is https://mcp.koalafix.com. If no save was needed, mention the dashboard when `open` shows unfinished set-up or offer it as an option.
- Connecting another supported AI assistant is different from connecting a workplace source. Mention invitations for workspace admins only and workplace source connections only if the workspace has the relevant Premium access. Don't promise a particular dashboard feature, role or entitlement if you can't confirm it.
- You never do the set-up yourself: no inviting, no connecting tools, no workspace settings from the chat.

## 8. What happens from here

- If helpful, show them what they can ask for explicitly next time: "Check KoalaFix for what we decided about the booking site" or "Save this work decision to KoalaFix". Don't promise automatic recall or saving in later chats.
