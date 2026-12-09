# Agreement-path Soul: measured gap to R3 (#599, P2.6)

**Status:** ruled. The owner chose **A+D** (owner item 75, 2026-12-09); §5 records the build and
what it measured. §1–§4 are the measurement the ruling was made from.

**Instrument:** `test/unit/test_agreement_path_soul.gd`. It plays the path through the
resolvers that real play uses (`resolve_side_quest`, `resolve_companion_quest`, the three
rulings with their item-42 costs from PR #684) and reads the Gauge. Its cases first pinned the
baseline; since the ruling they assert the R3 band (§5).

## 1. Where the all-Agreement path ends today

R3: the path starts at 50 and ends at 40–50.

| Path | Income | Rulings | End (measured) |
|---|---|---|---|
| Critical path: two companions (the tavern's party size), five side-quest Agreements, then the rulings | +56 | −20 | **80**. The Gauge hits 100 on the way and loses 6. |
| Same acts, rulings first | +56 | −20 | **86** |
| Completionist: all six companion quests, possible because the tavern can be revisited | +88 | −20 | **100**, in any order |

Income comes from two sources:

- **Side quests:** five acts of Agreement × 8. These are Living Tag, Unclaimed Bed, Cold Bowl, Rainbound Register and the Hollowmere stake (owner item 42 (5)).
- **Companion quests:** +8 each, resolved either way (#519), up to six.

The roadmap's estimate of "about 96" assumed 12 acts. The real range is 56–88.

## 2. What counts as unavoidable spend today

| Spend | Today | Unavoidable? |
|---|---|---|
| Main-quest rulings (item 42 (2), PR #684) | −8, −6, −6 | Yes: every option pays |
| Set-piece overreach (`docs/casting-economy.md` §(b)) | About 0 for a player who manages Breath | No |
| Battle Soul costs (Paradox 3, Sequenced Verdict 1, Jam the Gears 1, class commands) | Player's choice | No |
| Iris's Loam memory −6 and root sprigs −8 | Player's choice | No |
| Paradox / Definition routes (item 42, −4 to −10 each) | Player's choice; the "temptation" | No, by design |

**Gap:** to end at 40–50, the critical path needs **36–46 more** unavoidable spend on top of the
rulings' 20. The completionist needs **68–78**, and stays under 100 only if the spends fall
between the acts.

## 3. The spread

The two paths differ by **32**, which is the four extra companion quests. No single amount of
spend puts both in 40–50. Either the band applies only to the critical path, or the
companion acts are bounded.

## 4. Levers (owner's choice; none is built)

| Lever | Critical path ends | Completionist ends | New system? |
|---|---|---|---|
| **A. Scale the ruling costs ×3: −24 / −18 / −18** | 46 | 78, or 40 if every act comes before the rulings | No: one table, and the chips already read it |
| B. Authored set-piece tolls (each set-piece costs Soul once, like a ruling) | Tunable | Tunable | Yes, small: the pay-once pattern from PR #684 |
| C. Re-rule R3 for Chapter 1 (Agreement path ends 75–85; later chapters drain) | 80–86 as is | 100 | No |
| D. Companion acts of Agreement count for at most two companions a chapter | Unchanged | Same as the critical path | Yes: amends #519 |

**What each lever costs the player:**

- **A** makes skipping Agreement fatal. A player who rushes the main quest with no side quests pays −60 from 50 and ends **Hollow at the Deep Trial**. The 2026-11-08 routes note (§4) foresaw this, and item 42 (4) accepted Hollow as the price of full tree play. This lever extends that price to a rusher.
- **B** depends on how many set-pieces Chapter 1 has. Today there is one: the Bloodbellow. Phase 5 adds the Hollowmere set-piece. So B needs about −18 to −23 per set-piece.
- **C** keeps everything as is and pushes the drain into later chapters.
- **D** is the only lever that closes the spread. It pairs with A, B or C.

**Recommendation:** A plus D.

- A reaches R3 with no new system.
- D makes one band true for every Agreement player.
- Both stay PROVISIONAL until Gate T-6's playtest. Testers' Soul logs are now exported with every session (PR #683).

## 5. Ruled: A+D (owner item 75, 2026-12-09)

Built in one change, both PROVISIONAL until Gate T-6:

- **A.** `QuestRegistry.RULING_SOUL_COSTS` is now 24 / 18 / 18 (the Broken Muster, the Unanswered
  Roar, the Deep Trial). The chip on each ruling option reads the same table, so it shows
  "SOUL −24" or "SOUL −18".
- **D.** `resolve_companion_quest` credits `COMPANION_AGREEMENT_SOUL` for the first
  `COMPANION_AGREEMENT_SOUL_LIMIT` (2) companions only. The count is a save flag,
  `soul_companion_agreements_credited`. A third companion quest still resolves and pays its
  Renown; its reward summary has no Soul line.

What `test_agreement_path_soul.gd` now measures, from 50:

| Path | Ends |
|---|---|
| Every Agreement, two companions, then the three rulings (cap loses 6) | 40 |
| Chapter order: Muster, Dom's Agreements and two companions, Roar, Deep Trial | 46 |
| Completionist, all six companions, chapter order (only two credit) | 46 |
| No Agreement at all: Muster, Roar, Deep Trial | 0, husked at the Deep Trial |

The last row is the consequence the owner accepted with A.

**Seen in the T-6 slice run (2026-12-09).** The scripted protocol run reaches the Broken Muster
having resolved one act of Agreement (+8) and fought with Soul-costing casts (−39: Noonday
Revelation, Witness Light twice, Paradox Strike). The −24 ruling takes it from 19 to 0, so the
chapter ends husked. Under the 12-06 cost (−8) the same run ended at 11. A protocol tester who
resolves one side thread and casts freely will often end Chapter One husked. That is R3's
"Paradox play ends ≤30" taken to its floor, and it is owner item 78.

