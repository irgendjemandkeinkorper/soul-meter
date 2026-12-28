# P3.1 legibility capture after the Guard fix (2026-12-13)

**Verdict: 3/3 named facts, cached variant.** With owner item 50 (`50: a`, 2026-11-20), which judges
the planner by its cost over the control and finds `cached` passing, this closes #603's last open
criterion. The capture ran on `claude/guard-639` (`b7e9d9b0`, PR #702), which is `main` plus the
Guard rule of owner item 43.

| Named fact | Observed | Verdict |
|---|---|---|
| Next actor | **Benchmark Wight 001**, after Vex's active turn, in the top strip | PASS |
| Revealed intent | **→ Vex the Unbowed · 74% · 13 dmg**; matches the cached planner's plan (`enemy-strike` on `ally-0`) | PASS |
| Right response | **Guard** is offered ("Reduces the next hit"). It submits, sets guarding, the forecast drops from 13 to 3, and the strike lands for **3**: Vex goes from 100 to 97 HP (log: "Benchmark Wight 001 uses Strike for 3 damage.") | PASS |

Frames: [before](cached-legibility-before.jpg), [response](cached-legibility-response.jpg).
Both were opened and inspected. The facts are in [cached.json](cached.json) under
`legibility.facts`. Each frame was converted from the capture's 1920×1080 PNG to JPEG with
`ffmpeg -q:v 3`, and the PNGs were removed, as for the 2026-11-09 frames.

## What changed in the capture (`tools/planner_spike/legibility_capture.gd`)

1. **The right response now reads applied damage, not only the forecast.** #639 was a case where
   Guard was set, the HUD offered it, and the strike still took 13. The fact now requires the HP
   the strike actually removed to equal the guarded forecast.
2. **The observer stays connected through the 90-frame settle.** Since #175 (`dbb5e69a`), enemy
   turns resolve over frames, after `use_action` returns. The old capture disconnected before the
   wight acted, so on today's `main` it would never see the strike, Guard or no Guard.
3. **Capture-only dice: `CAPTURE_FIGHT_SEED = 1`.** Under the default fixed dice the 74% strike
   missed ("Vex the Unbowed dodges"), and a miss cannot show what Guard does to a hit. The seed
   is set before the intent is locked, so the revealed numbers and the resolution read the same
   dice. Like the attack of 20 and HP of 100, this is instrumentation, not a balance decision.

## Timing in this run (advisory, not the timing evidence)

This run is a llvmpipe/Xvfb capture, not the GPU timing set. Timing evidence for item 50 stays
with [the GPU rerun](../gpu-2026-11-20-rerun/README.md). For the record: transition 561 ms (< 2 s),
100/100 admitted with no refusals, planner refresh p95 18.7 ms, D9 decision mean 5.2 ms, frame
p95 52.4 ms (the absolute frame budget belongs to FR-904's rendered gate, #175, by item 50).

## Seen, not fixed here

- The long revealed-intent row still pushes part of the active marker off the strip's left edge
  (noted on 2026-11-09). The next actor's name and intent stay readable.
- The Guard tooltip says "Reduces the next hit" without the amount. The action text is outside
  #639's scope and stays as it is.

Environment: Godot 4.7.1 official, Linux 22.04, Compatibility renderer, X11/Xvfb 1920×1080,
`LP_NUM_THREADS=1`, `SOUL_METER_FIXED_DICE=1`, isolated XDG directories, 3500 MB cap
(`tools/planner_spike/measure_capped.py` with a scratch work directory). Peak RSS 724 MB, exit 0.
