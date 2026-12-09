// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 KoalaFix PTY LTD and the Kalibrate contributors

// Credential shapes the hooks take out of text before it leaves the machine (the prompt hook's recall question, a
// lease label). Plain ESM with no dependencies, like every hook. The list follows the server's write guard
// (packages/core/src/guard/rules.ts) and the source sanitiser, which the hooks cannot import (KFIX-1135).

/**
 * Bare provider keys: OpenAI-style, GitHub, AWS access key ids, Slack, Google API keys and JWTs; Stripe secret,
 * restricted and webhook keys; npm, GitLab, sb_secret_ and sbp_, Linear, Atlassian, Cloudflare and Notion tokens; Slack app
 * tokens; an Azure app's client secret; an Azure storage account key (88 base64 characters ending `==`). Every run is
 * bounded or a single character class, so a long prompt is read in one pass.
 */
export const KEY_SHAPES = new RegExp(
  [
    String.raw`\b(?:sk-[A-Za-z0-9_-]{20,}`,
    String.raw`gh[pousr]_[A-Za-z0-9]{30,}`,
    String.raw`github_pat_[A-Za-z0-9_]{30,}`,
    String.raw`AKIA[0-9A-Z]{16}`,
    String.raw`xox[abposr]-[A-Za-z0-9-]{10,}`,
    String.raw`xapp-[A-Za-z0-9-]{20,}`,
    String.raw`AIza[0-9A-Za-z_-]{35}`,
    String.raw`[sr]k_(?:live|test)_[A-Za-z0-9]{10,}`,
    String.raw`whsec_[A-Za-z0-9+/=]{16,}`,
    String.raw`npm_[A-Za-z0-9]{30,}`,
    String.raw`glpat-[A-Za-z0-9_-]{20,}`,
    String.raw`sb_secret_[A-Za-z0-9_-]{16,}`,
    String.raw`sbp_[A-Za-z0-9]{20,}`,
    String.raw`lin_api_[A-Za-z0-9]{16,}`,
    String.raw`ATATT[A-Za-z0-9_=-]{20,}`,
    String.raw`cfat_[A-Za-z0-9_-]{20,}`,
    String.raw`ntn_[A-Za-z0-9]{40,}`,
    String.raw`[A-Za-z0-9_~.-]{3}\dQ~[A-Za-z0-9_~.-]{31,34})`,
    // A JWT starts only where no token character comes before it, so a run of `-eyJ...` is not rescanned from each `eyJ`.
    String.raw`(?<![A-Za-z0-9_-])eyJ[A-Za-z0-9_-]{10,}\.[A-Za-z0-9_-]{10,}\.[A-Za-z0-9_-]{10,}`,
    // Not after `-`, so a lockfile's `sha512-...==` integrity hash is not read as a storage key.
    String.raw`(?<![A-Za-z0-9+/-])[A-Za-z0-9+/]{86}==`,
  ].join("|"),
  "g",
);

/**
 * A labelled secret: `api_key=`, `AccountKey=`, `SharedAccessKey=`, `client_secret": "`, `password:`, a SAS `&sig=`,
 * and any `key` right after `_`, `-` or `;` (`AZURE_OPENAI_KEY=`, `Ocp-Apim-Subscription-Key:`, `;Key=`), then the
 * value. The label must not follow a letter (`monkey:` is not `key:`), but may follow `_`, so `AZURE_OPENAI_API_KEY=`
 * counts. Only the value is taken out, and only when it looks real (see `realLooking`).
 */
const LABELLED =
  /(?<![A-Za-z])((?:api[_-]?key|access[_-]?key|secret[_-]?key|private[_-]?key|account[_-]?key|shared[_-]?access[_-]?key|client[_-]?secret|auth[_-]?token|access[_-]?token|secret|token|(?<=[_;-])key|passw(?:or)?d|credentials?|(?<=[?&])sig)["']?[ \t]*[=:][ \t]*["']?)([^\s"'<>,;&]{8,})/gi;

/** A database or mail URL's password, at most 200 characters, so a long run without `@` is read in one pass; the user stays. */
const URL_PASSWORD = /\b((?:postgres(?:ql)?|mysql|mongodb(?:\+srv)?|redis|amqps?|smtps?):\/\/[^\s:@/]{1,100}:)[^\s@]{6,200}@/gi;

const PLACEHOLDER = /^(?:[<$%{*[]|\.{3}|x{3,}$|your|change|placeholder|redacted|example|secret$|none$|null$|undefined$|todo|tbd)/i;

/** A value that reads as a real secret, the write guard's test: not a placeholder, letters with digits, or letters with symbols at 16 or more. */
function realLooking(value) {
  if (PLACEHOLDER.test(value)) {
    return false;
  }
  const letters = /[A-Za-z]/.test(value);
  const digits = /\d/.test(value);
  const symbols = /[!@#$%^&*+/=_~.-]/.test(value);
  return (letters && digits) || (letters && symbols && value.length >= 16);
}

/** `text` with every bare key, URL password and real-looking labelled value replaced by `mark`, labels and users kept. */
export function unkey(text, mark = "<redacted>") {
  return String(text)
    .replace(KEY_SHAPES, mark)
    .replace(URL_PASSWORD, (_whole, user) => `${user}${mark}@`)
    .replace(LABELLED, (whole, label, value) => (realLooking(value) ? `${label}${mark}` : whole));
}
