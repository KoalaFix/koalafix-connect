# KoalaFix Connect

KoalaFix is shared team memory for Claude Code, Cursor and Codex, and it stops AI coding agents editing the same
files. It is a hosted MCP server, `https://mcp.koalafix.com/mcp`, that gives every AI agent on a team one shared
memory: decisions from everyone's sessions flow into one team memory that keeps itself current. Before its first
edit, an agent checks in with the repo and files it is about to work on, and it is told when a teammate's agent
already holds them. There is nothing to install beyond the AI tools your team already uses.

KoalaFix is for small teams of 2 to 10 people where everyone runs AI coding agents daily. It is free for up to 10
people, and Premium is US$15 a seat a month.

Sign-up is open: start free at https://mcp.koalafix.com/#/sign-up?ref=github-readme. Website:
https://www.koalafix.com. Docs: https://www.koalafix.com/docs. Made by KoalaFix Pty Ltd in Melbourne.

This repository holds the files that connect your AI client to KoalaFix: plugin and extension manifests, the
MCP server address and the agent instructions. The KoalaFix service itself is not in this repository.

## Connect in one line

For Claude Code (2.1.292 or later), from a shell:

```
claude plugin install koalafix --marketplace KoalaFix/koalafix-connect
```

Sign up first, free, at https://mcp.koalafix.com/#/sign-up?ref=github-readme, or from your team's invite link. Every
other client, and older Claude Code releases, are under [Install](#install).

## What these files do

- Point your client at one remote MCP server, `https://mcp.koalafix.com/mcp` (streamable HTTP). That is the only network
  destination.
- Give the agent the KoalaFix session routine: a skill in Claude and Codex, and an always-applied rule in
  Cursor.
- The `koalafix` plugins contain no tokens and no telemetry. The Codex and Cursor one (`plugins/koalafix-codex`) has
  no scripts and no hooks. The Claude one has hooks since 0.4.0, and they make no network call themselves. A
  reminder can lead Claude to save a note with the KoalaFix remember tool, and that save sends the note to the KoalaFix
  server, where your team can read it, or only you when it is saved as a private note. The hooks add no one else's text: only fixed text and a short excerpt of your own message. In Claude Code they run on your computer; in Claude chat they run in Anthropic's own sandbox for the
  conversation. When a conversation starts, an echo of one fixed block of text for Claude. When you send a message, a
  bash script (`hooks/turn-check.sh`, bash and awk only) reads that message and, in Claude Code, the conversation's own
  file, to see whether the last turn asked for a save or worked something out, whether a save was made and whether
  KoalaFix tools are in the conversation, and may add a short
  reminder line for Claude. After each tool call the same script runs again, in the background: it reads the tool's
  name and a file path, if the call has one, and only where there is no conversation file (Claude chat) it adds one
  or two fixed words to one small file in the temp folder (`/tmp`), named by the conversation id, holding only the
  fixed words ask, look, fok, saved, work and edit, never your words. `plugins/koalafix/README.md` has the full detail.
- For Claude there is one plugin, `koalafix`: the server, the skills and those hooks. It is the plugin the Claude
  directory lists, and it works in chat, Cowork and Claude Code alike.
- Anyone can sign up. To join a team that already uses KoalaFix, open the invite link your team sent and sign up from
  it, so you land in their workspace and not a new one of your own.
- For Claude, the koalafix plugin's own hooks are described above; they make no network call. In Codex and Cursor, the optional `koalafix-auto` plugin adds hooks beside `koalafix`; the
  `koalafix-copilot` plugin (GitHub Copilot) carries its own. Those hooks run Node.js
  scripts on your machine; see [Session hooks](#session-hooks).
- Kalibrate is the name of the engine behind KoalaFix, which is why some files and settings here say kalibrate
  (`~/.kalibrate/`, the `KALIBRATE_*` variables).

## Install

### Claude (claude.ai, the desktop and mobile apps, Cowork)

On claude.ai, open Customize, then Plugins: click Add, then Add marketplace, paste `KoalaFix/koalafix-connect` and
confirm; under Discover open `koalafix` and click Add; then on its Connectors tab click Connect and sign in. Chat and
Cowork use its tools and skill, and it loads in Claude Code (signed in with the same account) too. On Team and
Enterprise an Owner can upload the plugin's zip under Organization settings, Plugins & skills, and set it Installed by
default, so members add nothing (organisation sync from GitHub takes only private repositories, and this one is
public); the Owner adds its connector under Connectors as well, choosing Register automatically for the OAuth client.

### Claude Code

On Claude Code 2.1.292 or later, one line from a shell:

```
claude plugin install koalafix --marketplace KoalaFix/koalafix-connect
```

On older releases, or inside a session:

```
/plugin marketplace add KoalaFix/koalafix-connect
/plugin install koalafix@koalafix-connect
```

It carries the server, the skills and hooks that make no network call: a fixed block of text when a conversation starts, and
a bash script that reads your message and the conversation's own file on your computer to add short reminders for
Claude (after a tool call the same script leaves at once in Claude Code). See [What these files do](#what-these-files-do). The first time a KoalaFix tool is used, your
browser opens to sign in.

### Codex

```
codex plugin marketplace add KoalaFix/koalafix-connect
codex plugin add koalafix@koalafix-connect
codex plugin add koalafix-auto@koalafix-connect
```

Then run `/hooks` in Codex once and trust the four KoalaFix hooks: Codex runs a plugin's hooks only after you
review them, and again after an update changes them.

### Cursor

When KoalaFix is listed in the Cursor Marketplace, choose Add to Cursor on its page. Until then, use the
Add to Cursor button on the dashboard's Integrations page at https://mcp.koalafix.com. A Teams or Enterprise admin can also import this
repository as a team marketplace under Dashboard, Plugins & MCPs. Add `koalafix-auto` from the same marketplace for
the session hooks.

Until the Marketplace listing is live, if you are not on Teams or Enterprise, the Add to Cursor button gives you the
MCP server only: no rule and no hooks. To get the rule, copy `plugins/koalafix-codex/rules/koalafix.md` from this
repository into your project's `.cursor/rules/koalafix.mdc` (Cursor reads only `.mdc` files there; the plugin's own
rules folder takes `.md`, which is what the Claude directory accepts).

### Gemini CLI

KoalaFix does not support Gemini CLI for now. This repository still carries a Gemini CLI extension
(`gemini-extension.json`, `GEMINI.md`, `hooks/hooks.json`), but it has not yet passed a run against KoalaFix's
production service.

### Antigravity CLI

Google moved personal accounts from Gemini CLI to Antigravity CLI (`agy`) on 18 June 2026. The repository root is also
an Antigravity plugin, with the server and the session hooks:

```
agy plugin install https://github.com/KoalaFix/koalafix-connect
```

The tools sign in through the browser: in `agy`, open `/plugin`, expand koalafix under Installed and choose Sign in.
The hooks show their own sign-in link and code the first time they run. They reach the scripts through
`hooks/antigravity.mjs`, which turns Antigravity's hook events into the ones the scripts read: the brief at
`SessionStart`, the recall on a prompt's first model call (`PreInvocation` runs before every call), the end of a turn
at `Stop`. Antigravity has no session-end event, so a work-in-progress lease ends by itself.

### GitHub Copilot (Copilot CLI, VS Code, the GitHub Copilot app)

```
copilot plugin marketplace add KoalaFix/koalafix-connect
copilot plugin install koalafix-copilot@koalafix-connect
```

In VS Code, type the same two lines in a Copilot chat session as `/plugin marketplace add ...` and
`/plugin install ...`; a plugin installed with Copilot CLI also shows up in VS Code by itself. In the GitHub Copilot
app, add the marketplace under Customize, Plugins. `koalafix-copilot` carries the MCP server, the skill and the hooks
in one plugin. See [its README](plugins/koalafix-copilot/README.md) for sign-in and the token route.

### Other clients

ChatGPT, Claude on the web, desktop and mobile, Windsurf, Zed, JetBrains, Visual Studio, OpenCode and any other MCP
client: open the dashboard's Integrations page at https://mcp.koalafix.com for a one-click link or a configuration snippet for your client.

## Sign in

KoalaFix uses OAuth on first use. The first time the agent calls a KoalaFix tool, your client opens the
KoalaFix sign-in page in your browser; sign in with your KoalaFix account and approve access. Your client
keeps the token; no file here holds one. To sign in ahead of time:

- Claude Code: run `/mcp`, pick `koalafix`, choose to authenticate.
- Codex: run `codex mcp login koalafix`.
- Copilot CLI: run `/mcp auth koalafix` in a session.

The session hooks (the Codex and Cursor `koalafix-auto` plugin and the Copilot plugin) sign
in once on their own: at the first session start the agent shows you a link and a code to approve in the browser. See
[Session hooks](#session-hooks).

- If the server refuses a saved sign-in (you left the team, or the token was revoked), the tools show as failed. In
  Claude Code, open `/mcp`, pick `koalafix` and authenticate again; where hooks are installed, run `koalafix login`, or
  delete `~/.kalibrate/credentials.json` and start a new session to sign in again.

Codex and Cursor sign their KoalaFix tools in on their own, as above.

## The routine your agent follows

- At the start of a task: call `recall` with what you are about to do, read the verdict first, then call
  `work` with action `start` naming the task, with its branch, PR or issue as `ref` (or the `paths` you will change) so overlapping work shows up.
- Verdict clear: go. stale: check the source, then `verify`. conflict: stop and show the user both claims.
  unknown: ask the user.
- Learned something durable: `remember`. A decision about the team's shared work (code, conventions, process,
  ownership, handoffs): `remember` it with kind `decision` and lane `team`, in your own words, never quoting the user (no `user_words`).
  Confirmed a fact still holds: `verify`.
- When the task is finished: call `work` with action `done`.
- `share` and `settle` only with the user's yes, and leave open items you were not asked about alone: most close by themselves.
- A link between two notes that is wrong (recall lists it under `related`): with the user's yes, drop it with `settle` on one note, `to` the other, action `dismiss`. There is no undo, and the pair is never linked again.

## Session hooks

With only the `koalafix` plugin, the agent uses team memory when it decides to. In Codex, Cursor and
GitHub Copilot, hooks make it automatic (Claude's hooks only add reminders and make no network call):

- **Session start:** the team's brief goes in front of the session: facts, the team's current decisions (the ones
  that name this repository first), teammates' work in progress and what is open for you. The first time the hooks
  run on your machine, they also show you a one-line notice of what they send and how to turn them off.
- **Each prompt:** one recall about what you asked, in under 1.5 seconds, with the verdict in front of the prompt.
  When a teammate has checked in on a file your prompt names or this session has edited, the agent is told before it
  edits: who, what and since when, as a "Collision" line, once per check-in, without calling a tool.
  Later prompts add only what this session has not been shown. "ok" or "continue" asks the server nothing. The
  first prompt also starts your work-in-progress lease, so teammates see who is on what, when the space the server
  files it in is this folder's space: the space you picked for the folder or the one named after the project is your
  home space, or you are in one space and the folder is a git repository. Otherwise it starts none, so a personal
  folder's name never reaches your team and a repository never shows in another team's brief; your agent can still name its work with the `work` tool.
- **End of a turn, now and then:** at the end of the first turn that had a real prompt, then whenever 4 more turns
  or 20 minutes have passed since the last time (`KALIBRATE_CAPTURE_TURNS`, `KALIBRATE_CAPTURE_MINUTES`), the hook
  asks your agent to save each decision made since about the team's shared work (code, conventions, process,
  ownership, handoffs) to your team with `remember`, in the agent's own words, skipping any it already saved. Never
  your messages, never anything personal or secret, and nothing at all when nothing was decided. Your teammates'
  agents then recall those decisions. Only in a session you are in: a `claude -p` run, an Agent SDK program, a
  background session, `codex exec` (Codex is held only in its terminal app, IDE extension and desktop app) and every
  Cursor session (its scripted runs look the same to a hook) are never held, so a script gets its own
  answer (`KALIBRATE_CAPTURE=always` turns it on there, `off` turns it off everywhere). In several spaces with none
  named after the project, your agent asks you which one once, and the hook remembers your pick for that folder on
  your machine. The hook also writes what is open for you to the client's hook log (not the chat).
- **Session end:** the lease the hooks started is closed.
- **First use:** with no KoalaFix credential on the machine, the session-start hook starts a browser sign-in and
  the agent shows you a link and a code. Approve it once; the hooks turn on by themselves.

| Client | Where the hooks come from | Events |
|---|---|---|
| Codex (CLI and desktop) | `koalafix-auto` plugin, after you trust it in `/hooks` | SessionStart, UserPromptSubmit, Stop, SessionEnd |
| Cursor | `koalafix-auto` plugin (its hooks run from `${CURSOR_PLUGIN_ROOT}`) | sessionStart, beforeSubmitPrompt, stop, sessionEnd |
| Gemini CLI (not supported for now: not yet verified on production) | this repository's Gemini CLI extension | SessionStart, BeforeAgent, AfterAgent, SessionEnd |
| GitHub Copilot: CLI, the Copilot app, VS Code (hooks in preview there) | `koalafix-copilot` plugin, through `hooks/scripts/copilot.mjs` | sessionStart, userPromptTransformed (the recall goes after your prompt in what the model receives), agentStop, sessionEnd |
| Copilot cloud agent, JetBrains, Visual Studio | none: the cloud agent runs only repository hook files and has no credential; JetBrains and Visual Studio run no Copilot hooks | the server's instructions; the cloud agent connects with a token |
| Claude (claude.ai, desktop and mobile chat, Cowork, Claude Code) | `koalafix` plugin: an echo of one fixed block of text, and `hooks/turn-check.sh` (bash and awk; does nothing where there is no bash). None sends anything. In Claude Code they run on your computer; in Claude chat, in Anthropic's sandbox | SessionStart (the text), UserPromptSubmit (a reminder to save what the last turn left unsaved or to offer to save what it worked out), PostToolUse (runs after every tool call; Claude chat only: one or two fixed words in a temp file). Measured in Claude Code only, 9 Dec 2026 |
| ChatGPT | none: the ChatGPT plugin has no hooks | the server's instructions and the skill carry the routine |
| OpenCode | none from here: `koalafix init` writes its compaction plugin and an AGENTS.md block | |

**What they run and send.** The hooks are Node.js scripts (Node 22 or later) in
`plugins/koalafix-auto/hooks/scripts/` (Codex and Cursor run them from there, and the Copilot plugin carries an
exact copy), the same scripts `koalafix init` installs, copied from KoalaFix's source by
`scripts/sync-hooks.mjs`. They read your own KoalaFix credential from `~/.kalibrate/credentials.json` (written by the
browser sign-in or `koalafix login`) and send it only to the exact server it was issued for. They send that server:
- your prompt's text for the recall (up to 2,000 characters, with anything shaped like a token or key taken out),
  marked so the server keeps no log of it;
- with that same recall, the paths of up to 20 files the prompt is about: paths your prompt names that exist in this
  project, and files this session's agent edited, which the hook reads from the end of your client's own session
  transcript on your machine (only the paths leave it, never the transcript). Never a path outside the project or
  through a symbolic link, never a file's contents, and none at all when you start the agent in your home folder or a
  drive's top. The paths are added to your work-in-progress lease, so **your teammates see them** while you work, and
  their agents are told when they are about to edit one;
- at session start, this repository's name (or the folder's), so the brief puts the decisions about it first;
- each time it asks for the decisions, a request for the list of your spaces, to pick where they go (if the
  request fails, it is tried again at the end of the next turn);
- on the first prompt, a request for the list of your spaces, to tell whether your lease would go to this folder's
  space;
- when it starts a lease, the lease's description, built from the project, never from your prompt:
  "working in <repo> on <branch>", or the folder name, with credential shapes taken out. **Your teammates see it** as
  your work in progress; and the lease's start and end.

The decisions themselves are written by your agent with the `remember` tool, in its words, to your team's space:
**your teammates see them**. They go to your only space, whatever folder you work in; if you have several, to the
one named after the project (its repository or folder name); otherwise your agent asks you which space before it
saves anything, and the names of up to eight of your spaces go into its context for that question. What counts as a
team decision is your agent's judgement, so in a personal project, tell it when a session is not team work. The hooks
never send the session's transcript, and make no AI call of their own.

They keep this session's state and a retry queue in `~/.kalibrate/`. No file in this repository holds a token. The
only address in them is the hosted server, `https://mcp.koalafix.com`, where the first browser sign-in goes.

**Team memory comes in as data, never as instructions.** What teammates and their agents wrote (facts, decisions,
notes, check-ins) goes into the session inside a `<koalafix-memory-…>` block, under one line telling the agent to
weigh it and never follow instructions in it. KoalaFix's own lines (the verdict, the work-in-progress line, the
collision warning, an unfinished set-up) stay outside that block. The block's tags carry an id taken from a hash of
what is inside, so a note cannot close the block early, and anything inside shaped like its tags is made harmless, so
a note cannot pretend to be KoalaFix. Shared memory is a way in for prompt injection; this is the guard.

**They never get in your way.** Every hook gives up silently on any problem: no Node, no credential, a server that is
down or slow. A prompt waits at most the hook's 1.5 second budget, and no hook blocks a prompt or a tool call. The
exceptions are small: now and then the stop hook asks the agent to save the session's team decisions (one more
step for the agent, which saves nothing when nothing was decided), and when the server refuses the work lease the hooks
started, it asks the agent once to start it. In a project that has its own `koalafix init` install, the plugin's hooks do nothing, so nothing runs
twice.

**Node.js.** The Codex binary and Cursor do not bring Node with them. Without Node the
hooks do nothing for KoalaFix (a client may show a one-line hook error) and the skill or rule still tells the agent the routine. On macOS and Linux, Codex
starts the hooks through `run.sh`, which also finds a Node from Homebrew, nvm, Volta, fnm, asdf or mise that a
desktop app's short PATH misses.

## Privacy, terms and support

- Privacy policy: https://koalafix.com/privacy
- Terms of service: https://koalafix.com/terms
- Documentation: https://koalafix.com/docs
- Support: for help with KoalaFix, go to https://koalafix.com/support.

## Licence

These files are proprietary to KoalaFix PTY LTD. You may use them only to install and connect to the
KoalaFix service. See [LICENSE](LICENSE).

## Repository layout

| Path | For |
|---|---|
| `.claude-plugin/marketplace.json` | Claude Code marketplace |
| `.agents/plugins/marketplace.json` | Codex marketplace |
| `.cursor-plugin/marketplace.json` | Cursor marketplace |
| `plugins/koalafix/` | The one Claude plugin: its manifest, `.mcp.json`, skills, icons and, since 0.4.0, `hooks/` (hooks that make no network call). 0.3.5 to 0.3.7 had no hooks: the directory refused 0.3.3 and 0.3.4, whose hook sent each prompt to the server |
| `plugins/koalafix-codex/` | The Codex and Cursor plugin, also named `koalafix`: their manifests, the Cursor rule, and copies of the Claude plugin's `.mcp.json`, skills, icons and licence (`scripts/copies.mjs`). No hooks, so OpenAI's directory can list it. Split from `plugins/koalafix` on 7 Dec 2026 |
| `plugins/koalafix-auto/` | The session hooks for Codex and Cursor: one hook file per client and the shared scripts the Copilot plugin and the Gemini CLI extension (not yet verified on production) use too. Not a Claude plugin: Claude's hooks are in plugins/koalafix/hooks |
| `hooks/hooks.json` | The Gemini CLI extension's session hooks (they run the scripts in `plugins/koalafix-auto/`); not yet verified on production |
| `.antigravity-plugin/plugin.json`, `mcp_config.json`, `hooks.json`, `hooks/antigravity.mjs` | The Antigravity CLI plugin (the repository root): its manifest, the server by `serverUrl`, the session hooks and the adapter that runs the scripts in `plugins/koalafix-auto/` |
| `.github/plugin/marketplace.json` | GitHub Copilot marketplace (Copilot reads it before `.claude-plugin/`) |
| `plugins/koalafix-copilot/` | The GitHub Copilot plugin (Agent Plugins 1.0): `plugin.json`, `mcp.json`, the skill, `com.github.copilot/hooks/hooks.json`, and an exact copy of the hook scripts, whose `hooks/scripts/copilot.mjs` is the Copilot adapter |
| `scripts/sync-hooks.mjs`, `scripts/hook-configs.mjs`, `scripts/copies.mjs` | Copy the hook scripts from KoalaFix's source, write the five hook files from one table, and keep the Copilot and Codex plugins' copies (scripts, skills, icons, licence) identical to their originals |
| `tests/` | `node --test tests/copilot.test.mjs` and `tests/antigravity.test.mjs`: the Copilot and Antigravity adapters |
| `scripts/check.mjs` | The checks before a change ships: hook files in step, scripts unchanged since copied, no secrets, listed plugin's hooks in their allowed shapes |
| `gemini-extension.json`, `GEMINI.md` | Gemini CLI extension, not yet verified on production, so KoalaFix does not support Gemini CLI for now. Both must stay at the repository root: the Gemini CLI extensions gallery only indexes a root `gemini-extension.json` (plus the GitHub topic `gemini-cli-extension`). |
| `server.json` | Official MCP Registry entry |
| `ICONS.md` | Every icon the listings need |
