---
name: proof-ship
description: "Renamed: this is now /proof-release. Typing /proof-ship still works for one release: it says so, then runs /proof-release"
model: haiku
disable-model-invocation: true
---

# Ship (renamed)

`/proof-ship` is now `/proof-release`. This alias exists for one release and will be
removed in a later one. It starts only when the user types it; never start it yourself.

Tell the user, once and in one line: "`/proof-ship` is now `/proof-release` and will be
removed in a later release. Running it now." Then read
`${CLAUDE_PLUGIN_ROOT}/skills/proof-release/SKILL.md` and follow it with the same
arguments. Where it says to run `/proof-release` again, say `/proof-release`.
