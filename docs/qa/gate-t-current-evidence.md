# Gate T current evidence

**Audited:** 2026-08-28  
**Source of record:** `docs/prd-amendment-tactical-layer.md` §5  
**Overall result:** **NOT PASSED**

This ledger separates reproducible machine evidence from the two results that cannot
be manufactured by an agent: outside-player comprehension and reference-hardware
performance. Green gdUnit results do not override either requirement.

## Amendment note — criterion 10 after #604 (2026-12-13)

The 2026-08-28 wording below ("AP is the shipped default for every encounter") stopped
describing the build when identity ruling 6 put combat on the field with mobs joining the CT
order, and #652 gap 2 (2026-11-20) made every set-piece run charge time too. #604 (Roadmap P3.2)
then retired the AP round scheduler: `ApRoundScheduler`, the `CombatRules.use_charge_time` flag,
full-AP enemies (`enemy_full_ap_turns`), the unused-AP defense payoff, and the AP branches of the
timeline, stage, forecast and Combat Lab. What is proven now:

- `TurnScheduler.create_default()` builds only the charge-time scheduler, the AP scheduler file is
  gone, and no source under `globals/`, `ui/`, `world/`, `actors/`, `weftlumin/` or `tools/` sets
  the retired flag: `test/integration/test_wavec_tactical_gates.gd::test_gate_t10_charge_time_is_the_only_scheduler`.
- Every fight the chapter journey starts runs charge time: `test/e2e/test_first_chapter_journey.gd`
  (`_assert_charge_time` at each fight start).

This note does not re-word criterion 10; that is owner item 85 in `docs/owner-decisions.md`.
Until the owner rules, row 10 reads **text superseded — awaiting owner wording**.

## Amendment — criterion 10 (2026-08-28)

Per Wave 0 of the ratified `docs/fallout2-adoption-spec.md`, Gate T criterion 10 is
amended from **AP→CT migration completeness** to **CT→AP promotion completeness**.
The former wording and its Wave-C compatibility characterization remain recorded as
historical evidence; this amendment does not silently obsolete them or remove CT.

Criterion 10 now passes when AP is the shipped default for every encounter, the five
encounter-level CT overrides have been removed alongside documented AP balance-pass
evidence, and the CT scheduler remains available behind the scheduler seam with its
compatibility tests passing. The enemy full-AP behavior remains behind its new
`CombatRules` flag, **OFF by default**; enabling it by default is not authorized by this
amendment. This criterion does not set the PROVISIONAL unused-AP payoff value, add canon
or lore, or authorize work from Waves 2–6.

## Criterion ledger

| # | Criterion | Current status | Reproducible evidence |
|---|---|---|---|
| 1 | Five encounter archetypes × four build archetypes | Automated PASS | `test/integration/test_gate_t1_clearability.gd`; all four fixtures clear demon, undead, mixed-whipsaw, speech-winnable, and stabilizer-showcase encounters |
| 2 | Falsifiable positional depth | Automated PASS | `test/integration/test_gate_t2_positional_depth.gd`; final four-run record in `docs/gate-t2-evidence.md` |
| 3 | Defining Strike CT price, Balance/weather board bias, mid-queue speech | Automated PASS | `test/integration/test_wavec_tactical_gates.gd::test_gate_t3_defining_strike_weather_bias_and_mid_queue_speech_victory` |
| 4 | CT queue integrity with ≥8 combatants across ≥3 battles | Automated PASS | `test/integration/test_wavec_tactical_gates.gd::test_gate_t4_queue_integrity_across_three_large_battles` |
| 5 | Deterministic speech interrupt, no orphaned action/status, save/load identity | Automated PASS | Wave-C mid-queue event-order test plus `test/unit/test_combat_speech.gd::test_gate_t5_mid_queue_speech_result_survives_the_save_envelope`; the latter proves no committed action remains and restores the speech outcome, GameState, Reputation, and Renown through the production save envelope |
| 6 | Four-question comprehension | **NOT RUN — outside players required** | Run `docs/playtest-protocol.md` with `docs/playtest-packet.md`; 3–5 eligible outside testers, majority correct per question |
| 7 | Fixed-seed determinism and forecast/resolution parity | Automated PASS | Wave-C byte determinism and equal-cost-path tests plus `test/combat_resolution/test_resolution.gd` |
| 8 | Grid position, facing, elevation, CT, tile charge, weather survive round trip | Automated PASS | `test/integration/test_wavec_tactical_gates.gd::test_gate_t7_resolution_and_tactical_round_trip_are_byte_deterministic` (legacy test name; asserts the criterion-8 state set) |
| 9 | FR-904 rendered performance floor | **PROVISIONAL — reference run required** | Harness is healthy, but only three declared reference-hardware rendered runs can pass. See `docs/fr-904-runbook.md` and `docs/issue-evidence-175-gate-t9.md` |
| 10 | CT→AP promotion completeness (2026-08-28 text, superseded in play by ruling 6; see the 2026-12-13 note and owner item 85) | **Text superseded — awaiting owner wording.** One-scheduler evidence: automated PASS (2026-12-13) | 2026-12-13: `test_wavec_tactical_gates.gd::test_gate_t10_charge_time_is_the_only_scheduler` and the chapter journey's CT check. Historical (2026-08-28): AP is the shipped default for every encounter (`encounter_catalog.gd` CT overrides removed); balance evidence `docs/qa/wave1-ap-balance-evidence.md`; acceptance evidence incl. screenshot + sweep hashes `docs/qa/wave1-acceptance-evidence.md`; CT scheduler-compatibility tests still pass (`test_deployment_flow.gd`, `test_wavec_tactical_gates.gd`). Historical baseline preserved: Wave-C compatibility characterization; ticket #176's shim-deletion plan is superseded by the promotion. |

The focused Gate T integration command currently reports 10 tests and 0 failures:

```bash
GODOT_BIN=~/.local/bin/godot bash scripts/test.sh \
  -a test/integration/test_gate_t1_clearability.gd \
  -a test/integration/test_gate_t2_positional_depth.gd \
  -a test/integration/test_wavec_tactical_gates.gd
```

Gate T5's production save-envelope proof is separate:

```bash
GODOT_BIN=~/.local/bin/godot bash scripts/test.sh -a test/unit/test_combat_speech.gd
```

## Criterion 9 current machine evidence

The current Xvfb/WSL2 rendered populated-grid run completed with:

- `status: "ok"`, no harness errors;
- 600 post-settle samples after a 2,000 ms discard;
- battle HUD interactive in 355.566 ms;
- grid 8×4, 32 charged tiles, 3 allies, 2 enemies;
- draw-call p95 303;
- `TIME_PROCESS` p50 3.908 ms and p95 4.548 ms.

The report correctly declares `acceptance_evidence: false` and
`evidence_class: "provisional"`. Do not turn this into a pass or failure. The
reference-hardware runbook requires three valid rendered runs and uses the median of
their run-level p95 values against 16.67 ms.

Raw provisional report:
`reports/fr904-provisional/2026-08-28-codex-xvfb/run-1.json`.

The default field benchmark had drifted behind the mandatory deployment statechart.
`tools/performance_benchmark.gd` now traverses the ratified deployment events before
waiting for the battle HUD. Its runtime report is again `status: "ok"` with 600
samples and a 60.498 ms battle-event-to-interactive span in the current headless run.

## Stop condition

Region-content production remains paused. Criterion 6 and criterion 9 are not
satisfied by the current evidence. Run the outside-player packet and the declared
reference-hardware benchmark; preserve their raw evidence. Only after both pass may
Claude ratify Gate T and release M6/M7 content production.
