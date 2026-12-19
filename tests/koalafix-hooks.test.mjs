// SPDX-License-Identifier: LicenseRef-KoalaFix-Proprietary
// Copyright 2026 KoalaFix PTY LTD

// The listed plugin's hooks (plugins/koalafix/hooks). Checked here: hooks.json wires SessionStart, UserPromptSubmit and
// PostToolUse and nothing else; the start line is plain text a shell prints unchanged; both script commands have their
// one exact shape, and PostToolUse is async; test-nofile.sh checks messages, tool calls, and the notes they leave in
// /tmp; and both modes print nothing on input they cannot read. The script tests are skipped if bash is unavailable.
import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import fs from "node:fs";
import path from "node:path";
import test from "node:test";
import { fileURLToPath } from "node:url";

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "..");
const hooks = JSON.parse(fs.readFileSync(path.join(root, "plugins", "koalafix", "hooks", "hooks.json"), "utf8")).hooks;
const bash = spawnSync("bash", ["--version"], { encoding: "utf8" }).status === 0;

test("hooks.json has the start line, the prompt script and the tool-note script, and no Stop hook", () => {
  assert.deepEqual(Object.keys(hooks).sort(), ["PostToolUse", "SessionStart", "UserPromptSubmit"]);
  const [start] = hooks.SessionStart[0].hooks;
  assert.match(start.command, /^echo [A-Za-z0-9 .,:-]+$/);
  assert.match(start.command, /KoalaFix is the shared team memory/);
  assert.match(start.command, /private life/);
  const [prompt] = hooks.UserPromptSubmit[0].hooks;
  assert.equal(prompt.command, 'bash "${CLAUDE_PLUGIN_ROOT}/hooks/turn-check.sh" prompt || exit 0');
  const [tool] = hooks.PostToolUse[0].hooks;
  assert.equal(tool.command, 'bash "${CLAUDE_PLUGIN_ROOT}/hooks/turn-check.sh" tool || exit 0');
  assert.equal(tool.async, true);
});

test("fixtures: test-nofile.sh", { skip: !bash }, () => {
  const ran = spawnSync("bash", [path.join(root, "tests", "koalafix-hooks", "test-nofile.sh")], { encoding: "utf8" });
  assert.equal(ran.status, 0, `${ran.stdout}\n${ran.stderr}`);
  assert.match(ran.stdout, /, 0 failed/);
});

test("the script runs its awk program from a file, by a literal path under the plugin root", () => {
  const dir = path.join(root, "plugins", "koalafix", "hooks");
  const script = fs.readFileSync(path.join(dir, "turn-check.sh"), "utf8");
  assert.ok(fs.existsSync(path.join(dir, "turn-check.awk")));
  assert.match(script, /awk -f "\$\{CLAUDE_PLUGIN_ROOT\}\/hooks\/turn-check\.awk"/);
  assert.doesNotMatch(script, /awk\s+'/, "no inline awk program: the directory's validator cannot follow one");
});

test("without the plugin root in its environment the script finds its awk program beside itself", { skip: !bash }, () => {
  const script = path.join(root, "plugins", "koalafix", "hooks", "turn-check.sh");
  const env = { ...process.env };
  delete env.CLAUDE_PLUGIN_ROOT;
  const id = `kfxt-noroot-${process.pid}`;
  const input = `{"session_id":"${id}","prompt":"remember this for the team: we deploy on Tuesdays"}`;
  const ran = spawnSync("bash", [script, "prompt"], { input, encoding: "utf8", env });
  spawnSync("bash", ["-c", `rm -f /tmp/koalafix-turn-${id}`]);
  assert.equal(ran.status, 0);
  assert.match(ran.stdout, /^KoalaFix: this message asks you to keep something for their team/);
});

test("the script prints nothing and exits 0 on input it cannot read", { skip: !bash }, () => {
  const script = path.join(root, "plugins", "koalafix", "hooks", "turn-check.sh");
  for (const mode of ["prompt", "tool"]) {
    for (const input of ["", "not json", '{"transcript_path":"/nope"}']) {
      const env = { ...process.env, CLAUDE_PLUGIN_ROOT: path.join(root, "plugins", "koalafix") };
      const ran = spawnSync("bash", [script, mode], { input, encoding: "utf8", env });
      assert.equal(ran.status, 0, `${mode} on ${JSON.stringify(input)}`);
      assert.equal(ran.stdout, "", `${mode} on ${JSON.stringify(input)}`);
    }
  }
});
