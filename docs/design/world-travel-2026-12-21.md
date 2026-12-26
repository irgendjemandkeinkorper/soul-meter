# World and travel: soft deadlines, road rest, four road oddities (2026-12-21)

**Status:** RULED in shape (owner, 2026-12-21, in session, multiple choice; every answer was the
recommendation). Numbers are PROVISIONAL; new player-facing strings are DRAFT for owner review.
**Why:** the owner wants the road to feel like an old wasteland CRPG's: time that costs you,
danger on most trips, rest that is never fully safe, and strange things you remember.

## 1. Rulings

| Question | Answer |
|---|---|
| Time pressure | **Soft deadlines**: a few quests get worse if the player dawdles. Nothing fails the game. |
| Road danger | **About one leg in two** offers a fight or event, before the Wayfinding check to slip past (the #607 check). |
| Rare oddities | **All four drafts kept**: the driverless cart, the tally post, the ford voice, the kneeling column. |
| Road rest | **Heal, but risk an ambush.** Rest restores HP and Breath and passes hours, and it can be interrupted by a fight. Injuries still need a healer or Field Mender. |

## 2. What exists today

- Days pass and vendors restock daily (`GameState.restock_vendors`, owner item 61).
- Injuries persist until treated (`PartyMember.injuries`).
- A leg's fights come from `EncounterDirector.build_schedule`: `randi_range(min_encounters,
  max_encounters)` per route. Six of eight routes are 0–1, which is already one leg in two;
  Dom–Dorthkor Road (1–2) and Dom–Wound Lip (1–3) are deliberately worse.
- The Wayfinding avoidance check exists (`EncounterDirector.avoidance_chance`).

## 3. Changes

### 3.1 Road danger
No data change: the 0–1 routes already meet the ruling. New routes default to 0–1 unless their
design says otherwise. An oddity (§3.4) takes a slot like a fight does.

### 3.2 Soft deadlines
- A quest may declare `soft_deadline_days` and a `lapsed` outcome: what is worse if the day passes
  (a person gone, a price higher, a fight already lost). The quest stays completable or closes
  with the worse outcome; it never fails the chapter.
- The journal shows **no countdown**. It shows a DRAFT line that something is waiting ("The
  recruit will not wait long."), so pressure is felt, not timed.
- **Candidates (owner confirms each before it is built):** Act I N2 the recruit (walks into the
  dark, the ruled failure), and any quest whose text already says someone is waiting. No deadline
  is added to the main Roar path.

### 3.3 Road rest
- A **REST** action on the region map while on a road leg, and in the journey panel between
  steps. Options: rest **8 hours** or **until dawn**.
- Rest restores HP and Breath to full, passes the time on the clock, and does **not** treat
  injuries.
- **Ambush risk:** the leg's encounter table rolls once per rest at half the leg's encounter
  chance (PROVISIONAL), and the party's Wayfinding avoidance still applies. An interrupted rest
  restores nothing.
- No rest in combat, in a dungeon or set-piece map, or with a hostile in sight. Towns keep their
  inns (safe rest).

### 3.4 Four rare oddities (DRAFT scenes)
Each is a short scene on a road leg, at most once per playthrough, with a 1-in-10 weight among
that leg's slot draws (PROVISIONAL). Every line is DRAFT and terse.

| Oddity | Where | Scene | Choice |
|---|---|---|---|
| The driverless cart | any road | Oxen still harnessed, still warm. Cargo untouched. | Take the cargo (a few useful items; a later road event may remember it) or leave it. |
| The tally post | any road | A post with notches cut fresh each day by no one you see. | Add a notch, cut it down, or walk on. |
| The ford voice | Kesselford routes | Someone under the water calls the leader's name, correctly. | Answer (a Sounding check; a cost or a sign either way) or walk on. |
| The kneeling column | Dorthkor Road, Wound Lip | A file of empty armour knelt in a ditch, all facing one way. One has a name scratched inside. | Read the name (Recall check) or leave them. |

**Lore check before the build:** the ford voice touches what is under water and what the dead
know; the kneeling column touches cleaned armour (the Jawbrace, and the N2 failure where cleaned
armour is found next morning). The builder checks the vault (`../dramgid-vault/index.json`,
`canon/open-questions.md`) and writes no answer to an open question. A conflict goes to the owner
inbox. A scene never explains what the oddity *is*.

## 4. Engineering notes

- Soft deadlines read the existing day clock; `soft_deadline_days` and the lapsed outcome are quest
  data with defaults, so old saves load unchanged. A lapsed outcome writes Reputation or Soul only
  through the public write methods.
- Rest uses `EncounterDirector` for the interrupt roll and `GameFlow` for any battle; the result
  is saved like any journey state.
- Oddities are encounter-catalog entries of an event kind, so they reuse the schedule, the
  avoidance check and the save path. Their "once per playthrough" flag is saved.

## 5. Not decided here

Which quests get a soft deadline (owner confirms each), oddity art, and whether night travel
changes encounter tables.
