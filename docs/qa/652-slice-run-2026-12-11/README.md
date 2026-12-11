# #652 check 1, rerun: one full rendered slice run (2026-12-11)

This reruns the 2026-12-07 check ([`../652-slice-run-2026-12-07/`](../652-slice-run-2026-12-07/README.md))
after the owner's 2026-12-11 answers changed what a tester meets.

**Result: `SLICE-RUN: ok`. All seven protocol §2 items were seen on one fresh save.** The tree was main
at `ff11b819` plus four branches:
- #695, presentation;
- #696, combat (merged during the run);
- #697, world;
- #698, object targeting.

They merge with no conflicts.

## What changed since 2026-12-07, and what the driver now does

Two rulings change the path a tester takes. The driver ([`test/manual/slice_run_capture.gd`](../../../test/manual/slice_run_capture.gd)) now follows both:

- **Owner item 67 (b): side-quest givers need the participants heard.** Hadrik Vale takes the Rain in the
  Register account only after the player has spoken to Brinna Fourbells, Enna Grayscar and Kessa Nightrail.
  His offer line names all three. They stand in Dom, by the Registry Archive and the Bell House.
  - The first run failed at Hadrik's "The census name matches both watch records". The driver had gone
    straight back to him.
  - The driver now leaves the Town Hall, talks to each of the three, and goes back in.
  - Its NPC lookup now also finds the NPCs `TownNpcSpawner` places, which carry their id as metadata.
- **Owner item 74 (a): weapon attacks ignore tile charge.** On 12-07, Tesser's tile charged from his weapon
  strikes. That no longer happens. A tile now charges only from a spell card resolving on a creature
  (`bcaedfb5`, restored in #696).
  - The driver's old step cast the first ground card. That was Firebreak three times, and it charged
    nothing.
  - The driver now first casts a spell card at a foe, as a tester asked about tiles would.

## Items

| # | Protocol item | Seen as |
|---|---|---|
| 1 | Explore Dom and form the company | Trial Hall exit, Four Arms door and counter; Tesser Vane, Serai-Lun, Old Grumbrand |
| 2 | A visible dialogue skill check | The Entrance Aide's UNDERTONE check, shown with its chance (41%) |
| 3 | A consequence-bearing side thread and a later read-back | Rain in the Register, participants heard, ruled restore-the-entry; Rennen 0 → 6; Hadrik reads it back after the road |
| 4 | One full tactical encounter | CT turn order; height advantage 1; front, side and back facing; a Defining Strike; Balance and Tham weather; the Bloodbellow released by combat speech; Serai-Lun's tile charged khash ×1 after Kindle |
| 5 | A blocked cast that names its system and unblock | Second Breath: "Serai-Lun has no Breath to restore.", unblock `breath_room` |
| 6 | Save and load, visible state compared | Slot 1 through the title; ten fields match |
| 7 | The mock NG+ rollover and its carry-over | Chapter recap → Begin Mock NG+ → title notice (18 style points) → new game with NG+ active; Coiljaw: "You gave me this commission once before." |

The frames are in [`frames/`](frames/), numbered in play order. The run's own log is
[`slice-run.log`](slice-run.log).

## Observations for the owner

1. **The tile event is now the weakest item.** Weapon strikes no longer charge tiles, so a tester sees a
   tile event only if a spell card lands on a creature.
   - In this run Tesser cast Kindle four times and hit twice. One charge showed, on Serai-Lun's tile.
   - A tester who never casts at an enemy sees no tile event, and the session is invalid under
     protocol §2.
   - The protocol should either ask for a spell cast at an enemy or take the evidence another way. That
     choice is yours.
2. **Hadrik's NG+ echo line was not offered.** The 12-07 run had the same result. His hub showed only
   "Reconstruct the rainbound register." and "Close the drawer.". The echo choice lives in another menu
   of `hadrik_vale.dialogue`. Coiljaw's NG+ line carries item 7.
3. The harness shortcuts, machine and recipe are unchanged from 12-07: Godot 4.7.1, gl_compatibility under
   Xvfb on WSL2, 1280×720. No dice were forced, and no flag or quest was written by the driver.
