// SPDX-License-Identifier: LicenseRef-KoalaFix-Proprietary
// Copyright 2026 KoalaFix PTY LTD

// The MCP Registry entry (server.json) and the README shown beside it: this repository's own files pass, and each way
// the entry has gone or could go wrong is named. No network.   node --test tests/registry-entry.test.mjs
// (scripts/check.mjs runs it too)

import assert from "node:assert/strict";
import fs from "node:fs";
import path from "node:path";
import test from "node:test";
import { fileURLToPath } from "node:url";
import { DESCRIPTION_MAX, REGISTRY_NAME, REPOSITORY_URL, readmeProblems, registryEntryProblems } from "../scripts/registry-entry.mjs";

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "..");
const SERVER_URL = "https://mcp.koalafix.com/mcp";

/** A fit entry, with `changes` laid over it (undefined removes a key). */
function entry(changes = {}) {
  const made = {
    $schema: "https://static.modelcontextprotocol.io/schemas/2025-12-11/server.schema.json",
    name: REGISTRY_NAME,
    title: "KoalaFix",
    description: "One memory for every AI tool on your team.",
    version: "0.1.1",
    repository: { url: REPOSITORY_URL, source: "github" },
    remotes: [{ type: "streamable-http", url: SERVER_URL }],
    ...changes,
  };
  return JSON.parse(JSON.stringify(made));
}

test("this repository's server.json and README pass", () => {
  const servers = JSON.parse(fs.readFileSync(path.join(ROOT, "plugins", "koalafix", ".mcp.json"), "utf8")).mcpServers;
  const [serverUrl] = Object.values(servers).map((server) => server.url);
  assert.equal(serverUrl, SERVER_URL);
  assert.deepEqual(registryEntryProblems(JSON.parse(fs.readFileSync(path.join(ROOT, "server.json"), "utf8")), serverUrl), []);
  assert.deepEqual(readmeProblems(fs.readFileSync(path.join(ROOT, "README.md"), "utf8"), serverUrl), []);
});

test("a fit entry has no problems", () => {
  assert.deepEqual(registryEntryProblems(entry(), SERVER_URL), []);
});

test("an entry with no repository is refused, as GitHub refused 0.1.0", () => {
  const problems = registryEntryProblems(entry({ repository: undefined }), SERVER_URL);
  assert.equal(problems.length, 1);
  assert.match(problems[0], /repository must be/);
  assert.match(problems[0], /GitHub's MCP Registry/);
});

test("the repository must be this one, on github", () => {
  for (const repository of [
    { url: "https://github.com/KoalaFix/kalibrate", source: "github" },
    { url: REPOSITORY_URL },
    { url: REPOSITORY_URL, source: "gitlab" },
    { url: `${REPOSITORY_URL}.git`, source: "github" },
    REPOSITORY_URL,
    null,
  ]) {
    assert.match(registryEntryProblems(entry({ repository }), SERVER_URL).join("\n"), /repository must be/, JSON.stringify(repository));
  }
});

test("the version is a plain x.y.z, never a prerelease", () => {
  for (const version of ["0.1.0-1", "0.1", "v0.1.1", "01.1.1", "0.1.1+build", "", 1, undefined]) {
    assert.match(registryEntryProblems(entry({ version }), SERVER_URL).join("\n"), /version must be a plain x\.y\.z/, String(version));
  }
  assert.deepEqual(registryEntryProblems(entry({ version: "10.20.30" }), SERVER_URL), []);
});

test("the description fits the registry's limit", () => {
  assert.deepEqual(registryEntryProblems(entry({ description: "x".repeat(DESCRIPTION_MAX) }), SERVER_URL), []);
  for (const description of ["x".repeat(DESCRIPTION_MAX + 1), "  ", undefined]) {
    assert.match(registryEntryProblems(entry({ description }), SERVER_URL).join("\n"), /description must be 1 to 100 characters/);
  }
});

test("the name and the schema are the registry's", () => {
  assert.match(registryEntryProblems(entry({ name: "io.github.koalafix/koalafix" }), SERVER_URL).join("\n"), /name must be com\.koalafix\/koalafix/);
  assert.match(registryEntryProblems(entry({ $schema: "https://example.com/server.schema.json" }), SERVER_URL).join("\n"), /\$schema must be/);
  assert.match(registryEntryProblems(entry({ $schema: undefined }), SERVER_URL).join("\n"), /\$schema must be/);
});

test("the one remote is the koalafix plugin's server", () => {
  for (const remotes of [
    [],
    undefined,
    [{ type: "streamable-http", url: "https://example.com/mcp" }],
    [{ type: "sse", url: SERVER_URL }],
    [{ type: "streamable-http", url: SERVER_URL }, { type: "streamable-http", url: SERVER_URL }],
    [null],
  ]) {
    assert.match(registryEntryProblems(entry({ remotes }), SERVER_URL).join("\n"), /remotes must be exactly/, JSON.stringify(remotes));
  }
  assert.match(registryEntryProblems(entry(), undefined).join("\n"), /remotes must be exactly/);
});

test("something that is not an entry gets one problem", () => {
  for (const notAnEntry of [null, [], "server", 3]) {
    assert.deepEqual(registryEntryProblems(notAnEntry, SERVER_URL), ["server.json must hold one JSON object, the MCP Registry entry"]);
  }
});

test("every problem of a bad entry is named at once", () => {
  assert.equal(registryEntryProblems({}, SERVER_URL).length, 6);
});

test("the README must give the server's address", () => {
  assert.deepEqual(readmeProblems(`# KoalaFix\n\nConnect to ${SERVER_URL}.\n`, SERVER_URL), []);
  assert.match(readmeProblems("# KoalaFix\n\nA memory.\n", SERVER_URL).join("\n"), /never gives the server's address/);
  assert.match(readmeProblems(" \n", SERVER_URL).join("\n"), /README\.md is empty/);
  assert.match(readmeProblems("# KoalaFix\n", undefined).join("\n"), /never gives the server's address/);
});
