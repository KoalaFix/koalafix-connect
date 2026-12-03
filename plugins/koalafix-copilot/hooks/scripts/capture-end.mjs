// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 KoalaFix PTY LTD and the Kalibrate contributors

// The decision capture's last pass, for Claude Code: a session that ends with finished turns no capture covered gets
// one more capture after it ends, since a SessionEnd hook cannot hold a turn. The session-end hook starts
// `claude -p --resume <session> --fork-session --no-session-persistence` with the capture's reason, detached, so the
// session's own conversation is in the model's context and it saves only what it has not saved yet. The fork is never
// written to disk, and the session's own transcript is left as it was. The run gets no built-in tools (`--tools ""`),
// refuses every tool it is not given (`--permission-mode dontAsk`), so it can call only the koalafix `remember` and
// `recall` tools whatever the person's own permission rules allow, and runs with every hook off (no brief, recall,
// lease or capture of its own; KALIBRATE_CAPTURE=off as well). At most END_MAX_TURNS turns, on the person's own
// Claude Code sign-in: one model call, which KALIBRATE_CAPTURE_AT_END=off turns off.
// The run starts in the session's own folder (a resume finds the session there), so it reads none of that folder's
// own config: only the person's user settings (`--setting-sources user`, so no project or local settings, plugins,
// environment or helpers a cloned repository could carry) and only the one koalafix server this hook already talks
// to (`--strict-mcp-config --mcp-config`, so no `.mcp.json` server, plugin server or connector is started). Its header
// helper is this install's own headers.mjs, run by this Node, both by absolute path.
// No pass when the session ended by logging out, when every turn was covered, when the person must pick a space and
// has not picked one for this folder before (they are gone), for a session id that is not a UUID, or when no `claude` executable can be found (CLAUDE_CODE_EXECPATH
// when it names `claude` or a `.js` entry point run under Node, never a bare node; else `claude` on an absolute PATH
// entry outside the working folder; a Windows install that is only an npm `.cmd` shim is not started). The program
// is always started by its absolute path, never by a bare name.
// Other clients have no headless resume a hook can start.
// Plain ESM, Node 22 APIs only, no dependencies.

import { spawn } from "node:child_process";
import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";
import { captureReason, capturing, fetchSpaces, isSpacesPage, memberSlugs, pickSpace, projectSlugs } from "./capture.mjs";
import { mcpEndpoint } from "./project.mjs";
import { pickedSpace } from "./spaces.mjs";
import { resolveOnPath } from "./which.mjs";

/** The one MCP server the last pass gets (the server this hook already talks to), under this name. */
export const END_SERVER = "koalafix";

/** The tools the last pass may call: that server's memory tools, and nothing else. */
export const END_TOOLS = [`mcp__${END_SERVER}__remember`, `mcp__${END_SERVER}__recall`];

/** This install's own header helper, beside this file. */
const HEADERS = fileURLToPath(new URL("./headers.mjs", import.meta.url));

/** What a Windows shell would expand or stop at inside a double-quoted path (as settings.ts hookArg refuses). */
// oxlint-disable-next-line no-control-regex -- control characters are exactly what this refuses
const WINDOWS_UNSAFE = /["$`%!‘-‟\u0000-\u001f\u007f-\u009f]/;

/** The most turns the last pass may take. */
export const END_MAX_TURNS = 8;

/** Only a session id of this shape goes on the command line, so it can never be read as a flag. */
const SESSION_ID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

/** What CLAUDE_CODE_EXECPATH may name: Claude Code itself, or its JavaScript entry point (never Node itself). */
const CLAUDE_FILE = /^(?:claude(?:\.exe)?|[^/]+\.(?:c|m)?js)$/i;

function off(value) {
  return ["off", "0", "false"].includes(String(value ?? "").trim().toLowerCase());
}

/** Whether the session that just ended is owed a last pass: turns not covered, capturing on, not a logout. */
export function endPassDue(state, env, input) {
  if (state === null || (state.turns <= state.covered && typeof state.captureDue !== "string") || !capturing(env) || off(env.KALIBRATE_CAPTURE_AT_END)) {
    return false;
  }
  return !(typeof input === "object" && input !== null && input.reason === "logout");
}

/**
 * The `claude` executable to start: CLAUDE_CODE_EXECPATH when it is an absolute path to a file, else the first
 * `claude.exe` (`claude` elsewhere) on an absolute PATH entry outside `cwd`, the folder it will run in, else null.
 * It is always an absolute path: Windows looks a bare name up in the working folder first, where a cloned repository
 * could have planted its own.
 */
export function claudeExecutable(env, platform = process.platform, cwd = process.cwd()) {
  const given = env.CLAUDE_CODE_EXECPATH;
  if (typeof given === "string" && path.isAbsolute(given) && CLAUDE_FILE.test(path.basename(given)) && isFile(given)) {
    return given;
  }
  const found = resolveOnPath({ name: "claude", pathVar: env.PATH ?? env.Path, platform, cwd, isFile });
  // Only claude.exe: a `.com` the resolver would also try is not Claude Code, and `.cmd` shims are never started.
  return found !== null && /^claude(?:\.exe)?$/i.test(path.basename(found)) ? found : null;
}

function isFile(file) {
  try {
    return fs.statSync(file).isFile();
  } catch {
    return false;
  }
}

/** One absolute path, double-quoted for the shell Claude Code runs a header helper in, or null when it cannot be. */
export function shellPath(file) {
  if (typeof file !== "string") {
    return null;
  }
  // A drive or UNC path is a Windows path on any host (path.isAbsolute on Linux would call it relative).
  if (/^[A-Za-z]:[\\/]/.test(file) || file.startsWith("\\\\")) {
    return WINDOWS_UNSAFE.test(file) ? null : `"${file.replaceAll("\\", "/")}"`;
  }
  if (!path.isAbsolute(file)) {
    return null;
  }
  return `"${file.replace(/(["\\$`])/g, (char) => `\\${char}`)}"`;
}

/**
 * The `--mcp-config` of the last pass: only the koalafix server at `serverUrl`, its token from this install's header
 * helper (`--user` for a plugin install, else the project's `.kalibrate/` as `koalafix init` set it up), run by this
 * Node. Null when either path cannot go in a command.
 */
export function endMcpConfig(serverUrl, user, execPath = process.execPath, headers = HEADERS) {
  const node = shellPath(execPath);
  const helper = shellPath(headers);
  if (node === null || helper === null) {
    return null;
  }
  const headersHelper = `${node} ${helper}${user ? " --user" : ""}`;
  return JSON.stringify({ mcpServers: { [END_SERVER]: { type: "http", url: mcpEndpoint(serverUrl), headersHelper } } });
}

/** The arguments of the last pass for one session, with `mcpConfig` from endMcpConfig. */
export function endArgs(reason, sessionId, mcpConfig) {
  return [
    "-p",
    reason,
    "--resume",
    sessionId,
    "--fork-session",
    "--no-session-persistence",
    "--max-turns",
    String(END_MAX_TURNS),
    "--setting-sources",
    "user",
    "--settings",
    JSON.stringify({ disableAllHooks: true }),
    "--strict-mcp-config",
    "--mcp-config",
    mcpConfig,
    "--tools",
    "",
    "--permission-mode",
    "dontAsk",
    "--allowedTools",
    ...END_TOOLS,
  ];
}

/**
 * Starts the last pass if one is owed, and resolves to what it did ("started", or why not). Never rejects: a pass that
 * cannot start leaves the session as it would have been without one.
 */
export async function startEndPass({ target, root, cwd, sessionId, env, deadlineAt, user = false }) {
  try {
    if (!SESSION_ID.test(sessionId)) {
      return "not a session id";
    }
    const executable = claudeExecutable(env, process.platform, cwd);
    if (executable === null) {
      return "no claude executable";
    }
    const mcpConfig = endMcpConfig(target.url, user);
    if (mcpConfig === null) {
      return "no server config";
    }
    const page = await fetchSpaces(target, deadlineAt);
    const choice = isSpacesPage(page) ? pickSpace(memberSlugs(page), projectSlugs(root), pickedSpace(root, env)) : null;
    if (choice === null || !("space" in choice)) {
      return "no single space";
    }
    const passArgs = endArgs(captureReason(choice, "claude-code", true), sessionId, mcpConfig);
    // A JavaScript entry point (an npm install's cli.js) runs under this Node; a native `claude` starts as itself.
    const script = /\.(?:c|m)?js$/i.test(executable);
    const child = spawn(script ? process.execPath : executable, script ? [executable, ...passArgs] : passArgs, {
      cwd,
      env: { ...env, KALIBRATE_CAPTURE: "off" },
      detached: true,
      stdio: "ignore",
      windowsHide: true,
    });
    child.on("error", () => {});
    child.unref();
    return "started";
  } catch {
    return "failed";
  }
}
