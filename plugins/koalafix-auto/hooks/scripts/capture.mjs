// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 KoalaFix PTY LTD and the Kalibrate contributors

// The Stop hook's decision capture: at the end of the first turn, then again once CAPTURE_TURNS turns or
// CAPTURE_MINUTES minutes have passed since the last capture, the hook holds the turn with a reason that tells the
// model to save each decision the session made about the team's shared work with `remember` (kind decision, lane
// team), and each finding or result it reached for that work (kind note, ADR-0113), in its own words, skipping what it
// already saved. The model in the session does the writing: the Stop hook
// makes no model call and sends no transcript, and the reason never carries the person's prompt. The only request it
// adds is one read of the person's spaces (`GET /api/v1/spaces`), on each turn it holds. When a session ends with
// turns no capture covered, the session-end hook covers them (capture-end.mjs).
// Only a session a person is attending captures, since a held turn in a scripted run replaces the answer the script
// reads. Each client says so differently, and only where a real run showed it (see `attended`): Claude Code with
// CLAUDE_CODE_SESSION_ATTENDED, Codex in its transcript's first line. Cursor and Gemini CLI hand a hook nothing that
// tells their scripted runs (`cursor-agent -p`, `gemini -p`) from a person's, so they never hold.
// Which space: the space the person picked for this folder before (spaces.mjs); else their only member space; else
// the member space named after this project (the slug `koalafix init` gives a project's space: the repository's name,
// or the folder's); else none, and the reason tells the model to ask the person which space before it saves, once a
// session. No member space, nothing to save to: no hold.
// Plain ESM, Node 22 APIs only, no dependencies.

import fs from "node:fs";
import path from "node:path";
import { findRepository, remoteName } from "./label.mjs";
import { readApi } from "./connect.mjs";

/** The default turns and minutes after the last capture that make the next one due. */
export const CAPTURE_TURNS = 4;
export const CAPTURE_MINUTES = 20;

/** How many spaces an "ask the person" reason lists by name. */
export const MAX_LISTED_SPACES = 8;

/** A space slug as the server makes them. Anything else is never put into a reason. */
const SLUG = /^[a-z0-9](?:[a-z0-9-]{0,62}[a-z0-9])?$/;

function isRecord(value) {
  return typeof value === "object" && value !== null && !Array.isArray(value);
}

/**
 * A name as `koalafix init` slugs it into a space (cli `spaceFor`): accents dropped, lower case, every run of other
 * characters one `-`, at most 40 characters, no `-` at either end. Null when nothing is left.
 */
export function slugOf(name) {
  const slug = String(name)
    .trim()
    .slice(0, 80)
    .normalize("NFKD")
    .replace(/[̀-ͯ]/g, "")
    .toLowerCase()
    .replace(/[^a-z0-9]+/g, "-")
    .slice(0, 40)
    .replace(/^-+|-+$/g, "");
  return slug === "" ? null : slug;
}

/**
 * The slugs a space named after this project could have: the repository's `origin` name, the repository's folder,
 * then the project folder itself. Read from files, never by running git.
 */
export function projectSlugs(root, home) {
  const resolved = path.resolve(root);
  const repo = findRepository(resolved, home);
  const names = repo === null ? [path.basename(resolved)] : [remoteName(repo.commonDir), path.basename(repo.top), path.basename(resolved)];
  return [...new Set(names.filter((name) => typeof name === "string").map(slugOf).filter((slug) => slug !== null))];
}

/** The slugs of the spaces the person is a member of, from a `SpacesPage` (an org admin's view-only rows dropped). */
export function memberSlugs(page) {
  const rows = isRecord(page) && Array.isArray(page.spaces) ? page.spaces : [];
  return rows.filter((row) => isRecord(row) && typeof row.role === "string" && typeof row.slug === "string" && SLUG.test(row.slug)).map((row) => row.slug);
}

/**
 * Where the session's decisions go: `{ space }` for the space the person picked for this folder (`picked`, while they
 * are still in it), their only space or the one named after the project, `{ ask }` (every member space, the reason names the first eight) when there are
 * several and none is, null when the person is in no space.
 * @param {string[]} members
 * @param {string[]} slugs
 * @param {string | null} [picked]
 */
export function pickSpace(members, slugs, picked = null) {
  if (members.length === 0) {
    return null;
  }
  if (picked !== null && members.includes(picked)) {
    return { space: picked };
  }
  if (members.length === 1) {
    return { space: members[0] };
  }
  const named = slugs.find((slug) => members.includes(slug));
  return named === undefined ? { ask: members } : { space: named };
}

/** Whether the client is already continuing the turn because of a stop hook: Claude Code, Codex, Gemini CLI, Cursor. */
export function continuing(input) {
  if (!isRecord(input)) {
    return false;
  }
  return input.stop_hook_active === true || (typeof input.loop_count === "number" && input.loop_count > 0);
}

/**
 * Whether this turn's end may be held for the capture: not while the client continues for a stop hook, and not after
 * a turn Cursor reports as aborted or failed (its `status`), which would spend the session's one capture on it.
 */
export function holdable(input) {
  if (continuing(input)) {
    return false;
  }
  return !isRecord(input) || input.status === undefined || input.status === "completed";
}

/** Whether a read-API answer is a `SpacesPage`, so an empty member list really means no space. */
export function isSpacesPage(page) {
  return isRecord(page) && Array.isArray(page.spaces);
}

/** The Codex session sources a person drives: the terminal UI, and the IDE extension and desktop app. */
export const CODEX_ATTENDED_SOURCES = ["cli", "vscode"];

/** How much of a Codex transcript the hook reads for its first line (about 18 KB in Codex 0.145). */
const META_BYTES = 256 * 1024;

/**
 * The `source` Codex wrote in the `session_meta` line that opens a session's transcript ("cli" for the terminal UI,
 * "vscode" for the IDE extension and desktop app, "exec" for `codex exec` and its SDK, "mcp", a sub-agent's object),
 * or null when there is no such line or it is not a string.
 */
export function codexSource(transcriptPath) {
  if (typeof transcriptPath !== "string" || !path.isAbsolute(transcriptPath)) {
    return null;
  }
  let fd;
  try {
    fd = fs.openSync(transcriptPath, "r");
    const buffer = Buffer.alloc(META_BYTES);
    const read = fs.readSync(fd, buffer, 0, META_BYTES, 0);
    const end = buffer.subarray(0, read).indexOf(10);
    const first = JSON.parse(buffer.subarray(0, end === -1 ? read : end).toString("utf8"));
    const source = isRecord(first) && first.type === "session_meta" && isRecord(first.payload) ? first.payload.source : undefined;
    return typeof source === "string" ? source : null;
  } catch {
    return null;
  } finally {
    if (fd !== undefined) {
      fs.closeSync(fd);
    }
  }
}

/**
 * Whether a person attends this session, so a held turn reaches them rather than replacing the answer a script reads.
 * - Claude Code sets CLAUDE_CODE_SESSION_ATTENDED for its hooks itself: "1" for the terminal, IDE and desktop sessions
 *   a person drives, "0" for `claude -p`, the Agent SDK, background and child sessions, whatever the parent's
 *   environment said. An older Claude Code without it is told apart by CLAUDE_CODE_ENTRYPOINT (`sdk-cli`, `sdk-ts`).
 *   Read for Claude Code only: any other client started from a Claude Code session inherits that session's value.
 * - Codex gives a `codex exec` hook the same input and environment as the terminal UI's, but its transcript opens
 *   with the session's source. `codex exec resume` of a terminal session keeps "cli" there, so a session whose turn
 *   runs with approvals off (`permission_mode` "bypassPermissions", what `codex exec` runs with unless told otherwise)
 *   never counts, nor does one whose transcript cannot be read.
 * - Cursor, Gemini CLI and Copilot: never. Their scripted runs give a hook the same input, environment and pipes as a
 *   person's (`copilot -p` included).
 * @param {Record<string, string | undefined>} env
 * @param {string} [client]
 * @param {unknown} [input] the hook's input
 */
export function attended(env, client = "claude-code", input = null) {
  if (client === "claude-code") {
    const flag = env.CLAUDE_CODE_SESSION_ATTENDED;
    if (flag === "0" || flag === "1") {
      return flag === "1";
    }
    return !String(env.CLAUDE_CODE_ENTRYPOINT ?? "").startsWith("sdk");
  }
  if (client === "codex") {
    return isRecord(input) && input.permission_mode !== "bypassPermissions" && CODEX_ATTENDED_SOURCES.includes(codexSource(input.transcript_path) ?? "");
  }
  return false;
}

/**
 * Whether this session captures. KALIBRATE_CAPTURE: "off" never, "always" in every session and every client (a
 * scripted run that wants it, or a person who accepts the risk in Cursor or Gemini CLI), else when attended.
 * @param {Record<string, string | undefined>} env
 * @param {string} [client]
 * @param {unknown} [input] the hook's input
 */
export function capturing(env, client = "claude-code", input = null) {
  const mode = String(env.KALIBRATE_CAPTURE ?? "").trim().toLowerCase();
  if (mode === "off" || mode === "0" || mode === "false") {
    return false;
  }
  return mode === "always" || attended(env, client, input);
}

function positive(text, fallback) {
  const value = Number.parseInt(String(text ?? ""), 10);
  return Number.isFinite(value) && value > 0 ? value : fallback;
}

/** The turns and minutes between captures: KALIBRATE_CAPTURE_TURNS and KALIBRATE_CAPTURE_MINUTES, else the defaults. */
export function captureEvery(env) {
  return { turns: positive(env.KALIBRATE_CAPTURE_TURNS, CAPTURE_TURNS), minutes: positive(env.KALIBRATE_CAPTURE_MINUTES, CAPTURE_MINUTES) };
}

/**
 * Whether the turn that just ended is due a capture. `state.turns` counts this turn; `state.covered` is the turn count
 * the last capture covered and `state.capturedAt` its time (null before the first). The first turn is always due.
 */
export function captureDue(state, now, every) {
  if (state.capturedAt === null) {
    return true;
  }
  const since = state.turns - state.covered;
  return since > 0 && (since >= every.turns || now - state.capturedAt >= every.minutes * 60_000);
}

// ADR-0113: findings and results too. In 398 graded real searches, 71 asked for something nobody had saved, and the
// same research was looked up again with nothing saved in between (the 3 Dec recall study). A decision-only capture
// never writes those, so it names them, and the call sends them as notes.
export const WHAT =
  "save each decision this session made about the team's shared work (code, conventions, process, ownership, handoffs), and each finding or result it reached for that work, so teammates' assistants know it";
export const FOUND =
  "A finding is what a finished piece of research or investigation found: the answer, and where its full write-up is. A result is a number, outcome or state the session measured or changed: a test or benchmark result, something switched on or off, a first time something worked.";

/** The remember calls for one space: a decision as a decision, a finding or result as a note. */
export function callText(space) {
  return `For each decision call the koalafix remember tool with kind "decision", lane "team", space "${space}"; for each finding or result, the same with kind "note".`;
}

/** The same calls once the person names the space. */
export const ASKED_CALL = 'once they answer, call the koalafix remember tool with kind "decision" (kind "note" for a finding or result), lane "team" and that space.';

// KFIX-1255 (the 3 Dec staging proof): Codex's capture saved "we're not changing anything for now", said beside an
// opinion question, as the decision "will not switch for now"; the reason said what to save and never what is not a
// decision. A choice the person makes to keep something, or not to do it, is still one; a pause is not.
export const NOT_A_DECISION =
  "A question, an opinion, an idea still being weighed or a \"not now\" that leaves everything as it was is not a decision: save as a decision only what the person decided or agreed to, or a rule they set.";

// KFIX-771 (the KFIX-770 audit): a changed decision goes under the key that held the old state, so recall never serves
// the old value as clear beside a keyless note; and the no-duplicates rule names the edit route, so a correction is an
// edit, not a second note that contradicts the first.
export const RULES = [
  "Write each one in your own words, in one or two sentences: what was decided and why, or what was found or measured and where the full write-up is.",
  "Save only what this session worked out, measured or decided, never what it read back from team memory.",
  "Never quote the person's messages or copy any prompt text, and do not set user_words.",
  "Leave out anything personal (health, HR, pay, private life) and any secret, token or credential.",
  NOT_A_DECISION,
  "A decision that changes a fact already saved under a key goes under that key (recall it, then remember with that key, the new value and replaces: its current ref), not into a decision note.",
  'A decision note about a saved key passes links: [{kind: "about", to: "<that key>"}].',
  "Skip everything this session already saved to the team: look at your earlier koalafix remember calls, and do not save it again in other words, even when its answer said duplicate or near_duplicate; to correct one, edit that note by id, or give its key the new value, instead of saving another.",
].join(" ");

/**
 * How the held turn ends. The person hears in one line what went to the team, and nothing at all when nothing did, so
 * a session that decided nothing ends on its own answer. Gemini CLI replaces the answer it held with the next one, so
 * there the model always gives its answer again.
 */
function ending(client) {
  const told = "one short line telling the person what you saved to the team";
  if (client === "gemini-cli") {
    return `If nothing team-relevant was decided or found, or it is already saved, save nothing. Then give the person your previous answer again, with ${told} if you saved any.`;
  }
  return `If you save nothing now (nothing team-relevant was decided or found, or it is already saved), stop at once and write nothing at all: no reply, no closing line, no offer and no mention of this note. If you saved any, write ${told}, then finish.`;
}

/** How the held turn ends when the model must ask which space: the question is its reply, and nothing to save is no question. */
function askEnding(client) {
  const again = client === "gemini-cli" ? " Give the person your previous answer again first, then ask." : "";
  return `If nothing team-relevant was decided or found, or it is already saved, save nothing and ask nothing.${again} The question is your whole reply: no other closing line.`;
}

/** The last pass after a session ended (capture-end.mjs): nobody reads its reply. */
const END_HEAD = "KoalaFix (a hook, after this session ended; the person has gone and reads no reply):";
const END_ENDING = "If nothing team-relevant is left to save, save nothing. Write no reply either way.";

/**
 * The reason the Stop hook holds the turn with, for a `pickSpace` answer; with `atEnd`, the prompt of the last pass
 * after the session ended, which is only ever given a `{ space }` answer.
 */
export function captureReason(choice, client = "claude-code", atEnd = false) {
  const head = "KoalaFix (a hook, now and then in a session): before you finish,";
  if (atEnd && "space" in choice) {
    return `${END_HEAD} ${WHAT}. ${FOUND} ${callText(choice.space)} ${RULES} ${END_ENDING}`;
  }
  if ("space" in choice) {
    return `${head} ${WHAT}. ${FOUND} ${callText(choice.space)} ${RULES} ${ending(client)}`;
  }
  const more = choice.ask.length - MAX_LISTED_SPACES;
  const listed = `${choice.ask.slice(0, MAX_LISTED_SPACES).map((slug) => `"${slug}"`).join(", ")}${more > 0 ? ` and ${more} more` : ""}`;
  return [
    `${head} ${WHAT}. ${FOUND} The person is in several KoalaFix spaces (${listed}) and none is named for this project, so do not save yet:`,
    "list each one in one short line and ask the person which space it belongs in (this folder's saves go there from now on,",
    `so they are asked once); ${ASKED_CALL} ${RULES} ${askEnding(client)}`,
  ].join(" ");
}

/** The person's spaces over the read API: `GET <server>/api/v1/spaces` answers a `SpacesPage`. */
export async function fetchSpaces(target, deadlineAt) {
  // Through the breaker (connect.mjs readApi): a server in its cool-off is not asked and the read fails at once; a
  // server that is down starts a cool-off, and one that answers clears it.
  return readApi(target, "/api/v1/spaces?limit=200", deadlineAt);
}
