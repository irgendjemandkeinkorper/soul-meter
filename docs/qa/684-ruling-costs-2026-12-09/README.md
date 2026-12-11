# Ruling Soul costs in the Gate T-6 slice run (2026-12-09)

The full rendered slice run (`test/manual/slice_run_capture.gd`, Xvfb, 1280×720) was run on the
whole stack, #682 → #683 → #684 → #685. It passed: **`SLICE-RUN: ok`, 7/7 protocol items.**

- **Chips:** the Broken Muster's three ruling options show `SOUL −8` in the real dialogue box (`slice-run.log` lines 112–113).
- **Payment and log:** the chapter-complete screen (`chapter-complete-soul-log.jpg`) lists both of the run's Soul changes.
  - `Rain in the Register — Restore the crossed-out name as an active witness  +8 · 50 → 58`
  - `The Broken Muster — Demons First  −8 · 58 → 50`
  - The summary reads `SOUL 50 / 100 · LOWEST 50`.
- **Hadrik's echo line** shows "NOT offered" on item 7, the same as the 2026-12-07 run (`docs/qa/652-slice-run-2026-12-07/`).
- **Errors:** the run printed only the usual GPU-resource leak lines at exit.
