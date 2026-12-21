# Session Intent — State of the game, three parallel workstreams, owner proposals (2026-12-19)

## Job statement

Evaluate where Soul Meter stands on `origin/main` (bd62b6e4, 2026-12-15) with fresh eyes. Pick the
three areas that most need attention and can run side by side without editing the same files.
File them as GitHub epics with child issues. Add a fourth, process epic the owner asked for: a
better way to surface what waits on the owner, written as short proposals (three options, each a
short paragraph with its pro and con, never a page).

## Intent answers (2026-12-19)

| Question | Answer |
|---|---|
| Goal | Review/improve existing |
| Clarity / knowledge | Fresh eyes: no hunches, evaluate from scratch |
| Success | GitHub epics + issues; parallel-safe workstreams; clear understanding; playable milestone |
| Constraints | High stakes; plus the owner's note: build a proposal system for blockers and decisions (about 3 options, high-level pros and cons, each a short paragraph) |

## Success criteria

1. **Assessment.** A short state-of-the-game read, each claim backed by an issue, PR, doc or
   measurement on `origin/main`.
2. **Three areas.** Each has a reason it needs attention now, a done-when line, a file lane that
   does not overlap the others, and its owner gates named.
3. **Epics and issues.** One epic per area plus the process epic. Existing issues are linked as
   children, not duplicated. New issues follow the repo's shape: objective, scope, deliverables,
   binary acceptance checks, do-not-decide line, dependencies.
4. **Playable milestone.** The areas aim at two milestones: Gate T-6 sessions with outside
   testers, then a Chapter 1 critical path measured at 6 h or more.
5. **Owner proposals.** Every owner decision this plan raises is written in the new format:
   three options, one short paragraph each, recommendation marked.

## Boundaries

- Do not reopen ratified rulings or invent canon. The Act I beats follow the plan's §5 limits.
- Owner-only: merging, closing issues or PRs, changing labels or assignees, recruiting testers.
- Labels: existing ones only. Project roles (2026-11-01): implementation and design go to
  Claude; Codex does art and assets only. No worker label on code issues.
- `docs/owner-decisions.md` stays the single list until the owner picks a surfacing channel;
  no item is resolved silently.
- High stakes: the owner confirms the areas before anything is filed.

## Context

- Local checkout `claude/audit-world` is 47 commits behind `origin/main`; all reads use
  `origin/main`.
- CI and the nightly Weftlumin replay are green through 2026-12-19.
- Provider check 2026-12-19: Codex, Gemini, Copilot, Qwen and Ollama available; Antigravity,
  OpenCode and Perplexity missing. The plugin's banner script tests the literal string
  `evaluate` rather than `$1`, so it reports every CLI missing; values above come from the
  corrected check.
