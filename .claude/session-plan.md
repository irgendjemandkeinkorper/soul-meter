# Session Plan — State of the game: three workstreams + owner proposals

**Created:** 2026-12-19
**Intent Contract:** See `.claude/session-intent.md`
**Read on:** `origin/main` bd62b6e4 (2026-12-15)

## What you'll end up with

1. A short state-of-the-game assessment (below, and in a GitHub tracking issue).
2. Four GitHub epics, three game areas plus one process epic, with existing issues linked as
   children and 10 new child issues.
3. A proposal format for owner decisions: three options, one short paragraph each.

## State of the game (2026-12-19)

| Area | State | Evidence |
|---|---|---|
| Engineering health | Good. CI green, nightly replay green, about 3,000 test cases | `gh run list`; #617 progress (334 suites, 2,990 cases) |
| Outside validation | None yet. Gate T-6 booking on hold since 2026-11-20 | owner item 13; #93 |
| Slice build | #652's five gap PRs all merged by 2026-12-11; building the kit from main and checking its manifest is unconfirmed | #653–#656, #659, #660, #695, #697, #698 merged |
| Chapter 1 length | Critical path 0.9–3.6 h (midpoint 2.2 h) against a 6 h line; never timed | `docs/status/content-hours-2026-12-09.md` |
| Soul (title mechanic) | Phase 2 due 2026-12-02; 6 of 9 open, chained, the head waits on owner item 42 | milestone 32; #594–#601; #691 conflicts with main |
| Enemies | Phase 3 due 2026-12-22; 11 open; PR chain #703 → #704 → #705 waits, #703 conflicts with main | milestone 33 |
| Owner queue | 27 open items, about 2,500 words of decision text; longest item 455 words | `docs/owner-decisions.md` §1–§3 |
| Tracker hygiene | #617 tracks a window that ended 2026-11-22; Phase 3 issues carry `delegated-to-codex` against the 2026-11-01 role ruling | issue list |

**Read:** the code is healthy and the systems are deep. The project is limited by three things:
no outside player has played it, Chapter 1 is about a third of its length target, and owner
attention, the narrowest pipe, goes to long decision text.

## The areas

### A. Gate T-6: put the slice in testers' hands (critical path)

- **Why now:** the only human-gated ship criterion. Every week without testers means content
  and systems built on untested comprehension.
- **Done when:** a Windows kit built from main passes its manifest check (`valid_for_gate_t=yes`),
  a rehearsal by player input finds no blocker, and the owner can send the recruitment message.
- **Children:** #652 (kit close-out), **A1 new** (rehearsal), #93 (sessions, owner), #175
  (FR-904 hardware run, owner; runbook `docs/fr-904-runbook.md`).
- **Lane:** `scripts/build_playtest.sh`, export presets, `docs/playtest-*`, the slice harness;
  fixes only on the slice path (Trial Hall → Broken Muster → Dom's Ruling).
- **Owner gates:** item 13 (recruit), item 14 (FR-904 run).

### B. Chapter 1 critical path: from ~2 h to 6 h

- **Why now:** the largest product gap. Phase 5 as planned adds only 0.2–0.8 h. The Act I
  extension plan (#692, merged) adds four beats on existing maps, +1.0–4.0 h.
- **Done when:** the session clock measures one full internal run at 6 h or more, or the owner
  rules on the shortfall.
- **Children (build order from the plan):** B1 session clock → B2 N4 The Measure carried out
  (Hollowmere set-piece 3, recap moves to the Roar's end) → B3 N2 The Wound-Watch → B4 N3 The
  Petition → B5 N1 The Column. #106 is the acceptance gate.
- **Lane:** new main-quest resources and dialogue for N1–N4, `ChapterOneProgress` stages between
  `COMPLETE` and `DEEP_TRIAL_OFFER`, placements on the Long Verge, Kesselford, Hollowmere and Dom
  interiors, `test_first_chapter_journey.gd`.
- **Owner gates:** item 79 (six yes/no, 15 min); prose review of 53–70 blocks, the largest owner
  load in this plan.

### C. Soul: make the meter mean it (Phase 2 close-out)

- **Why now:** the game is named for it, the phase is 17 days late, and it is a chain: one
  owner review unblocks four issues.
- **Done when:** every Soul band is reachable in play, and rendered runs show what each band
  changes: world read-back, recovery price, Hollow negatives, the way back.
- **Children:** #594 → #596 → #598 → #600 → #601; #599 (via #691, rebase first); **C1 new**
  (acceptance run per band).
- **Lane:** Soul ledger and band systems, the Soul Gauge, existing side-quest dialogue
  (Paradox/Definition routes), witness lines, reaction files.
- **Owner gates:** item 42 (routes, 30–45 min, start with #3 Fifth Echo), item 54 (wake and
  witness prose, 15 min), item 73 b (the Gauge word at 50%, 1 min).

### D. Owner decisions as short proposals (process; enables A–C)

- **Format:** each decision has a title, one line on what it blocks plus your minutes, and three
  options. Each option is one paragraph of 60 words or fewer: what happens, its main pro, its
  main con. One option is marked recommended. You answer with `N: B`. Detail lives in a linked
  packet, never in the item.
- **Children:** D1 template plus AGENTS.md rule; D2 lint plus CI check; D3 convert the 27 open
  items and add a "blocked right now" table; D4 surfacing channel, filed once you pick it.

### In flight, not a new epic

Phase 3 Enemies continues on milestone 33. Agent step: rebase #703 on main so the chain
#703 → #704 → #705 can merge. Your step: merge the chain.

## Parallel-safety rules

1. Each epic edits only its lane. Shared hot files: `test_first_chapter_journey.gd` (B owns it,
   A reads it) and `ChapterOneProgress` (B owns it).
2. **T-6 build freeze:** once A1 passes, tag the kit commit. B's recap move changes where
   the chapter ends; it merges only after that tag. Later T-6 fixes are cut from the tag.
3. B1 (session clock) may ship in the T-6 kit if item 79 (6) is answered first; it then times
   every tester session.
4. C writes Soul reactions into reaction files, not into B's new beat dialogue.
5. Phase 3 (combat controller, planner, CT strip) stays with its own lane; C coordinates with
   #612 (surrender writes an Agreement outcome).

## Phase weights

- **Discover: 35%** — done this session: tracker, PRs, CI, content-hours, Act I plan, owner list.
- **Define: 25%** — the three areas, lanes, owner gates, and the proposal format.
- **Develop: 15%** — file the tracker, 4 epics and 10 children; link existing issues as
  sub-issues.
- **Deliver: 25%** — check every issue against the repo's issue shape; confirm no ratified ruling
  is reopened and no canon is invented; optional debate gate.

Formula (Review goal, fresh eyes, high stakes): 55/40/25/40, normalized to 34/25/16/25.

### 🐙 Debate checkpoint (High stakes)

- 🔸 **Before filing:** "Are these the right three areas, and is Soul the right third over
  Enemies?" 1-round adversarial, if you choose it.

## Execution commands

```bash
/octo:embrace "Soul Meter: file and start the three workstreams (Gate T-6 slice, Chapter 1 to 6 h, Soul Phase 2) plus the owner-proposal format epic"
```

## Provider availability (measured 2026-12-19)

🔴 Codex CLI: Available ✓
🟡 Gemini CLI: Available ✓
🧭 Antigravity CLI: Not installed ✗
🟤 OpenCode: Not installed ✗
🟢 Copilot CLI: Available ✓
🟠 Qwen CLI: Available ✓
⚫ Ollama: Available ✓
🔵 Claude: Available ✓
🟣 Perplexity: Not configured ✗

The plugin's banner script tests the literal string `evaluate` instead of `$1`; these values
come from the corrected check.

## Time estimate

| Epic | Agent time | Your time |
|---|---|---|
| A | 1–2 sessions, plus fixes the rehearsal finds | recruiting: hours, spread out; FR-904 run: 30 min |
| B | 8–12 sessions (plan §7) | item 79: 15 min; prose review: about 2–3 h over the weeks |
| C | about 4–5 sessions | items 42, 54, 73 b: about 1 h |
| D | 1 session for D1–D3 | pick a channel: 1 min |

## Filed 2026-12-19

Areas confirmed; surfacing channel ruled "A now, C later" (adds D4, the digest).

| Issue | What |
|---|---|
| #706 | Tracker: assessment, parallel-safety rules, housekeeping H1–H3 |
| #707 | Epic A, Gate T-6 (children #711, #652, #93, #175) |
| #708 | Epic B, Chapter 1 to 6 h (children #712–#716, #106) |
| #709 | Epic C, Soul Phase 2 (children #594, #596, #598–#601, #717) |
| #710 | Epic D, owner proposals (children #718–#721) |

All children are linked as GitHub sub-issues.

## Next steps

1. Owner: answer item 79 (unblocks Epic B) and H1–H3 in #706.
2. Agent: D1–D3 first (#718 → #719 → #720, one session), then #711 and the Soul chain in parallel.
3. Agent: rebase #703 so the Phase 3 chain can merge.
