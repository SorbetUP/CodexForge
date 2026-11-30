---
name: codexforge-computer-use
description: Use when a task requires interacting with a local graphical application. Execute Open Computer Use through its CLI/JavaScript interface, without exposing a computer-use MCP server to the model.
---

<!-- Managed by CodexForge -->
# Computer Use

Use `"$HOME/.local/bin/codexforge-ocu"` (a local Open Computer Use launcher).
Run `"$HOME/.local/bin/codexforge-ocu" capabilities --json` first if unsure of platform support.
Use `js --file automation.mjs` to batch related actions, `call list_apps` to discover apps,
or `call --calls-file actions.json` for a native sequence. For interactive state use `repl`
only if the terminal supports a persistent session. Do not start a server or register MCP.

JavaScript example (one process; inspect state before acting):
```js
var app = await cua.getApp("TextEdit", { initialState: false });
await app.getAXState({ includeScreenshot: false });
```

Prefer fresh accessibility observations and semantic actions. Only request screenshots
when useful. Do not reuse stale element indexes. Batch deterministic operations, check
postconditions, print only relevant results, and stop on unexpected UI state. Do not
inspect unrelated private apps or approve, send, purchase, delete or upload without
appropriate user authorization. Never bypass the runtime sandbox or GUI permission prompts.

For full upstream syntax see https://github.com/ifuryst/open-computer-use/blob/v1.1.6/skills/open-computer-use/references/usage.md .
