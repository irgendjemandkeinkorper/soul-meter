# #599 / owner item 75 (A+D): evidence, 2026-12-09

Branch `claude/599-ruling-a-d` on `main` at the merge of #686.

- `slice-run.log`: the T-6 slice run (`test/manual/slice_run_capture.gd`, Xvfb 1280x720) on this
  branch. `SLICE-RUN: ok`, all seven protocol items seen. The Broken Muster options show
  `SOUL −24`.
- `slice-run-chapter-complete.jpg`: the chapter-complete screen from that run. The Soul log ends
  "The Broken Muster — Demons First −19 · 19 → 0" (the cost is 24; the Gauge had 19), and the
  Gauge reads HUSKED. See owner item 78.

Automated: `test_agreement_path_soul.gd` (four cases, R3 band), `test_quest_registry.gd`
(ruling costs and the two-companion limit), `test_dialogue_choice_info.gd` (chips),
`test_first_chapter_journey.gd` and the companion suites. 14 suites, 159 cases, all pass.
