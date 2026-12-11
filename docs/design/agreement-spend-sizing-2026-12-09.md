# Agreement-path Soul: measured gap to R3 (#599, P2.6)

**Status:** measurement and options for the owner. No Soul numbers change here. The owner
sets the costs (roadmap item 5 and owner item 42); R3 sets the band.

**Instrument:** `test/unit/test_agreement_path_soul.gd`. It plays the path through the
resolvers that real play uses (`resolve_side_quest`, `resolve_companion_quest`, the three
rulings with their item-42 costs from PR #684) and reads the Gauge. Its cases pin today's
baseline. They will flip to assert the R3 band once a lever below is ruled.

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
