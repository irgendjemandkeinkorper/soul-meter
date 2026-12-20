# Session clock: built 2026-12-19, timed run still open

Issue #712, epic #708. The clock is in `globals/session_clock.gd`, owned and saved by `SaveGame`.

## What it measures

- **Active play.** Wall-clock time while a run is loaded and nothing below applies. Dialogue, inventory and other screens pause the game tree, but they still count as play.
- **Left out of active play, and reported separately:** the pause menu, the loading screen, a window without focus, and any single frame longer than 2 s (a stall, a breakpoint, a sleeping laptop). The title screen is not counted at all.
- **Split of active play:** combat, dialogue, other.
- **Beats:** each Chapter 1 stage the run reached (`ChapterOneProgress.Stage`), the active minute it began, and its active minutes.
- **Maps:** active minutes and arrivals per location.

Every number is in the export, so the six-hour line can be counted either way without re-running anything. No exclusion was chosen for the owner.

## Where the numbers go

- The playtest recorder's export (F9) writes `session_clock.md` beside `T_.md`. It is ready to paste into the T-6 packet.
- When the chapter-complete recap opens, the clock writes `user://session_clock/session_clock_<stamp>.md` and a `.json` copy, once per run.
- Saves carry the clock as the additive `session_clock` key (no schema bump). Older saves load with an empty clock.

Players never see the clock.

## Verified

- `test/unit/test_session_clock.gd` (16 cases):
  - each state and activity bucket;
  - stalls;
  - beat start times and durations;
  - map arrivals;
  - exact `to_dict`/`from_dict` and disk save/load round trips;
  - a save without the key, and a malformed clock;
  - the report;
  - one recap report per run;
  - new game;
  - the runtime snapshot.
- `test/integration/test_session_clock_live.gd` (3 cases):
  - the autoload clock counts real frames;
  - a paused tree still counts as play, and the pause menu does not;
  - beats follow real `ChapterOneProgress` flags, and the recap writes a report.
- `test/unit/test_playtest_recorder.gd`: the export writes `session_clock.md`.
- Regression, 0 failures:
  - the save, sandbox and lab suites that use runtime snapshots;
  - pause-menu journeys;
  - flow transitions;
  - `test/e2e/test_first_chapter_journey.gd`.

Headless only. The clock has no visible surface, so there is nothing to check rendered.

## Open: the timed run

The issue asks for one timed run of today's critical path, set against the bottom-up model in `content-hours-2026-12-09.md`: 0.9–3.6 h, midpoint 2.2 h, against the 6 h line. An agent cannot supply that number. A driven run moves at script speed, and the end-to-end journey test sets flags rather than playing. Its times would test the clock, not the chapter. A person has to play it: the owner, or the T-6 testers through #707, whose exports now include the clock. This acceptance check stays open until such a run is written up here.
