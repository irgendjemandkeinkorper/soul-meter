# Gate T-2 positional-depth evidence

Status: **FAIL — escalate; do not activate grid content production.**

## Pre-registered comparison

- Encounter: existing catalog entry `phase2-demon`
- Seed: `1692002`
- Party: identical two-member probe party in both arms
- Positional arm: shared policy scores reachable elevation, facing, and rear access
- Naive arm: the same policy with those positional score terms ablated
- Enemy AI: the same production grid-aware height/facing policy in both arms
- Pass threshold: positional victory **and** naive defeat; no fallback threshold

## Results

| Arm | Outcome | Party HP | Survivors | Moves | Highest elevation | Rear attacks |
|---|---:|---:|---:|---:|---:|---:|
| Positional | Victory | 46 | 2 | 10 | 2 | 0 |
| Naive | Victory | 42 | 2 | 4 | 0 | 0 |

The positional arm preserved four more HP, but the naive arm also won with both party members
alive. This does not meet the frozen victory/defeat threshold and is not a materially worse
outcome. The grid therefore did not demonstrate the required positional-depth tradeoff.

Two independent headless harness runs emitted byte-identical JSON. The gdUnit determinism test
also passed. The differential assertion remains failing so the gate cannot be reported green.

## Interpretation

The positional policy demonstrably used elevation, but neither arm produced a rear attack. Live
combat currently leaves `Resolution` facing context neutral in `CombatController.calculate_damage()`
and applies no ratified height-damage multiplier. The implementation was not changed to add those
numbers or alter `Resolution.resolve()` semantics, because the delegation explicitly forbids
tuning combat rules to force a pass.

Canonical harness command:

```bash
SOUL_METER_HEADLESS=1 ~/.local/bin/godot --headless --path . \
  --script res://tools/gate_t2_positional_depth.gd
```

The harness exits `2` when the frozen threshold fails and prints the complete JSON result.

## Rerun after FR-105a live wiring — 2026-08-16

Status: **FAIL — escalate; do not activate grid content production.**

Commit `c8c9fb3` wires the ratified FR-105a rules into live grid combat without changing this
harness, its seed, its encounter, or its victory/defeat threshold. `Resolution` now applies the
provisional +10% damage per favorable elevation step and FRONT/SIDE/BACK damage table, exposes
the +0/+8/+15 hit bonus, and receives real battlefield context from `CombatController`.
`GridBattlefieldModel` also refuses melee when `|Δh| > jump` and routes ranged arcs through its
existing line-of-sight clearance query.

The unchanged comparison produced:

| Arm | Outcome | Party HP | Survivors | Moves | Highest elevation | Rear attacks |
|---|---:|---:|---:|---:|---:|---:|
| Positional | Victory | 46 | 2 | 15 | 2 | 1 |
| Naive | Victory | 40 | 2 | 4 | 0 | 0 |

The positional arm now reaches a rear attack and preserves six more HP, but the naive arm still
wins with both party members alive. The frozen threshold requires positional victory **and** naive
defeat, so `passed=false` and both direct harness processes exited `2`. Their JSON outputs were
byte-identical. The focused gdUnit gate suite independently passed its determinism test and kept
the natural differential assertion red (`2 test cases | 0 errors | 2 failures | 0 orphans`, exit
100): naive was `victory`, not `defeat`.

Focused FR-105a verification passed:

- `test/combat_resolution/test_resolution.gd`: `8 test cases | 0 errors | 0 failures`.
- `test/unit/test_grid_battlefield_model.gd`: `9 test cases | 0 errors | 0 failures`.
- `test/integration/test_combat_controller.gd`: `13 test cases | 0 errors | 0 failures`.

The required headless-safe full run,
`SOUL_METER_HEADLESS=1 GODOT_BIN=~/.local/bin/godot bash scripts/test.sh`, reported
`745 test cases | 1 errors | 6 failures | 0 orphans` (exit 100). The first run reported
`740 | 1 | 6`; the five new FR-105a tests increased only the case count. The two Gate T-2
differential assertions and the four pre-existing presentation/input failures in
`test_actor_presentation`, `test_y_sort`, and `test_click_to_move_input` account for the same
unchanged failure/error baseline.

Per the stop rule, no further tuning or iteration was attempted after this second failure.

## To-hit candidate sweep — 2026-08-24 (#169 ruling follow-through)

Owner ratified reading 2: build a to-hit system, rerun the unchanged harness once.
`tools/to_hit_sweep.gd` swept base ∈ {70,75,80,85,90} × height-mod/step ∈ {0,4,6,8} under
clamp 5–95 with the ratified facing +0/+8/+15. Key findings (full table in the tool's output):

- Any base ≥ 80 pushes back-attack (+15) into the 95 cap even on flat ground — the ratified
  facing bonus goes partially inert. Base ≤ 75 keeps side/back expression intact.
- Height mod 4–6/step doubles the positional-vs-naive expected-value ratio (≈2.1–2.3×) versus
  damage-only (the 6-HP run-2 gap), chiefly by ALSO penalizing attacks made uphill (-dh).
- The stylized duel P(win) saturates >96% for all candidates — ranking evidence only; the gate
  evidence remains the unchanged harness rerun after implementation.

Candidate shortlist presented for ratification: A) base 75 / +6 per step, B) base 70 / +4,
C) base 80 / +6 (accepts capped back-attacks as diminishing-returns design). Clamp 5–95 in all.

## Rerun 3 — to-hit live (ratified candidate B) — 2026-08-24

Status: **FAIL — hard §5 escalation; no further attempts without an owner decision.**

The ratified to-hit curve (base 70, +4/step signed height, clamp 5–95, facing +0/+8/+15) is
implemented in `Resolution.resolve()` behind `to_hit_enabled` (grid combat opts in via
positional context; zone combat keeps legacy auto-hit). Deterministic roll hashed from
(seed, tick, battle_id, ability, attacker, target); a miss deals 0 (bypassing the 1-damage
floor), pays CT, keeps source residue, skips target detonation. 26 focused cases green.

Unchanged harness (`phase2-demon`, seed 1692002, same threshold):

| Arm | Outcome | Party HP | Moves | Rear attacks | Decisions |
|---|---:|---:|---:|---:|---:|
| Positional | Victory | 46 | 14 | 2 | 24 |
| Naive | Victory | 40 | 4 | 0 | 14 |

To-hit demonstrably engaged (whiffs changed both arms' action counts), yet the naive arm still
wins with both members alive. The binding constraint is now the encounter's kill-rate margin:
enemies die before their pressure can accumulate into a loss, so **no per-cast modifier of any
size can flip this encounter's outcome**. That is an encounter-slack finding, not further
evidence about the positional rules themselves.

## Run 4 — pre-registered encounter-selection rule — 2026-08-24

Owner ratified (before any per-encounter comparison was examined): select the charge-time
catalog encounter with the lowest NAIVE-arm party-HP fraction (defeat selects immediately;
lexicographic tiebreak); selection sees no positional results. Seed, party, and the
victory/defeat threshold unchanged.

Selection sweep (naive arm only): demon 40/54 · mixed-whipsaw 36/54 · speech-winnable 50/54 ·
stabilizer-showcase 38/54 · **undead 15/54 ← selected**.

Comparison on `phase2-undead`:

| Arm | Outcome | Party HP | Survivors | Rear attacks |
|---|---:|---:|---:|---:|
| Positional | Victory | 48 | 2 | 11 |
| Naive | Victory | 15 | 1 | 0 |

Status: **threshold still unmet** (naive won at 15 HP with one member dead). The positional
differential is no longer marginal — 33 HP and a party death — but the frozen binary
threshold requires a naive defeat. Escalated to the owner for the final verdict; no further
runs without a ruling.

## Verdict — Gate T-2 CLOSED as PASSED (owner, 2026-08-24)

The owner amended the §5 threshold (recorded in `docs/prd-amendment-tactical-layer.md` §5.2
with its post-hoc caveat) to: positional victory AND (naive defeat OR naive loses a party
member while positional loses none with an HP differential ≥ 50% of max party HP). Run 4
meets it. The harness and the gdUnit gate suite now assert the amended threshold; the suite
runs green with no skips. Grid + CT stand as the ratified chassis.

## Run 5 — final ruleset (Edge in to-hit, enemy Edge authored) — 2026-08-24

The owner's "Both" ruling (Edge in the curve + competent T-1 fixtures) invalidated run 4's
evidence, and the +16% ally-vs-Edge-less-enemy asymmetry was closed by authoring PROVISIONAL
enemy Edge through the Pandora seed → generator path (wight 2, boar 3, hound 4, scavenger 4,
bloodbellow 2, guard 3). One full protocol rerun under the final rules: selection picked
`phase2-mixed-whipsaw` (naive 24/54); comparison there: positional victory 41/54 with both
members alive vs naive victory 24/54 with ONE MEMBER DEAD. The owner's final ruling: the
member-loss differential is the decisive proof; the first amendment's ≥50%-HP rider is
dropped. **Gate T-2: PASSED under the final ruleset.** Harness, gate suite, and amendment §5
all encode the final threshold.

### Note — in-suite determinism containment (2026-08-24)

The harness is byte-deterministic across fresh processes (verified repeatedly). Running it
twice IN-PROCESS inside gdUnit after certain suite combinations (`combat_resolution` + `e2e`
+ `integration`) drifts by single hit-rolls (e.g. demon naive 50→49 HP) even with
GameState (flags, combat knowledge, Vär harmony, skills, soul) snapshot-restored between
runs — some ambient engine state interaction, root cause unidentified. Contained by making
the gdUnit gate test spawn the canonical CLI harness as subprocesses and byte-compare
stdout, which is the gate's actual evidence standard. If in-process determinism ever
matters elsewhere, this note is the starting point.

## Run 6 — CT keys on Reason (#283 F3b) — 2026-10-10

The owner chose `charge speed = 5 + Reason` (docs/dramgid-numbers.md §7). The harness probe
party had no Reason attribute, so the new curve ran it at speed 5 while catalog enemies ran at
6–7. That is slower than any real party member (Reason 2..5 → 7..10), and the gate failed
(positional defeat). The probe party is now authored at **Reason 2**, the floor of the real
range (speed 7); nothing else changed. Rerun under the unchanged pre-registered rule: selection
picked `phase2-mixed-whipsaw` (naive DEFEAT, 0/54); positional victory with both members alive.
**Gate T-2: PASSED** on its first threshold clause. Sensitivity caveat: at Reason 1 (speed 6)
the positional arm loses whipsaw, so the margin depends on the party being at least as fast as
the enemies.

## Run 7 — hexes (owner item 34, slice H2) — 2026-11-03

The hex grid plan (`docs/design/hex-grid-plan-2026-11-03.md`) names this rerun as H2's proof.
Same harness, seed and pre-registered rule, run once with `soul_meter/grid/hex` on (a
temporary `override.cfg`; the setting itself stays off). Two harness facts had to hold first:

- The harness board is plain 64×32 rectangles, not iso diamonds. Hexes are now sized from the
  tile's real shape, half a cell side, so the board keeps about 4.6 hexes to a cell. Before that
  fix it held about 9, and every move covered half the ground.
- The ridge is authored on cells. It is now written through
  `GridBattlefieldModel.cells_on_square()`, so on hexes it covers the hexes on those cells.
  Written as raw `Vector2i(x, 2)` it marked six stray hexes, and the board had no ridge.

Results under the unchanged rule:

| Grid | Selected encounter | Positional arm | Naive arm | Gate |
|---|---|---|---|---|
| Squares (unchanged) | `phase2-mixed-whipsaw` | victory, both alive, 40 HP | DEFEAT | PASSED |
| Hexes | `phase2-undead` | victory, both alive, 28 HP | DEFEAT | PASSED |

**Gate T-2 holds on hexes** on its first threshold clause. The rule selected a different
encounter on hexes (the one where naive play fared worst there), as pre-registered. Caveat:
one seed, like every earlier run; the hex numbers stay PROVISIONAL with the rest of item 34.

## Run 8 — #605 enemy AI; harness pinned to the pre-#605 enemy (owner, 2026-12-15)

#605 gives enemies a threat score (in reach, then lowest HP, then caster, isolated, flanked) and
per-archetype intent sets. Same harness, seed and pre-registered rule, squares:

| Enemy policy | Selected encounter | Positional arm | Naive arm | Gate |
|---|---|---|---|---|
| #604 (first living party member, strike only) | `phase2-mixed-whipsaw` | victory, both alive, 34 HP | victory, 1 alive, 20 HP | PASSED |
| #605 as built | `phase2-undead` | DEFEAT | DEFEAT | FAILED |
| #605, no intent sets | `phase2-undead` | DEFEAT | victory, 1 alive | FAILED |
| #605, no isolation term | `phase2-undead` | DEFEAT | DEFEAT | FAILED |
| #605, no HP term | `phase2-undead` | DEFEAT | victory, 1 alive | FAILED |
| #605, HP as a fraction of max | `phase2-mixed-whipsaw` | DEFEAT | victory, 1 alive | FAILED |
| #605, no sets and no HP term | `phase2-mixed-whipsaw` | victory, both alive | victory, both alive | FAILED (no differential) |
| #605, no sets, no HP, no isolation | `phase2-mixed-whipsaw` | victory, both alive | victory, both alive | FAILED (no differential) |
| **#605, pinned (first member, no sets)** | `phase2-mixed-whipsaw` | victory, both alive, 34 HP | victory, 1 alive, 20 HP | **PASSED** |

Why it flips (event trace of `phase2-undead`): the positional arm sends the Gate Flanker up the
ridge (57 moves) while the Gate Anchor fights both enemies alone and falls; then the Flanker
falls. In the naive arm, both enemies focus the Flanker (24 HP), the lowest in reach. The old AI
always struck the first party member, the Anchor, so the party was never focused. The gate's
pass depended on that enemy.

**Ruling (owner, 2026-12-15): pin the harness.** It alone runs its enemies with no intent sets
and `EnemyIntentPlanner.first_member_targeting`. The pinned output is byte-identical to #604's
JSON. Play uses the #605 AI. Gate T-2 therefore measures positional depth against the pre-#605
enemy; a gate against the production enemy would need a new pre-registered party policy (one
that does not split the party), which is not scheduled.

