# FR-904 idle frames: render cost of a 100-hostile fight (#663, 2026-12-06)

#663 asked where an idle frame of the populated fight goes (100 hostiles admitted, nobody acting),
to cut what can be cut without changing behaviour, and to rerun the control. Short answer:

- **Most of the 33–37 ms that #663 filed was the test machine's display path, not the game.** The
  GPU bench ran under WSLg, where an empty Godot window already takes 10–21 ms a frame. On the same
  machine natively on Windows (RX 580, AMD OpenGL driver), the empty window takes 0.4 ms.
- **The game's own render cost was the floor's hex grid and the reach range.** Both are cut, with
  the same pixels: the fight's render CPU per frame falls 89 % natively (5.03 → 0.56 ms) and draw
  calls halve (537 → 262).
- **In the control on native Windows, idle frames now meet the budget**: p95 18.27 → 13.62 ms. The
  control still fails FR-904's frame p95 overall, because 9 of its 120 frames carry an ally action
  (35–860 ms). That is the controller's turn cost, which the owner accepted on 2026-11-20 (item 49
  (a)); it is not a render cost.

## Method

Same fixture as the #603 runs: `tools/populated_field_benchmark.gd`, test_room, 100 hostiles
requested, fixed dice, 1920×1080, `--disable-vsync`, one Godot at a time, isolated user data.

- **Render attribution** (new, opt-in: `--render-ablate`). After the "fight open, nobody acting"
  window it hides one group of visuals at a time and records the median frame of 150: frame
  interval, the root viewport's measured CPU and GPU render time, and draw calls. Baselines are
  re-measured every fourth group to show drift. `--capture-dir DIR` saves the whole frame, the hex
  grid alone and the CombatOverlay alone as PNGs; `--render-output PATH` writes the report.
- **Floor** (new: `tools/render_floor_probe.gd`): an empty window with the project's autoloads.
- **Control**: `--planner-variant none --planner-output PATH`, as in #603.
  [`split_frames.py`](split_frames.py) splits its frames into those that carry an ally action and
  the rest.
- **WSLg** runs use [`../p3-1-planner-spike-2026-11-09/gpu-2026-11-13/controller-profile/run_profile.py`](../p3-1-planner-spike-2026-11-09/gpu-2026-11-13/controller-profile/run_profile.py)
  (Mesa D3D12 on the RX 580).
- **Native Windows** runs use [`run_windows.sh`](run_windows.sh): the official Godot 4.7.1 Windows
  editor build (same engine hash as CI, `a13da4feb`) on a copy of the worktree, launched from WSL.
  An exported build cannot run them: export templates ignore `--script`. User data goes to a
  throwaway `APPDATA`; the player's own save folder was checked unchanged afterwards. LimboAI ships
  no Windows editor DLL, so it does not load there; no game code uses it.
- **Before/after**: "before" is `main` at `34687deb` for `world/field_grid_layer.gd` and
  `world/combat_overlay.gd`, with this branch's benchmark tool; "after" is this branch.

The render runs admitted 99 of 100 hostiles (one cell was occupied, as in the 2026-11-13
attribution); both control runs admitted 100.

## Where an idle fight frame went (before)

Hiding one group at a time, native Windows (`render-windows-before.json`):

| Hidden | Render CPU (ms) | Draw calls |
|---|---|---|
| nothing | 5.03 | 537 |
| the floor's hex grid (`FieldGridLayer`) | 0.96 | 532 |
| the CombatOverlay | 4.45 | 198 |
| the field HUD | 4.82 | 423 |
| all 104 hostiles (sprites, shadows) | 5.36 | 529 |
| the whole scene | 0.26 | 118 |

1. **The hex grid: ~4 ms of render CPU, 5 draw calls.** Each chunk drew its lines with
   `draw_multiline(..., 1.0)`. A line with a width records every segment as its own primitive on
   every frame, and a zoomed-out fight shows thousands of segments. In a bare project, 9,000
   segments cost 1.35 ms a frame this way and 0.13 ms baked into triangles.
2. **The reach range: ~340 draw calls.** The CombatOverlay filled each marked cell with
   `draw_colored_polygon`, and a polygon never batches in the Compatibility renderer: 317 reachable
   cells were 317 draw calls. (Rects, strings, lines and primitives batch: 100 of one kind in one
   item cost 1 draw call; 100 polygons or polylines cost 100.)
3. The hostiles themselves were not a cost: their sprites and shadows batch.

## The cuts

- `world/field_grid_layer.gd`: each chunk bakes its segments once into a triangle array, a quad per
  segment of the line's width (`FieldGridLayer.line_quads()`), and draws it with one
  `canvas_item_add_triangle_array`.
- `world/combat_overlay.gd`: marked-cell fills are queued as fan triangles (`_queue_tint()`) and
  drawn as one triangle array per run (`_flush_tints()`), flushed before each rim and at the end, so
  everything draws in the order it did.

Pixels, native Windows, before against after (`captures/`, [`imgdiff.py`](imgdiff.py)):

| Capture | Differing pixels | Where |
|---|---|---|
| CombatOverlay alone | 0 outside the party sprite | the sprite's idle animation differs between runs |
| hex grid alone | 179 of 2,073,600 outside the sprite, each by 1/255 in one channel | the mask's soft edge (float rounding) |

The WSLg captures gave the same result (183 pixels at 1/255). A bare-project check of
`draw_multiline` width 1 against the baked quads was pixel-identical at zoom 0.37, 0.5, 1 and 1.6.

## Results

Render attribution, idle fight (median of 9 baseline passes):

| | Draw calls | Render CPU (ms) | Render GPU (ms) | Frame p50 / p95 (ms) |
|---|---|---|---|---|
| Windows, before | 537 | 5.03 | 1.57 | 6.78 / 9.00 |
| Windows, after | 262 | 0.56 | 0.49 | 2.12 / 7.78 |
| WSLg, before | 537 | 10.80 | 3.53 | 26.71 / 36.07 |
| WSLg, after | 264 | 4.12 | 2.11 | 22.78 / 31.19 |

Control (`--planner-variant none`), native Windows:

| | Idle frames (111) p50 / p95 (ms) | Action frames (9) | All frames p95 (ms) | FR-904 frame budget |
|---|---|---|---|---|
| before | 11.25 / 18.27 | 35.6–786.0 ms | 43.12 | FAIL |
| after | 8.15 / 13.62 | 34.5–857.7 ms | 39.28 | FAIL (action frames) |
| WSLg 2026-11-20 rerun, run 1 (for scale) | 33.05 / 59.07 | 66.5–1781.3 ms | 93.19 | FAIL |

Frame floor, empty window with the project's autoloads:

| Machine path | Frame p50 / p95 (ms) | Render CPU (ms) |
|---|---|---|
| native Windows | 0.40 / 6.5–6.8 (3 runs) | 0.07 |
| WSLg (Mesa D3D12) | 10.3–20.6 / 15.9–33.4 (3 runs); a bare project with no autoloads 11.2–17.4 / 17.2–27.3 (2 runs) | 0.5–1.2 |

## What stands in the way of FR-904's frame p95

1. **The ally-turn frames.** 9 of the control's 120 frames carry an ally action, more than 5 %, so
   p95 lands on them. They cost 35–860 ms: the controller's turn work (H1–H4 in
   [`../p3-1-planner-spike-2026-11-09/gpu-2026-11-13/controller-profile/`](../p3-1-planner-spike-2026-11-09/gpu-2026-11-13/controller-profile/README.md)),
   which the owner accepted on 2026-11-20 (item 49 (a)). Whether FR-904's gate counts those frames
   is the owner's gate definition (#175), not decided here.
2. **The WSLg bench cannot attest the budget.** Its empty window takes 10–21 ms at p50. Measure
   FR-904 natively (`run_windows.sh`) or on the Phase 6 reference hardware.
3. Remaining render cost, native: 0.56 ms of CPU and 0.49 ms of GPU per idle frame. The field HUD
   is now its largest share (114 draw calls, ~0.15 ms of CPU). Not worth cutting for this gate.

## Files

- `render-{windows,wslg}-{before,after}.json`: render attribution reports, with the census.
- `control-windows-{before,after}.json`: the control's full FR-904 report.
- `captures/`: native frame, hex grid and overlay captures, before and after, and the diff masks.
- `run_windows.sh`, `imgdiff.py`, `split_frames.py`: the method's scripts.
