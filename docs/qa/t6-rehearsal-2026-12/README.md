# Gate T-6 rehearsal (#711), 2026-12-22

The exported Linux kit plays the whole protocol path by mouse and keyboard input, twice, each time
in one save: title, trial hall, Dom, side thread, both fights, save and load, chapter-complete, mock
NG+. All seven protocol items were seen. This works only with the fixes on this branch. The kit
built from main (`bd62b6e4`) stops in the first room.

**Still open for #711:** no manifest says `valid_for_gate_t=yes`. Every kit here was built with
`--skip-acceptance`. The strict build has to run on main after this branch and #736 are merged.

## Minutes per step

| Step | Protocol item | Run 1 | Run 2 |
|---|---|---|---|
| Launch to title | | 0.10 | 0.10 |
| Character creation and intro | | 0.18 | 0.18 |
| Lower Trial Hall | 2 | 1.90 (check failed, full trial) | 0.19 (check passed) |
| Four Arms, form the company | 1 | 0.22 | 0.22 |
| Rain in the Register, taken and ruled | 3 | 1.15 | 1.15 |
| Coiljaw's commission, North Road | | 0.17 | 0.18 |
| Vanguard fight | 4, 5 | 1.28 | 1.86 |
| Bloodbellow and combat speech | 4 | 0.23 | 0.21 |
| Home, Hadrik's read-back | 3 | 0.43 | 0.43 |
| Save, title, load | 6 | 0.13 | 0.13 |
| Report, chapter-complete screen | | 0.14 | 0.14 |
| Mock NG+ | 7 | 0.55 | 2.02 (check failed, full trial) |
| Whole run | | 6.46 | 6.79 |

These are a script's minutes. It does not read, think, explore or get lost. Do not use them as a
tester's session length; they are only a floor.

## How it was driven

- **Input:** XTEST events through the X server (Xvfb), so the game received ordinary mouse and
  keyboard events. No debug key, teleport, state edit or game call.
- **Eyes:** `state_probe.gd`, a read-only extra autoload loaded through an `override.cfg` beside a
  copy of the kit. It reports what is on screen and where. It knows more than a tester does, such as
  walk routes. The executable and `.pck` were not changed.
- **Platform:** Wine is not installed, so the Windows kit was built and pack-probed but not played.
- **Driver:** `test/manual/t6_rehearsal/`. Run `python3 rehearse.py --kit <kit> --work <scratch> --out <dir>`.

## Blockers found and fixed here

| Issue | What stopped the tester | Only in exports? |
|---|---|---|
| #741 | Start outside the walls; fights with no commands; side quests that never resolve | Yes |
| #742 | The player wedges in one-cell doorways | No |
| #743 | A shelf seals the store; a failed skill check strands the tester in the first hall | No |
| #744 | Mouse clicks do not walk on the North Road (the keys do) | No |
| #745 | No road exit can be walked into, so nobody gets back to Dom | No |

The 2026-12-11 slice run missed these: it ran from source and placed the player beside people.

## Seen, not blocking

- In Dom, click-to-walk routes run through solid props. The walk from the Four Arms to the Town Hall
  wedged on the market brazier in both runs; two key presses freed it.
- Clicking the floor does nothing in the Town Hall and the Four Arms, which have no walk grid. The
  keys work.
- Beside Marshal Coiljaw, E talks to Saela Windscar, who stands nearer.
- The reward card for the register opens late, over the next conversation, and must be dismissed.
- The aide's check showed 44 to 60%. A failure adds about two script minutes and four fights, which
  the run of show does not mention.
- TAKE ALL stays pressable on an empty spoils panel.
- `world/wound_lip.tscn` has rectangles like the one behind #744. It is off the path and was not tried.
- Five "Can't change this state while flushing queries" engine errors in the game log.

## Files

- `run-1.log`, `run-2.log` and their `-times.json`: the two full runs. `trial-only.log`: an earlier
  run of the full trial alone.
- `frames/`: chosen frames from run 1. The logs name more frames than are kept.
- `blockers/`: the frame or log of each blocker, by issue number.
- `manifests/`: both kits of main, the Linux kit that was played (`a0ac8fd7`) and the Windows kit
  (`d5a8fb72`, which differs from it only in a test).

## Replay, 2026-12-28

Two Linux kits, three runs each, on main after #749 and #751 (`main-*`), then with this PR's fix
(`fixed-*`). Both kits used `--skip-acceptance`, so neither counts for Gate T.

| Run | Result |
|---|---|
| main 1 | Stopped in the vanguard fight. The rules refuse a third wait in a row, nothing on screen said so, and the script kept pressing Space. Fixed: the log now gives the reason. |
| main 2, main 3 | Whole path played. Item 2 was on screen but not counted: the script looked for the check's old label. Fixed. |
| fixed 1 | Whole path, all seven items. |
| fixed 2 | Lost the vanguard fight after 23 orders. The script stops at a defeat; the game does not. |
| fixed 3 | Whole path with `--take-trial`, which skips the item 2 check on purpose. |

The Bloodbellow now waits, and all four runs that reached its fight won it. One loss in six
vanguard attempts is a small sample from a simple script; tuning is unchanged.

Still open for #711: the strict build on main, and any play of the Windows kit.
