# Enemy turns paced over frames (#175, 2026-12-06)

Before this change, once the party ended its turn, every enemy turn up to the party's next one
resolved in that one call. With 100 hostiles in a fight that froze the field for 0.65 s on native
Windows (and 1.8 s under WSLg, 2026-11-20). The owner chose to spread those turns over frames
(2026-12-06, "Spread across frames") rather than first make each decision cheaper.

Short answer:

- **The freeze is gone.** The worst frame of the 100-hostile control falls from 652 ms to 90 ms on
  native Windows. The enemy phase now plays out one enemy turn a frame, at about 47 fps (p50) and
  35 fps (p95), with the field drawing throughout.
- **Every event is the same, in the same order.** A paced and an unpaced run of the same seeded
  100-hostile fight emit identical event streams, snapshots included (130 of 130 events).
- **FR-904's frame p95 is unchanged** (36.6 ms against 36.8 ms). A paced frame costs about 20 ms:
  one enemy turn (6 ms) plus about 9 ms of HUD work that now runs every frame instead of once per
  phase, on top of an idle frame's 6 ms. Where that goes is below; it is the next thing to cut.

## How it works

- `CombatController.enemy_turn_budget_ms` (0 by default: unpaced). Above zero, a drive stops right
  before an enemy's turn when taking it would carry the call past the budget: what the call has
  spent, plus what the last enemy turn cost. The enemy is already seated and announced; the next
  `resume_turns()` takes its turn first and carries on. A resumed drive always takes at least one
  turn. `turns_pending()` is true in between.
- `BattleInterface` binds the controller with `ENEMY_TURN_BUDGET_MS` (8 ms, PROVISIONAL) and
  resumes once a frame. It does not resume while the game is paused, nor in the frame that already
  ran the party's own call. An interface that leaves the tree, or binds another controller, takes
  the pending turns at once and stops pacing, so a fight never stalls without one.
- The party's turn starts only once every enemy turn before it has resolved. Until then the combat
  bar disables END TURN, WITHDRAW and every command tile, and keeps the tiles where they were.
- A controller no HUD binds (tests, tools, the combat lab) resolves a whole phase in one call, as
  before.

At 100 hostiles one enemy turn costs about 6 ms natively, so the budget allows one a frame.

## Method

- **Event equality.** `tools/populated_field_benchmark.gd` (default path, 100 hostiles, fixed dice,
  headless) twice: once with `--turn-budget-ms 0` (unpaced) and once at the HUD's 8 ms, each with
  `--event-dump`. `tools/compare_event_streams.gd` compares the dumps
  ([`event-equality/compare.json`](event-equality/compare.json)). The dumps are 862 MB each
  (every event carries its snapshot) and are not kept; the two runs' reports are.
- **Frames.** The #603 control (`--planner-variant none`) on native Windows, unpaced and paced. It
  takes at least 120 frames, and keeps going until it has timed 100 enemy decisions and the enemy
  phase it is in has finished. [`frames.py`](frames.py) splits its frames into those that carry the
  party's call ("action"), those that resolved paced enemy turns ("enemy") and the rest ("idle").
- **Rendered check.** The default path's decision window, paced, on native Windows with
  `--phase-capture-dir`. It saves frames 1, 6 and 12 of the first enemy phase that lasts 12 frames
  or more, then the party's first frame after it, with the bar's state
  ([`captures/`](captures/)). Saving a 1920×1080 PNG takes about a second, so that run's timings
  are not comparable.
- **Machine.** Native Windows, Radeon RX 580, AMD OpenGL 3.3 (Compatibility), Godot 4.7.1
  (`a13da4feb`), 1920×1080, `--disable-vsync`, through `run_windows.sh` from
  [`../fr904-idle-frame-2026-12-06/`](../fr904-idle-frame-2026-12-06/) (PR #680), with user data in
  a throwaway `APPDATA`. The tree was PR #680's branch with this change applied, so the field's
  render cost is the cut one.

## Results

Control, 100 hostiles, native Windows (`control-windows-{unpaced,paced}.json`):

| | Unpaced (`--turn-budget-ms 0`) | Paced (8 ms) |
|---|---|---|
| Frames | 120 | 137 |
| Worst frame | 651.8 ms | **89.6 ms** |
| Party-call frames (9), p50 / p95 / max | 54.9 / 420.0 / 651.8 ms | 36.3 / 61.6 / 64.8 ms |
| Enemy-turn frames, p50 / p95 / max | none (all inside the party's call) | 106 frames: 20.4 / 28.4 / 89.6 ms |
| Idle frames, p50 / p95 | 6.8 / 9.5 ms (111) | 5.8 / 10.8 ms (22) |
| All frames p95 (FR-904's measure) | 36.8 ms | 36.6 ms |
| Frames over 16.67 ms | 10 | 98 |
| Enemy decisions timed, p50 / p95 | 5.85 / 7.34 ms | 7.02 / 8.46 ms |

Event equality, headless (`event-equality/`):

| | Unpaced | Paced |
|---|---|---|
| Events, identical | 130 | 130 (`identical: true`) |
| Enemy decisions in the window | 104 | 104 |
| The party's last call (101 enemy turns follow it) | 6,912 ms | 194 ms, the rest over later frames |
| Per decision, p50 | 65.3 ms | 6.3 ms |

Headless timings are not FR-904 evidence, but the gap is worth a look: in one long call an enemy
decision cost ten times what it costs one a frame. Natively the gap is small (5.9 against 7.0 ms
at p50, the other way), so this is a headless effect, not filed.

Rendered check (`captures/phase_captures.json`): in all three mid-phase frames the bar's END TURN
and WITHDRAW are disabled and the turn strip shows the Bog Wight acting (5 and 11 decisions in);
on the party's turn both are enabled again. The captures show the command tiles dimmed during
the phase and lit on the party's turn.

## Where a paced frame goes

A probe run (temporary timers in the Windows copy only, not in this change) on the paced control,
medians over the 106 enemy-turn frames:

| Part | ms |
|---|---|
| The enemy turn (`resume_turns()`): snapshot 2.8, listeners 0.3, one event | 6.3 |
| `CombatOverlay._draw` (it redraws every frame; 2.2 in an idle frame) | 3.7 |
| Combat bar refresh, of which `_update_party_status` 1.7 | 2.0 |
| Render CPU | 1.3 |
| Not attributed (engine-side: moved nodes, layout, tweens) | about 5.5 |
| Frame | 20.4 |

Candidates for the next cut, none taken here:

1. `CombatBar._update_party_status` frees and rebuilds every party row on each refresh.
2. `CombatOverlay` redraws every frame, idle or not: 2.2 ms of GDScript per idle frame.
3. The unattributed 5.5 ms.

The enemy turn's own 6 ms includes the per-event snapshot the owner kept on 2026-11-20 (item 49).

## Files

- `control-windows-{unpaced,paced}.json`: the control's full reports (raw frames carry
  `decisions` and `turns_pending` per frame).
- `decisions-windows-paced.json`: the paced decision window with captures.
- `captures/`: frames 1, 6 and 12 of the enemy phase and the party's first frame after it, with
  `phase_captures.json`.
- `event-equality/`: both headless reports and the comparison.
- `frames.py`: the frame split.
