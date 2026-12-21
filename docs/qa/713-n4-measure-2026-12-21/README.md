# #713 N4 "The Measure carried out" — rendered check, 2026-12-21

Captured under Xvfb at 1920×1080 by `test/manual/n4_measure_capture.gd`
(`SOUL_METER_HEADLESS=0 bash scripts/test_capped.sh res://test/manual/n4_measure_capture.gd`,
2 of 2 passed). Every line shown is DRAFT, for the owner's prose review.

| Frame | What it shows |
|---|---|
| `01-cairn-record-opening.png` | The Long Verge reading scene. Cairn-Warden Mabbe Sloe, borrowed by the Roar while the reading is open (her route resolves to `dialogue/main/measure_carried.dialogue`, title `cairn_record`), opens the scene. |
| `02-cairn-record-concealed-check-choice.png` | The scene's one check. The choice carries the WAYFINDING tag and the player's chance, as every check does; the result is concealed (`SkillCheck.resolve_concealed`). The demo party used for the capture has no Wayfinding, so the chance reads 0%. |
| `03-gaath-exposes-the-wrong-reading.png` | Themka Gaath's exposure line at the read-back, with a wrong Long Verge reading held: "The Companies send their own count to this hall. Five bands, not two. You stood here with a kinder number than the road gave." Rendered over the Council Chamber interior. |

What this does not show: the Kesselford and Hollowmere scenes (same balloon, same structure;
covered by `test/unit/test_roar_readings.gd` and the journey test), and the region-map legs
(covered headless by `test_first_chapter_journey.gd`). Frame 03's background is the bare
Council Chamber interior with no camera framing; only the balloon is the evidence.
