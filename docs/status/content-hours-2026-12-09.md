# Chapter 1 content hours: re-measured 2026-12-09

Measured on `origin/main` 34687deb (2026-12-06). The local checkout was `claude/ancestry-kits`, which is 40 commits behind, so every count comes from a `git archive` of `origin/main`.

## 1. Headline

- **Today (bottom-up):** critical path **0.9–3.6 h** (midpoint 2.2 h). Completionist **3.9–12.6 h** (midpoint 8.2 h, or 6.9 h without repeat fights). The old method applied to today's content gives **3–6 h**.
- **Old estimate:** 2–4 h. It comes from the 2026-10-16 ship-readiness assessment, and the 2026-10-30 roadmap reused it.
- **Target:** 8–12 h for a completionist (ratified, R8 `hold`). At least 6 h on the critical path (PROVISIONAL planning line).

The critical path falls short even with every assumption at its slow end. The completionist range spans the 8 h floor, so only a timed run can settle it.

## 2. Method and assumptions

**Old method, reproduced.** The assessment says "1,693 dialogue lines / 134 titles across one hub is an estimated 2–4 h" and gives no rate. Both counts reproduce exactly at d2d375f4 (`wc -l` and `~ ` titles over `dialogue/**/*.dialogue`). The implied rate is 4.3–8.5 s per raw line. Applied to today's 2,566 lines, 185 titles and 14,993 words, it gives 3.0–6.1, 2.8–5.5 and 3.1–6.2 h. It gives 2.7–6.1 h for the 2026-10-30 content, so the roadmap's 2–4 h was already out of date when written. The method cannot see fights, maps or field content, which is most of what has landed since.

**Bottom-up.** Each total is inventory × time per unit. The low total adds up every low; the high total adds up every high. Highs compound, so the high end is an outer bound, not a likely value.

| Unit | Low | High | Basis |
|---|---|---|---|
| Reading | 200 wpm | 200 wpm × 1.5 for choosing | 200 wpm: roadmap Phase 5 item 4 (PROVISIONAL). ×1.5: guess |
| Dialogue words seen, critical | 50% of main-quest files + 300 | 80% + 1,000 | Guess. Branches exclude each other |
| Dialogue words seen, completionist | 50% of 14,993 | 75% | Guess |
| Authored fight | 4 min | 12 min | Measured: set-pieces end by round 3–4 with a full party under KitAI (`docs/casting-economy.md` §c). Guessed: 1–2.5 min per round, since no round has been timed |
| Route ambush, fought / avoided | 3 / 0.5 min | 8 / 1 min | Prompt counts are each route's min–max (`canon/*/routes`). Avoid chance = best Wayfinding − route risk (`encounter_director.gd`). The share fought is a guess |
| Walking a settlement | Dom 10, others 5 | Dom 20, others 12 | Guess |
| Field map / interior / journey leg | 3 / 0.5 / 0.5 | 8 / 1.5 / 1.5 | Guess |
| Container / pocket / locked door / pickup | 0.3 / 0.5 / 0.5 / 0.2 | 0.8 / 1 / 1 / 0.5 | Guess |
| Side-quest legwork beyond dialogue (companion, stub) | 2 (1, 0.5) | 6 (3, 1.5) | Guess |
| Chargen and intro; menus, levelling, saves | 5; 5 crit / 15 comp | 15; 15 / 30 | Guess |

**Paths.**
- **Critical path:** chargen; the Lower Trial Hall (skipped, or 1–2 fights); Dom (Themka Gaath, the Four Arms, Coiljaw); Dom ↔ Dorthkor Road with the vanguard and the Bloodbellow; the ruling; the Deep Trial (Dom ↔ Wound Lip, the Empty Post); The Unanswered Roar in Dom. This follows `test/e2e/test_first_chapter_journey.gd` and the `ChapterOneProgress` stages. It has 3–5 authored fights and 4–10 ambush prompts.
- **Completionist:** the critical path plus the other four settlements, the Wilds, 28 interiors, every field opportunity, 14 side threads, 6 companion quests, 6 stubs, 9–11 authored fights, 4–20 ambush prompts and 0–4 ambient spawns.

| Hours by category | Critical | Completionist |
|---|---|---|
| Chargen and intro | 0.08–0.25 | 0.08–0.25 |
| Dialogue, journal and item text | 0.13–0.37 | 0.71–1.72 |
| Authored fights | 0.20–1.00 | 0.60–2.20 |
| Repeat fights (ambushes, ambient spawns) | 0.12–1.10 | 0.16–2.50 |
| Walking (maps, interiors, journey legs) | 0.25–0.67 | 1.07–2.75 |
| Field opportunities | in menus row | 0.37–0.87 |
| Side-quest legwork | 0 | 0.62–1.85 |
| Menus, levelling, saves | 0.08–0.25 | 0.25–0.50 |
| **Total** | **0.86–3.64** | **3.85–12.64** |

As a cross-check, the same model gives 38–149 min to the chapter-complete screen. That matches the protocol's 45–90 min session and owner item 48(a), which expects some testers to get there in under 45 min.

## 3. Inventory

| Item | 2026-10-16 (d2d375f4) | 2026-10-30 (c2804301) | Now (34687deb) |
|---|---|---|---|
| Dialogue files / lines / titles | 19 / 1,693 / 134 | 29 / 2,531 / 183 | 30 / 2,566 / 185 |
| Dialogue words (lines + choices) | 9,748 | 14,833 | 14,993 |
| Dialogue skill checks | 15 | 16 | 17 |
| Main quests (3 rulings each for Broken Muster and the Act One hook) | 3 | 3 | 3 |
| Side quests with 2 outcomes | 10 | 11 | 11 |
| Flag or fetch side threads | 3 | 3 | 3 |
| Companion quests (0 outcomes) | 6 | 6 | 6 |
| `stub_*` quests | 6 | 6 | 6 |
| Catalog encounters, production + test-only | 7 + 5 | 7 + 5 | 7 + 5 |
| Placed hostiles | 6 | 8 | 14 |
| Journey routes / spawn tables | 0 / 1 | 8 / 5 | 8 / 5 |
| Exterior maps (the Wilds is `test_room.tscn`) | 4 | 8 | 8 |
| Interiors + walk-in buildings | 21 | 25 | 23 + 5 |
| Containers (locked) | 12 (1) | 12 (1) | 38 (21) |
| Pockets / locked doors / pickups | 1 / 0 / 5 | 1 / 0 / 5 | 15 / 3 / 8 |
| Loot tables / items | 2 / 22 | 2 / 22 | 8 / 41 |

**Since 2026-10-30:** P1.2 field density (#589); the Lower Trial Hall rooms (#583: 125 words, two flag-gated warden pairs, 3 pickups, 2 locks); Kesselford walk-in buildings; the quest-system sprint (#672: journal, notices, tracking, no new quests). Dialogue grew 1%. The four new settlements and The Instrument Stake landed before the roadmap. Weftlumin (#499, 2026-10-16) is an editor, not player content. No session clock or critical-path estimator exists in code yet (Phase 5 item 4).

## 4. Where the gap is

The critical path needs **+2.4 to +5.1 h** to reach 6 h. The completionist path needs **0 to +4.2 h** to reach 8 h.

Phase 5 coverage, priced with the same unit times:

| Phase 5 item | Critical | Completionist |
|---|---|---|
| 1: ≥4 Kesselford + ≥4 Ashlaren side quests, priced like today's Dom quests (~340 words, 2–6 min legwork) | 0 | +0.4–1.1 h |
| 2: Hollowmere set-piece for The Unanswered Roar | +0.2–0.6 h | +0.1–0.4 h |
| Owner item 45(b): set-pieces last 4+ rounds | +0.05–0.13 h | +0.05–0.13 h |
| 3 (R11): stubs, all finished / all cut | 0 | +0.2–0.55 / −0.1–0.25 h |
| 5: bypass routes | ≤0 (a 1–3 min bypass replaces a 4–12 min fight) | ≤0 |
| **Total** | **+0.2–0.8 h** | **+0.3–2.1 h** |

After Phase 5, the critical path is 1.1–4.4 h. **1.6–4.9 h of the critical-path gap is not covered by any Phase 5 item.**

Content categories, ranked by the hours each could add:

1. **Main-quest critical path.** This is the largest shortfall. There are 3 main quests. Their 3 mandatory fights end by round 3–4. The Unanswered Roar is a conversation in Dom. Phase 5 item 2 and owner item 45(b) cover +0.2–0.8 h.
2. **Side quests outside Dom.** Kesselford, Ashlaren and Long Verge have no registered side quests, and Hollowmere has one. Phase 5 items 1 and 3 cover +0.3–1.7 h, for the completionist only.
3. **Encounter variety.** The 7 production encounters have not changed since 2026-10-16. Route ambushes draw from 3 of them (`loam-boar`, `bog-wight`, `dorthkor-vanguard`), so 0.2–2.5 h of the completionist total is repeat fights, which the PRD counts against density. Phase 5 item 2 adds one encounter.
4. **Dialogue.** Phase 5's 80–120 normalized blocks come to about 400–600 lines at the roadmap's five-lines-per-block fallback. That is roughly 0.2–0.4 h of reading, mostly inside items 1–3.
5. **Maps.** No map has been added since 2026-10-30, and no Phase 5 item adds one. A settlement as built today is worth about 0.2–0.4 h to a completionist.
6. **Field density.** P1.2 has already landed. It is worth 0.4–0.9 h to a completionist, and Phase 5 does not touch it.

## 5. Stubs and placeholders that inflate counts

- **Six `stub_*` quests:** `stub_compromised_message`, `stub_forbidden_ledge`, `stub_hidden_condition`, `stub_impossible_cadence`, `stub_incomplete_tally` and `stub_two_muster_rolls`. Each has one objective, no outcomes, no resolution flag and a `continuation_note`. Together they are 6 of 29 quest resources, 146 dialogue lines (5.7%), 12 titles and 953 words (6.4%). They are worth 0.1–0.25 h, or 0.17–0.34 h by the old line ratio.
- **Six companion quests:** 0 outcomes each, and the 2026-10-16 audit found 0 flag writes. They hold 1,049 words.
- **Five `phase2-*` encounters** run in the test harness only. Of the 12 catalog encounters, 7 appear in play.
- **Conditional reaction files** (band, fame, Zhavar rumours, 17 titles): one playthrough sees only part of them.
- `lower_trial_hall_rooms.dialogue` is marked PROVISIONAL, pending canon review.

## 6. Caveats

- **No timed playthrough exists.** The 2026-12-07 slice run (`claude/652-slice-run-fixes`, ce3da2b4, not on main) places the player beside each NPC, lets KitAI play party turns, and logs no wall-clock times. The #649 journey captures are autoplay too.
- **Fight minutes are the largest uncertainty.** No round has been timed, and KitAI round counts are a lower bound. Fights and repeats span 0.8–4.7 h for a completionist. The ambush avoid rate, which depends on party Wayfinding, is also unknown.
- **Not modelled:** defeats, retries, reloads, getting lost, first-time confusion. These push times up; practised players push them down.
- **A timed run** (the Phase 5 session clock, or Gate T-6 recordings) would replace every guess row. Gate T-6 sessions are capped at 45–90 min, so they time the Broken Muster slice, not the chapter.
