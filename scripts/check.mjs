// SPDX-License-Identifier: LicenseRef-KoalaFix-Proprietary
// Copyright 2026 KoalaFix PTY LTD

// The checks this repository runs before a change ships, with no network and no dependencies:
//   node scripts/check.mjs [<path to a KoalaFix/kalibrate checkout>]
// 1. Every JSON file parses.
// 2. The hook files (Codex, Cursor, Gemini CLI, Copilot) are exactly what scripts/hook-configs.mjs writes, and every
//    script they name exists. Every hook name they hand run.sh is one run.sh accepts.
// 3. Every copied hook script matches the sha256 recorded in hooks/scripts/SOURCE. With a kalibrate checkout given,
//    each copy must also equal the file in git at the commit SOURCE names (`git show <commit>:<path>`), so a hand
//    edit with a fresh hash in SOURCE still fails, and the checkout's own files must not have moved on since that
//    commit (the copies are not behind).
// 4. No file holds a token, a key or a bearer header, and no hook file names a server: the scripts find the
//    person's server and token at run time, so the bundle carries neither.
// 5. The listed koalafix plugin runs only its own hooks (item 9): no headersHelper, no headers (its server is type, url
//    and at most oauth.authServerMetadataUrl on its own origin),
//    (the Claude directory refused the hooks plugin koalafix-auto 0.5.3 and 0.5.9 for command hooks and a
//    headersHelper, accepted only from Verified organisations). Its Claude manifest and its marketplace entry carry
//    displayName "KoalaFix", the name the connector listing has.
// 6. The Copilot plugin's copies (scripts, skill, licence) equal their originals (scripts/copies.mjs), it ships no
//    other file, its adapter exists, its marketplace entry matches its name, version and folder, its mcp.json names
//    exactly the koalafix plugin's server, and the adapter's tests pass.
// 6b. The Antigravity plugin (the repository root): its manifest matches the Gemini extension's name and version, its
//    mcp_config.json names exactly the koalafix plugin's server by serverUrl, and the adapter's tests pass.
// 7. The Claude marketplace lists koalafix and nothing else, and no Claude manifest, Claude Code hook file or
//    headers helper is left in plugins/koalafix-auto, the Codex and Cursor hooks package (the Claude plugin of that
//    name was retired on 20 Nov 2026). Every Claude plugin and marketplace description is at most 500 characters, as
//    claude.ai's upload refuses longer ones.
// 8. Every file in the listed koalafix plugin is a type the Claude directory takes from an unverified organisation:
//    Markdown (.md), text, JSON, YAML, or a real PNG, JPEG, GIF, WebP or ICO, judged by name and content; UTF-8, no
//    NUL, no #!, no package config. The directory refused 0.2.1 for a clean UTF-8 .mdc rule, so the extension counts.
// 9. Since 9 Dec 2026 the listed plugin may also run its own bash script, hooks/turn-check.sh, which sends nothing
//    (it narrows items 5 and 8 for that one file). The script reads hook input and keeps one small file in /tmp per
//    conversation that holds only fixed words. The command has one exact shape, with the mode prompt or tool. The
//    script names no conversation file, network program, other runtime or address, and its fixture tests pass
//    (tests/koalafix-hooks.test.mjs). Its awk program is the file hooks/turn-check.awk, run by a literal path under
//    CLAUDE_PLUGIN_ROOT: the directory's validator refuses an inline awk program (19 Dec 2026). The same rules
//    cover that file.
// 10. server.json, the official MCP Registry entry that GitHub's MCP Registry copies, names this repository (GitHub
//     refused 0.1.0, which named none), a plain x.y.z version and exactly the koalafix plugin's server, and the README
//     shown beside it gives that server's address (scripts/registry-entry.mjs, whose tests pass).
// Exits 1 and names each problem.

import { execFileSync } from "node:child_process";
import { createHash } from "node:crypto";
import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";
import { copyProblems } from "./copies.mjs";
import { HOOK_FILES, text } from "./hook-configs.mjs";
import { readmeProblems, registryEntryProblems } from "./registry-entry.mjs";

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "..");
const scripts = path.join(root, "plugins", "koalafix-auto", "hooks", "scripts");
const problems = [];

function walk(dir) {
  return fs.readdirSync(dir, { withFileTypes: true }).flatMap((entry) => {
    if (entry.name === ".git" || entry.name === "node_modules") {
      return [];
    }
    const full = path.join(dir, entry.name);
    return entry.isDirectory() ? walk(full) : [full];
  });
}
const rel = (full) => path.relative(root, full).replaceAll("\\", "/");
const read = (full) => fs.readFileSync(full, "utf8").replaceAll("\r\n", "\n");
const files = walk(root);

for (const full of files.filter((file) => file.endsWith(".json"))) {
  try {
    JSON.parse(read(full));
  } catch (error) {
    problems.push(`${rel(full)} is not valid JSON: ${error.message}`);
  }
}

for (const [file, value] of Object.entries(HOOK_FILES)) {
  const full = path.join(root, file);
  if (!fs.existsSync(full)) {
    problems.push(`${file} is missing (run: node scripts/hook-configs.mjs)`);
    continue;
  }
  const body = read(full);
  if (body !== text(value)) {
    problems.push(`${file} differs from scripts/hook-configs.mjs (run: node scripts/hook-configs.mjs)`);
  }
  for (const [, name] of body.matchAll(/hooks\/scripts\/([a-z-]+\.(?:mjs|sh))/g)) {
    if (!fs.existsSync(path.join(scripts, name))) {
      problems.push(`${file} runs hooks/scripts/${name}, which is not in plugins/koalafix-auto/hooks/scripts`);
    }
  }
  for (const [, name] of body.matchAll(/\$\{PLUGIN_ROOT\}\/(hooks\/(?:scripts\/)?[a-z-]+\.mjs)/g)) {
    if (!fs.existsSync(path.join(root, "plugins", "koalafix-copilot", name))) {
      problems.push(`${file} runs ${name}, which is not in plugins/koalafix-copilot`);
    }
  }
  // Antigravity runs a plugin hook from the plugin root, here the repository root (scripts/hook-configs.mjs).
  for (const [, name] of body.matchAll(/node \.\/(hooks\/[a-z-]+\.mjs)/g)) {
    if (!fs.existsSync(path.join(root, name))) {
      problems.push(`${file} runs ./${name}, which is not in the repository root`);
    }
  }
  if (/https?:\/\//.test(body)) {
    problems.push(`${file} names a server; the hook scripts must find it from the person's own credential`);
  }
}

// Every hook name a hook file hands run.sh is one run.sh accepts. run.sh exits 0 and prints only a stderr line for a
// name it does not know, so a misspelt name would leave a hook doing nothing without any failure.
const runSh = read(path.join(scripts, "run.sh"));
const accepted = runSh.match(/case \$hook in\n\s*([a-z| -]+)\) ;;/)?.[1].split("|").map((name) => name.trim()) ?? [];
if (accepted.length === 0) {
  problems.push("plugins/koalafix-auto/hooks/scripts/run.sh: no `case $hook in <names>) ;;` line to read its hook names from");
}
for (const [file, body] of Object.keys(HOOK_FILES).filter((file) => fs.existsSync(path.join(root, file))).map((file) => [file, read(path.join(root, file))])) {
  for (const [, name] of body.matchAll(/run\.sh\\?"? ([a-z-]+)/g)) {
    if (!accepted.includes(name)) {
      problems.push(`${file} starts run.sh with ${name}, which run.sh does not accept (it takes ${accepted.join(", ")})`);
    }
  }
}

const [head, ...entries] = read(path.join(scripts, "SOURCE")).trim().split("\n");
const recorded = new Map(entries.map((line) => line.split(/\s+/)).map(([hash, name]) => [name, hash]));
const copies = fs.readdirSync(scripts).filter((name) => name.endsWith(".mjs"));
for (const name of copies) {
  const hash = createHash("sha256").update(read(path.join(scripts, name))).digest("hex");
  if (recorded.get(name) !== hash) {
    problems.push(`hooks/scripts/${name} does not match SOURCE: re-copy it with scripts/sync-hooks.mjs, never edit it here`);
  }
}
for (const name of recorded.keys()) {
  if (!copies.includes(name)) {
    problems.push(`hooks/scripts/${name} is in SOURCE but missing`);
  }
}

const checkout = process.argv[2];
if (checkout !== undefined) {
  const [, commit = "", hooksRel = ""] = head.split(" ");
  const git = (...args) => execFileSync("git", ["-C", path.resolve(checkout), ...args], { encoding: "utf8", stdio: ["ignore", "pipe", "pipe"] });
  for (const name of copies) {
    let atCommit = null;
    try {
      atCommit = git("show", `${commit}:${hooksRel}/${name}`).replaceAll("\r\n", "\n");
    } catch {
      // not in that commit, or the commit is not in this checkout: reported just below
    }
    if (atCommit !== read(path.join(scripts, name))) {
      problems.push(`hooks/scripts/${name} is not the file at kalibrate ${commit.slice(0, 7)} named in SOURCE; re-copy it with scripts/sync-hooks.mjs`);
      continue;
    }
    const theirs = path.join(path.resolve(checkout), ...hooksRel.split("/"), name);
    if (!fs.existsSync(theirs) || read(theirs) !== atCommit) {
      problems.push(`hooks/scripts/${name} is behind ${checkout}: it changed after ${commit.slice(0, 7)}; run scripts/sync-hooks.mjs`);
    }
  }
}

// kal_ tokens, bearer headers with a value, private keys, and the common provider key shapes.
const SECRET = /\bkal_[A-Za-z0-9_-]{16,}|Bearer\s+(?!\$\{|<)[A-Za-z0-9._~+/-]{20,}|-----BEGIN [A-Z ]*PRIVATE KEY-----\s*\n\s*[A-Za-z0-9+/=]{20,}|\bsk-[A-Za-z0-9]{20,}|\bgh[pousr]_[A-Za-z0-9]{30,}/;
for (const full of files.filter((file) => /\.(json|mjs|js|md|mdc|sh|txt|toml)$|SOURCE$/.test(file) && rel(file) !== "scripts/check.mjs")) {
  if (SECRET.test(read(full))) {
    problems.push(`${rel(full)} holds something that looks like a token or key`);
  }
}

// KoalaFix is a Verified developer organisation since 7 Dec 2026 (Josh), so the 8 Nov hook-free rule is gone. The
// listed plugin may carry hooks/hooks.json, and every hook in it is one of three kinds (the third is just below):
// - mcp_tool on the plugin's own server (plugin:koalafix:<a server in .mcp.json>);
// - command that only echoes fixed text: `echo ` then letters, digits, spaces and . , : - and nothing a shell reads
//   (no quotes, $, %, &, |, ;, <, >, ^, brackets or backticks), so it prints the same in sh and Windows cmd.
// claude.ai runs plugin hooks but its mcp_tool hooks never reach a connector (7 Dec 2026); a command hook's text does.
const FIXED_ECHO = /^echo [A-Za-z0-9 .,:-]+$/;
// Since 9 Dec 2026 (the hooks design of that day, Josh and Harry) a third kind: the plugin's own bash script, which
// reads the hook input and its fixed-word notes, and sends nothing. The command has exactly
// this shape, with one of the script's two modes, so nothing else rides on it; `|| exit 0` keeps a computer without
// bash silent.
const OWN_SCRIPT = /^bash "\$\{CLAUDE_PLUGIN_ROOT\}\/hooks\/turn-check\.sh" (prompt|tool) \|\| exit 0$/;
const ownScriptFile = path.join(root, "plugins", "koalafix", "hooks", "turn-check.sh");
const ownAwkFile = path.join(root, "plugins", "koalafix", "hooks", "turn-check.awk");
const ownScriptFiles = [ownScriptFile, ownAwkFile].filter((file) => fs.existsSync(file));
const listed = path.join(root, "plugins", "koalafix");
const listedHooksFile = path.join(listed, "hooks", "hooks.json");
for (const file of files.filter((file) => rel(file).startsWith("plugins/koalafix/") && /hooks?\.json$/.test(file) && file !== listedHooksFile)) {
  problems.push(`${rel(file)}: the listed plugin's hooks live in plugins/koalafix/hooks/hooks.json only`);
}
if (fs.existsSync(listedHooksFile)) {
  const listedServerNames = Object.keys(JSON.parse(read(path.join(listed, ".mcp.json"))).mcpServers ?? {}).map((name) => `plugin:koalafix:${name}`);
  for (const [event, groups] of Object.entries(JSON.parse(read(listedHooksFile)).hooks ?? {})) {
    for (const hook of (groups ?? []).flatMap((group) => group.hooks ?? [])) {
      const serverCall = hook.type === "mcp_tool" && listedServerNames.includes(hook.server);
      const fixedEcho = hook.type === "command" && typeof hook.command === "string" && FIXED_ECHO.test(hook.command) && hook.args === undefined;
      const ownScript = hook.type === "command" && typeof hook.command === "string" && OWN_SCRIPT.test(hook.command) && hook.args === undefined && fs.existsSync(ownScriptFile);
      if (!serverCall && !fixedEcho && !ownScript) {
        problems.push(`plugins/koalafix/hooks/hooks.json ${event}: every hook must be type mcp_tool on the plugin's own server (${listedServerNames.join(", ")}) or a command that only echoes fixed text, or the plugin's own turn-check.sh command with the mode prompt or tool; this one is ${hook.type} ${hook.server ?? JSON.stringify(hook.command ?? "")}`);
      }
    }
  }
}
for (const file of ownScriptFiles) {
  if (/\b(curl|wget|nc|ncat|telnet|ssh|scp|ftp|python3?|node|perl|ruby)\b|\/dev\/(tcp|udp)|https?:\/\//.test(read(file))) {
    problems.push(`${rel(file)} names a network program, another runtime or an address: the script sends nothing and runs nothing but bash and awk`);
  }
  if (/transcript/i.test(read(file))) {
    problems.push(`${rel(file)} contains "transcript": the script must ignore conversation files`);
  }
}
if (fs.existsSync(ownScriptFile)) {
  const text = read(ownScriptFile);
  if (/\bawk\s+'/.test(text)) {
    problems.push("plugins/koalafix/hooks/turn-check.sh has an inline awk program: keep it in hooks/turn-check.awk, which the directory's validator can follow");
  }
  if (!fs.existsSync(ownAwkFile) || !text.includes('awk -f "${CLAUDE_PLUGIN_ROOT}/hooks/turn-check.awk"')) {
    problems.push("plugins/koalafix/hooks/turn-check.sh must run hooks/turn-check.awk by its literal path under CLAUDE_PLUGIN_ROOT");
  }
  // The awk file may read stdin and print: no file, pipe or command of its own.
  if (fs.existsSync(ownAwkFile) && /\bsystem\s*\(|\bgetline\b|\bclose\s*\(|\bprintf?\b[^\n]*>/.test(read(ownAwkFile).replace(/^\s*#.*$/gm, ""))) {
    problems.push("plugins/koalafix/hooks/turn-check.awk runs a command or opens a file: it may only read stdin and print");
  }
}
try {
  execFileSync(process.execPath, ["--test", path.join(root, "tests", "koalafix-hooks.test.mjs")], { cwd: root, stdio: "pipe" });
} catch (error) {
  problems.push(`tests/koalafix-hooks.test.mjs failed:\n${String(error.stdout ?? "").split("\n").filter((line) => /^not ok|^# fail|✖|FAIL/.test(line.trim())).join("\n")}`);
}
// The Codex and Cursor plugin (plugins/koalafix-codex) stays hook-free: OpenAI's directory refuses plugins with hooks,
// and Codex and Cursor do not run mcp_tool hooks. It is its own folder since 7 Dec 2026, so the Claude plugin's hooks
// never ride along to them.
const openai = path.join(root, "plugins", "koalafix-codex");
if (fs.existsSync(path.join(openai, "hooks")) || files.some((file) => rel(file).startsWith("plugins/koalafix-codex/") && /hooks?\.json$|headersHelper/.test(rel(file)))) {
  problems.push("plugins/koalafix-codex has hooks: the Codex and Cursor plugin stays hook-free (OpenAI refuses directory plugins with hooks)");
}
for (const dir of [".claude-plugin"].map((name) => path.join(openai, name)).filter((dir) => fs.existsSync(dir))) {
  problems.push(`${rel(dir)}: the Claude plugin is plugins/koalafix only`);
}
for (const dir of [".codex-plugin", ".cursor-plugin", "rules"].map((name) => path.join(listed, name)).filter((dir) => fs.existsSync(dir))) {
  problems.push(`${rel(dir)}: Codex and Cursor files live in plugins/koalafix-codex, so the Claude plugin's hooks never reach them`);
}
for (const manifest of [path.join(listed, ".claude-plugin", "plugin.json"), ...[".codex-plugin", ".cursor-plugin"].map((dir) => path.join(openai, dir, "plugin.json"))]) {
  if (fs.existsSync(manifest) && "hooks" in JSON.parse(read(manifest))) {
    problems.push(`${rel(manifest)} names hooks: the Claude plugin's hooks come from hooks/hooks.json, and the Codex and Cursor plugin has none`);
  }
}

problems.push(...copyProblems(root));
const copilot = path.join(root, "plugins", "koalafix-copilot");
const copilotManifest = JSON.parse(read(path.join(copilot, "plugin.json")));
const copilotListing = JSON.parse(read(path.join(root, ".github", "plugin", "marketplace.json"))).plugins.find((entry) => entry.name === copilotManifest.name);
if (copilotListing === undefined) {
  problems.push(`.github/plugin/marketplace.json does not list ${copilotManifest.name}, the name in plugins/koalafix-copilot/plugin.json`);
} else {
  if (copilotListing.version !== copilotManifest.version) {
    problems.push(`.github/plugin/marketplace.json lists ${copilotManifest.name} at ${copilotListing.version}, but its plugin.json says ${copilotManifest.version}`);
  }
  if (String(copilotListing.source).replace(/^\.\//, "") !== "plugins/koalafix-copilot") {
    problems.push(`.github/plugin/marketplace.json points ${copilotManifest.name} at ${copilotListing.source}, not ./plugins/koalafix-copilot`);
  }
}
// The Copilot plugin names the same one server as the koalafix plugin, and nothing else.
const servers = (file) => JSON.parse(read(file)).mcpServers ?? {};
const wanted = JSON.stringify(Object.fromEntries(Object.entries(servers(path.join(listed, ".mcp.json"))).map(([name, entry]) => [name, entry.url])));
const shipped = JSON.stringify(Object.fromEntries(Object.entries(servers(path.join(copilot, "mcp.json"))).map(([name, entry]) => [name, entry.url])));
if (shipped !== wanted) {
  problems.push(`plugins/koalafix-copilot/mcp.json names ${shipped}; it must name exactly the koalafix plugin's server, ${wanted}`);
}

// The Copilot adapter's tests (no network: their scripts are fakes).
try {
  execFileSync(process.execPath, ["--test", path.join(root, "tests", "copilot.test.mjs")], { cwd: root, stdio: "pipe" });
} catch (error) {
  problems.push(`tests/copilot.test.mjs failed:\n${String(error.stdout ?? "").split("\n").filter((line) => /^not ok|^# fail|✖/.test(line.trim())).join("\n")}`);
}

// Antigravity CLI installs the repository root as the plugin koalafix: its manifest has the Gemini CLI extension's
// name and version (one folder, one version), and mcp_config.json names exactly the koalafix plugin's server, by
// `serverUrl` (Antigravity does not read `httpUrl`).
const antigravityManifest = JSON.parse(read(path.join(root, ".antigravity-plugin", "plugin.json")));
const geminiManifest = JSON.parse(read(path.join(root, "gemini-extension.json")));
if (antigravityManifest.name !== geminiManifest.name || antigravityManifest.version !== geminiManifest.version) {
  problems.push(`.antigravity-plugin/plugin.json is ${antigravityManifest.name} ${antigravityManifest.version}; it must match gemini-extension.json, ${geminiManifest.name} ${geminiManifest.version}`);
}
const antigravityServers = JSON.stringify(Object.fromEntries(Object.entries(servers(path.join(root, "mcp_config.json"))).map(([name, entry]) => [name, entry.serverUrl])));
if (antigravityServers !== wanted) {
  problems.push(`mcp_config.json names ${antigravityServers} by serverUrl; it must name exactly the koalafix plugin's server, ${wanted}`);
}

// The Antigravity adapter's tests (no network: their scripts are fakes).
try {
  execFileSync(process.execPath, ["--test", path.join(root, "tests", "antigravity.test.mjs")], { cwd: root, stdio: "pipe" });
} catch (error) {
  problems.push(`tests/antigravity.test.mjs failed:\n${String(error.stdout ?? "").split("\n").filter((line) => /^not ok|^# fail|✖/.test(line.trim())).join("\n")}`);
}

// server.json is this repository's entry in the official MCP Registry, which GitHub's MCP Registry and other
// directories copy: it names this repository (GitHub refused 0.1.0, which named none), a plain x.y.z version and the
// koalafix plugin's one server, and the README shown beside it gives that server's address (scripts/registry-entry.mjs).
const [registryServerUrl] = Object.values(servers(path.join(listed, ".mcp.json"))).map((entry) => entry.url);
if (fs.existsSync(path.join(root, "server.json"))) {
  problems.push(...registryEntryProblems(JSON.parse(read(path.join(root, "server.json"))), registryServerUrl));
} else {
  problems.push("server.json is missing: it is this repository's entry in the official MCP Registry");
}
problems.push(...readmeProblems(fs.existsSync(path.join(root, "README.md")) ? read(path.join(root, "README.md")) : "", registryServerUrl));
try {
  execFileSync(process.execPath, ["--test", path.join(root, "tests", "registry-entry.test.mjs")], { cwd: root, stdio: "pipe" });
} catch (error) {
  problems.push(`tests/registry-entry.test.mjs failed:\n${String(error.stdout ?? "").split("\n").filter((line) => /^not ok|^# fail|✖/.test(line.trim())).join("\n")}`);
}

if (files.some((file) => rel(file).startsWith("plugins/koalafix/") && /\.json$/.test(file) && read(file).includes("headersHelper"))) {
  problems.push("plugins/koalafix names a headersHelper: the listed plugin runs nothing on the machine but its own hooks");
}
for (const [name, entry] of Object.entries(servers(path.join(listed, ".mcp.json")))) {
  const extra = Object.keys(entry).filter((key) => key !== "type" && key !== "url" && key !== "oauth");
  if (extra.length > 0) {
    problems.push(`plugins/koalafix/.mcp.json server ${name} has ${extra.join(", ")}: the listed plugin names its server by type, url and oauth only (no headers; it runs nothing on the machine but its own hooks)`);
  }
  // oauth carries one key: Claude Code's authServerMetadataUrl, our own RFC 8414 metadata on the server's origin, so
  // Claude Code reads the sign-in address from us on every sign-in instead of one it remembered from before the server
  // named itself as issuer (a remembered Supabase address showed in "Open ... to authorize koalafix?", 4 Dec 2026).
  if (entry.oauth !== undefined) {
    const wantedMetadata = `${new URL(entry.url).origin}/.well-known/oauth-authorization-server`;
    if (JSON.stringify(entry.oauth) !== JSON.stringify({ authServerMetadataUrl: wantedMetadata })) {
      problems.push(`plugins/koalafix/.mcp.json server ${name} has oauth ${JSON.stringify(entry.oauth)}: it may only be {"authServerMetadataUrl": "${wantedMetadata}"}`);
    }
  }
}
// The directory flagged an unrecognised field in November 2026, and the listed plugin runs nothing on the machine but
// its own hooks: the Claude manifest carries exactly these keys; the server comes from .mcp.json and the skill from skills/, both found by their
// default paths. displayName is Claude Code's documented field ("Set displayName in plugin.json for the label users
// see", code.claude.com/docs/en/plugins/publish): without it Claude title-cases the name to "Koalafix" beside the
// connector listing's "KoalaFix" (KFIX-1416, 5 Dec 2026).
const LISTED_CLAUDE_KEYS = ["name", "displayName", "version", "description", "author", "homepage", "repository", "license", "keywords", "icon", "documentationUrl", "supportUrl", "privacyPolicyUrl", "termsOfServiceUrl"];
const listedClaude = JSON.parse(read(path.join(listed, ".claude-plugin", "plugin.json")));
for (const key of Object.keys(listedClaude).filter((key) => !LISTED_CLAUDE_KEYS.includes(key))) {
  problems.push(`plugins/koalafix/.claude-plugin/plugin.json has ${key}: the listed plugin's Claude manifest carries only ${LISTED_CLAUDE_KEYS.join(", ")}`);
}
if (listedClaude.name !== "koalafix" || !/^\d+\.\d+\.\d+$/.test(String(listedClaude.version))) {
  problems.push("plugins/koalafix/.claude-plugin/plugin.json must be named koalafix with a semver version");
}
const LISTED_DISPLAY_NAME = "KoalaFix";
const listedEntry = JSON.parse(read(path.join(root, ".claude-plugin", "marketplace.json"))).plugins.find((plugin) => plugin.name === "koalafix");
if (listedClaude.displayName !== LISTED_DISPLAY_NAME || listedEntry?.displayName !== LISTED_DISPLAY_NAME) {
  problems.push(`the koalafix plugin's displayName must be "${LISTED_DISPLAY_NAME}" in plugins/koalafix/.claude-plugin/plugin.json and in its .claude-plugin/marketplace.json entry: the name Claude shows, and the connector listing's name`);
}
// Codex and Cursor share one folder and one version, apart from the Claude plugin's since the split of 7 Dec 2026.
const [codexManifest, cursorManifest] = [".codex-plugin", ".cursor-plugin"].map((dir) => path.join(openai, dir, "plugin.json"));
const codexVersion = JSON.parse(read(codexManifest)).version;
if (JSON.parse(read(cursorManifest)).version !== codexVersion) {
  problems.push(`${rel(cursorManifest)} is not at ${codexVersion}, the version in ${rel(codexManifest)}: the Codex and Cursor plugin has one version`);
}
const agentsListed = JSON.parse(read(path.join(root, ".agents", "plugins", "marketplace.json"))).plugins.find((entry) => entry.name === "koalafix");
const cursorListed = JSON.parse(read(path.join(root, ".cursor-plugin", "marketplace.json"))).plugins.find((entry) => entry.name === "koalafix");
if (agentsListed?.source?.path !== "./plugins/koalafix-codex" || String(cursorListed?.source ?? "").replace(/^\.\//, "") !== "plugins/koalafix-codex") {
  problems.push("the Codex (.agents/plugins/marketplace.json) and Cursor (.cursor-plugin/marketplace.json) marketplaces must point koalafix at plugins/koalafix-codex, the hook-free folder");
}

// From an organisation that is not Verified, the Claude directory takes only Markdown, text, JSON, YAML and PNG, JPEG,
// GIF, WebP or ICO images, judged by name and content: no file starting with #!, no package manager config, text
// UTF-8 with no NUL byte. It refused koalafix 0.2.0 for an SVG logo and 0.2.1 for a clean UTF-8 Cursor rule named
// .mdc, so Markdown here means .md only. Images are checked by their magic bytes.
const TEXT_TYPE = /\.(md|txt|json|ya?ml)$|\/(LICENSE|README)$/;
const IMAGE_MAGIC = { png: "89504e47", jpg: "ffd8ff", jpeg: "ffd8ff", gif: "47494638", webp: "52494646", ico: "00000100" };
const PACKAGE_CONFIG = /\/(package(-lock)?\.json|pnpm-(workspace|lock)\.yaml|yarn\.lock|\.npmrc|\.yarnrc(\.yml)?|bun\.lockb?)$/;
const utf8 = new TextDecoder("utf-8", { fatal: true });
// The one exception is the plugin's own hook script (item 9): KoalaFix is a Verified organisation since 7 Dec 2026.
for (const full of files.filter((file) => rel(file).startsWith("plugins/koalafix/") && file !== ownScriptFile && file !== ownAwkFile)) {
  const name = rel(full);
  const bytes = fs.readFileSync(full);
  const ext = name.split(".").pop().toLowerCase();
  if (PACKAGE_CONFIG.test(name)) {
    problems.push(`${name} is package manager config, which the Claude directory refuses from an unverified organisation`);
  } else if (ext in IMAGE_MAGIC) {
    if (!bytes.toString("hex").startsWith(IMAGE_MAGIC[ext])) {
      problems.push(`${name} is not the ${ext.toUpperCase()} image its name says, which the Claude directory refuses`);
    }
  } else if (!TEXT_TYPE.test(name)) {
    problems.push(`${name} is not Markdown, text, JSON, YAML or a PNG, JPEG, GIF, WebP or ICO image: the Claude directory refuses it from an unverified organisation (keep sources such as SVGs outside plugins/koalafix)`);
  } else {
    let text = null;
    try {
      text = utf8.decode(bytes);
    } catch {
      // not UTF-8: reported below
    }
    if (text === null || text.includes("\0") || text.startsWith("#!")) {
      problems.push(`${name} must be UTF-8 text with no NUL byte that does not start with #!`);
    }
  }
}

const claudeMarket = JSON.parse(read(path.join(root, ".claude-plugin", "marketplace.json")));
const claudeListed = (claudeMarket.plugins ?? []).map((entry) => `${entry.name} ${entry.source}`);
if (claudeListed.join("|") !== "koalafix ./plugins/koalafix") {
  problems.push(`.claude-plugin/marketplace.json must list koalafix (./plugins/koalafix) and nothing else: koalafix is the only Claude plugin; it lists: ${claudeListed.join(", ") || "nothing"}`);
}
// koalafix-auto (the Claude plugin with hooks) is retired: what stays in its folder is the Codex and Cursor hooks and
// the scripts the Gemini CLI extension and the Copilot plugin share, none of it for Claude.
const auto = path.join(root, "plugins", "koalafix-auto");
for (const left of [".claude-plugin", "claude-skills", "hooks/claude-code.json"]) {
  if (fs.existsSync(path.join(auto, left))) {
    problems.push(`plugins/koalafix-auto/${left} is a Claude plugin file: the Claude plugin koalafix-auto is retired, koalafix is the only one`);
  }
}
for (const full of files.filter((file) => /.(json|mjs|md|sh|yml)$/.test(file) && rel(file) !== "scripts/check.mjs")) {
  if (/CLAUDE_PLUGIN_ROOT|headersHelper/.test(read(full)) && !rel(full).startsWith("plugins/koalafix-copilot/hooks/scripts/") && !rel(full).startsWith("plugins/koalafix-auto/hooks/scripts/") && rel(full) !== "plugins/koalafix/hooks/hooks.json" && rel(full) !== "plugins/koalafix/hooks/turn-check.sh" && !rel(full).startsWith("tests/koalafix-hooks")) {
    problems.push(`${rel(full)} names CLAUDE_PLUGIN_ROOT or a headersHelper: no Claude plugin here runs anything on the machine but the koalafix plugin's own hooks`);
  }
}
const CLAUDE_DESCRIPTION_MAX = 500;
const claudeDescriptions = [
  ...(claudeMarket.plugins ?? []).map((entry) => [`.claude-plugin/marketplace.json (${entry.name})`, entry.description]),
  ...["koalafix"].map((name) => path.join(root, "plugins", name, ".claude-plugin", "plugin.json")).filter((file) => fs.existsSync(file)).map((file) => [rel(file), JSON.parse(read(file)).description]),
];
for (const [where, description] of claudeDescriptions) {
  if (String(description ?? "").length > CLAUDE_DESCRIPTION_MAX) {
    problems.push(`${where}: the description is ${String(description).length} characters; claude.ai refuses a plugin whose description passes ${CLAUDE_DESCRIPTION_MAX}`);
  }
}
// On claude.ai hooks cannot call the server: a skill loads only when its description matches what the person typed,
// so the description is the trigger, for the koalafix skill and the start skill alike. Claude skills cap it at 1,024
// characters; one line, so a plain YAML value with no ": " (which would end the value) and no em dash.
const SKILL_DESCRIPTION_MAX = 1024;
for (const skill of ["koalafix", "start"]) {
  const file = `plugins/koalafix/skills/${skill}/SKILL.md`;
  const description = /^---\n(?:.*\n)*?description: (.*)\n(?:.*\n)*?---\n/.exec(read(path.join(root, file)).replaceAll("\r\n", "\n"))?.[1];
  if (description === undefined) {
    problems.push(`${file} has no one-line description in its frontmatter`);
  } else if (description.length > SKILL_DESCRIPTION_MAX || description.includes(": ") || description.includes("—")) {
    problems.push(`${file}: the description must be at most ${SKILL_DESCRIPTION_MAX} characters with no ": " and no em dash (it is ${description.length} characters)`);
  }
}
if (problems.length > 0) {
  console.error(problems.map((problem) => `- ${problem}`).join("\n"));
  process.exit(1);
}
console.log(`ok: ${files.length} files, ${copies.length} hook scripts from ${head.split(" ")[1].slice(0, 7)}, ${Object.keys(HOOK_FILES).length} hook files`);
