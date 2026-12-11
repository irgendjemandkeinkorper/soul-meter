# Companion DRAMGID attributes — DRAFT for owner approval (item 69)

**Status:** DRAFT, 2026-12-11. Owner item 69 was answered `draft it`: agents draft all seven
attributes per companion, keeping HP, attack and defence as shipped; the owner approves the
table. **Nothing is wired until the table is approved.**

**The gap.** `GameState._make_member()` gives the six recruits HP, attack and defence but no
attributes, so every one reads 0. Untrained skills show 0%, charge speed is the base 5 (a
created hero adds Reason), and to-hit and evasion use Alacrity 0.

## The rules the draft follows

- **The created-hero budget.** 22 points, floor 2, cap 5 (`DramgidSchema`). Each companion spends
  exactly 22, so no recruit out-builds a created hero.
- **Grit** comes from `docs/dramgid-numbers.md` §2 (the grit whose `12 + grit × 6` fits the
  shipped HP).
- **Muster** comes from §4 (the muster whose `muster × 2` fits the shipped attack).
- **HP, attack and defence stay as shipped.** The attributes feed only what reads them today:
  skills, charge speed, to-hit/evasion, fizzle, Consonance and Karma.
- The other five follow each companion's class and canon role. These are judgment calls; every
  one is yours to move.

## The table

| Companion | Class | Doc | Rea | Ala | Mus | Gri | Int | Dec | Total | Reading |
|---|---|---|---|---|---|---|---|---|---|---|
| Serai-Lun | Mirrorblade (Maiiam) | 3 | 3 | **4** | 4 | 3 | 3 | 2 | 22 | Duelist: accuracy and evasion first |
| Old Grumbrand | Lensbearer (Stuid) | 3 | 3 | 3 | 2 | 4 | **4** | 3 | 22 | Salvager-caster who holds a line |
| Wyneth Hallow-Tide | River-Mother (Haeren) | 3 | 2 | 3 | 2 | 4 | **4** | **4** | 22 | Healer: Consonance adds to her mending |
| Ressa Quickfingers | Locksmirk (Fickah) | 2 | **4** | **5** | 4 | 3 | 2 | 2 | 22 | Glass-cannon thief: fast and hard to hit |
| Korrath Ninefold | Ironbrand (Kero) | **4** | 3 | 3 | 3 | **5** | 2 | 2 | 22 | Wall: the most Grit, steady Doctrine |
| Maura Greyfen | Husk-bearer (Vhorr) | 3 | 3 | 3 | 3 | 4 | **4** | 2 | 22 | Husk-bearer: Breath-side caster |

Doc = Doctrine, Rea = Reason, Ala = Alacrity, Mus = Muster, Gri = Grit, Int = Intuition,
Dec = Decorum. Bold marks each companion's leaning.

## What changes in play once it is wired

- **Charge speed** (`5 + Reason`): companions go from 5 to 7–9. Ressa (9) acts most often, and
  Wyneth (7) least. A created hero with Reason 3 has 8.
- **To-hit and evasion** read Alacrity 3–5 instead of 0. Wyneth's Ghorr kit still takes −10 on
  Alacrity checks.
- **Skills:** untrained skills read their attribute-based base instead of 0%.
- **Fizzle** falls with Intuition (Grumbrand, Wyneth and Maura at 4).
- **Consonance** (item 51 (e)): only Wyneth (Decorum 4) gains +1 on spell damage and healing.
- **Breath:** `breath_max = 9 + Intuition × 3` would move the casters' pools. The draft keeps
  shipped Breath unless you say otherwise, the same as HP, attack and defence.

## To answer

`80: approve`, or move numbers in the table (any cell), or `80: Breath from Intuition too`.
