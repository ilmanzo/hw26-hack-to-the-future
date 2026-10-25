---
name: feedback-keep-docs-in-sync
description: "Docs split: status only in plan.md, history in DIARY.md, AGENTS.md bare minimum, no handoff files; \"save plan and memory\" is a command"
metadata:
  node_type: memory
  type: feedback
  originSessionId: 1b5b91a4-ef9a-4fbf-8e65-3a189a75f91f
  modified: 2026-10-25T00:00:00.000Z
---

Record decisions and techniques in the repo docs in the same turn, but each fact lives in ONE place: `plan.md` (design, decisions, **the only status**, open questions, roadmap), `DIARY.md` (compact dated history and the tools table; no repeated stories), `AGENTS.md` (bare minimum: build, test, gotchas, art-dependent numbers). The user said "save plan and memory" at the end of sessions.

**Why:** the project is a hack-week effort worked in short bursts, and the user wants history and reasons preserved, but without the same status written in four places (handoff.md, AGENTS.md, memory and plan.md had drifted). 2026-10-25: user told me to delete `handoff.md`, keep status only in `plan.md`, and keep `AGENTS.md` to the bare minimum; the DIARY was compacted.
**How to apply:** after any change to behaviour, tooling or design, update `plan.md` (and a short `DIARY.md` entry); do not write handoff or status files elsewhere; do not grow `AGENTS.md` with status or module tables; keep unverified claims labelled as such. "Save plan" = `plan.md` current on disk; "memory" = this directory. Do not commit unless asked. See [[project-nes-game-state]].
