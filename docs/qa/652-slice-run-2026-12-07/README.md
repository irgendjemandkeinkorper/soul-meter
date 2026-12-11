# #652 check 1: one full rendered slice run (2026-12-07)

The second "Done when" box on #652: one full rendered run of the slice shows every protocol §2 item
(`docs/playtest-protocol.md`) on a single fresh save.

**Result: `SLICE-RUN: ok`, all seven items seen, no runtime errors**, on this branch: main, plus
#673, plus the 2026-11-22 overnight sprint.

On main plus #673, #680 and #681 without the sprint, the same driver failed:

- **Item 7.** The ruling opened no chapter recap. `prototype_extended_content` is on in every game
  (since 2026-08-11), so after the ruling the chapter's stage is `DEEP_TRIAL_OFFER`, not `COMPLETE`,
  and `GameFlow` waits for `COMPLETE`. The sprint's "The ruling opens the chapter recap again"
  (`fd0d8df9`) asks `ChapterOneProgress.awaiting_recap()` instead.
- **A script error a tester would hit.** `FieldMap.set_world_labels_muted` called into a freed label
  when a conversation closed (`world/field_map.gd:169`). Fixed by the sprint's "World labels come back
  when a conversation frees one of them" (`d01f9829`).
- **An engine error on map exits** ("Removing a CollisionObject node during a physics callback").
  Fixed by the sprint's "A load begun in a physics callback waits for the step to end" (`5961a872`).

## Items

| # | Protocol item | Seen as |
|---|---|---|
| 1 | Explore Dom and form the company | Trial Hall exit, Four Arms door and counter; Tesser Vane, Serai-Lun, Old Grumbrand |
| 2 | A visible dialogue skill check | The Entrance Aide's UNDERTONE check, shown with its chance |
| 3 | A consequence-bearing side thread and a later read-back | Rain in the Register ruled restore-the-entry; Rennen standing 0 → 6; Hadrik reads it back later |
| 4 | One full tactical encounter | CT turn order; height advantage 2; front, side and back facing; a Defining Strike; Balance and Tham weather; the Bloodbellow released by combat speech; Tesser's tile charged khash ×1 to ×3 |
| 5 | A blocked cast that names its system and unblock | Second Breath: "Serai-Lun has no Breath to restore.", unblock `breath_room` |
| 6 | Save and load, visible state compared | Slot 1 through the title; ten fields match (scene, position, party, gp, register, muster, Rennen, Renown, gauge, objective) |
| 7 | The mock NG+ rollover and its carry-over | Chapter recap → Begin Mock NG+ → title notice (13 style points) → new game with NG+ active; Coiljaw offers "You gave me this commission once before." |

The frames are in [`frames/`](frames/), numbered in play order. The run's own log is
[`slice-run.log`](slice-run.log).

## How it was run

- **Driver.** [`test/manual/slice_run_capture.gd`](../../../test/manual/slice_run_capture.gd), a
  temporary autoload. Its header has the recipe. It runs under Xvfb at 1280×720 with a throwaway
  `XDG_DATA_HOME`, and plays the real flow: the title, chargen with RANDOMIZE ALL, the intro, Dom,
  Dorthkor Road, the ruling and the mock NG+.
- **Shortcuts.** The driver places the player beside an NPC or an exit instead of walking there.
  KitAI autoplay plays any party turn the driver does not script.
- **Scripted turns.** It scripts what autoplay never chooses: the climb onto rock height, the
  Defining Strike, the combat speech, and (new here) a spell cast at the ground when no tile has
  charged yet.
- **Nothing forced.** No dice are forced, and no flag or quest is written by the driver.
- **Machine.** Godot 4.7.1 (`a13da4feb`), gl_compatibility under Xvfb on WSL2.

## Observations for the owner

1. **Tile evidence depends on the party.** In this run the random hero cast fire, so tiles charged
   without help. In the first run on this branch, autoplay cast nothing that charges a tile and item
   4 was not seen. The driver's new step casts the first cell card the bar offers. In a forced check
   (`slice-run-forced-cast.log`, `forced-25-cell-cast.jpg`), Old Grumbrand cast Noonday Revelation
   and a vekh charge followed. A tester who never casts at the ground may not see a tile event,
   which makes the session invalid under protocol §2. Owner item 74 (the sprint's 69) holds the
   ready fix (`bcaedfb5`, reverted) that makes every spell leave the residue #215 describes.
2. **Soul at the ruling varied from 10 to 55** across four runs. The cause is which spells autoplay
   spent. The sprint makes the controller charge every action's Soul price, so Paradox is no longer
   free. This run ended Guttering at 10.
3. **Hadrik in the NG+ replay.** Once in four runs, interact beside Hadrik Vale after the NG+
   rollover opened no conversation. It is outside the seven items. His NG+ echo line stays
   unreachable, as #669 leaves open.

## Still to do for #652

- The Windows kit from `main` with `scripts/build_playtest.sh --target windows` and
  `valid_for_gate_t=yes`, once #673 and this branch are merged.
