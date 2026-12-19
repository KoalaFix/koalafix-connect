// SPDX-License-Identifier: LicenseRef-KoalaFix-Proprietary
// Copyright 2026 KoalaFix PTY LTD

// What server.json, this repository's entry in the official MCP Registry, must keep saying. Directories that copy the
// official registry read the entry, not this repository: GitHub's MCP Registry takes the repository from it, and on
// 10 Nov 2026 it refused version 0.1.0 because the entry named none. It then shows that repository's README beside
// the server, so the README has to give the server's address. No network: this judges the files, not the live entry.
//   node --test tests/registry-entry.test.mjs (scripts/check.mjs runs it too)

export const REGISTRY_NAME = "com.koalafix/koalafix";
export const REPOSITORY_URL = "https://github.com/KoalaFix/koalafix-connect";
/** The registry's schema refuses a longer description. */
export const DESCRIPTION_MAX = 100;

const SCHEMA = /^https:\/\/static\.modelcontextprotocol\.io\/schemas\/\d{4}-\d{2}-\d{2}\/server\.schema\.json$/;
// A published version can never change, and the registry marks the latest by version order: a prerelease such as
// 0.1.0-1 sorts below 0.1.0 and would never be the latest entry, so every change takes the next plain x.y.z.
const PLAIN_VERSION = /^(0|[1-9]\d*)\.(0|[1-9]\d*)\.(0|[1-9]\d*)$/;

/**
 * What is wrong with the registry entry, one sentence each; empty when it is fit to publish.
 * @param {unknown} entry server.json, parsed
 * @param {string | undefined} serverUrl the one server the koalafix plugin names (plugins/koalafix/.mcp.json)
 * @returns {string[]}
 */
export function registryEntryProblems(entry, serverUrl) {
  if (entry === null || typeof entry !== "object" || Array.isArray(entry)) {
    return ["server.json must hold one JSON object, the MCP Registry entry"];
  }
  const problems = [];
  const { $schema, name, version, description, repository, remotes } = /** @type {Record<string, unknown>} */ (entry);
  if (typeof $schema !== "string" || !SCHEMA.test($schema)) {
    problems.push(`server.json: $schema must be a dated server.schema.json on static.modelcontextprotocol.io (it is ${JSON.stringify($schema)})`);
  }
  if (name !== REGISTRY_NAME) {
    problems.push(`server.json: name must be ${REGISTRY_NAME}, the name the registry holds for koalafix.com (it is ${JSON.stringify(name)})`);
  }
  if (typeof version !== "string" || !PLAIN_VERSION.test(version)) {
    problems.push(`server.json: version must be a plain x.y.z (it is ${JSON.stringify(version)}): the registry marks the latest by version order, and a prerelease sorts below the release it follows`);
  }
  if (typeof description !== "string" || description.trim() === "" || description.length > DESCRIPTION_MAX) {
    problems.push(`server.json: the description must be 1 to ${DESCRIPTION_MAX} characters, the registry's limit (it is ${typeof description === "string" ? description.length : "missing"})`);
  }
  const repo = repository !== null && typeof repository === "object" ? /** @type {Record<string, unknown>} */ (repository) : {};
  if (repo.url !== REPOSITORY_URL || repo.source !== "github") {
    problems.push(`server.json: repository must be { "url": "${REPOSITORY_URL}", "source": "github" } (it is ${JSON.stringify(repository)}): GitHub's MCP Registry reads the repository from this entry and refuses a server that names none`);
  }
  const listed = Array.isArray(remotes) ? remotes : [];
  const [remote] = listed;
  if (serverUrl === undefined || listed.length !== 1 || remote === null || typeof remote !== "object" || remote.type !== "streamable-http" || remote.url !== serverUrl) {
    problems.push(`server.json: remotes must be exactly the koalafix plugin's server, { "type": "streamable-http", "url": ${JSON.stringify(serverUrl)} } (it is ${JSON.stringify(remotes)})`);
  }
  return problems;
}

/**
 * What is wrong with the README a directory shows beside the server; empty when it will do.
 * @param {string} readme README.md at the repository root
 * @param {string | undefined} serverUrl the address the registry entry names
 * @returns {string[]}
 */
export function readmeProblems(readme, serverUrl) {
  if (readme.trim() === "") {
    return ["README.md is empty: GitHub's MCP Registry shows it beside the server, so it must say what the server does and how to connect"];
  }
  if (serverUrl === undefined || !readme.includes(serverUrl)) {
    return [`README.md never gives the server's address, ${JSON.stringify(serverUrl)}: GitHub's MCP Registry shows the README beside the server, so it must say how to connect`];
  }
  return [];
}
