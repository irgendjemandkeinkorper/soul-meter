# UI frame: "Iron Post" (2026-12-21)

**Status:** RULED (owner, 2026-12-21, in session, multiple choice). The owner picked Direction A
of three mockups: https://claude.ai/artifact/C2NookibNYLXNAhmyJ48cJ (B "Reliquary" and C
"Field Ledger" were not chosen). Pixel values below are PROVISIONAL, taken from that mockup at
the 1920×1080 design frame.
**Why:** the owner wants the old-CRPG feel: a heavy console bolted to the bottom of the screen, a
running message log you read every turn, and big framed talking heads. Today's panels are thin
(see `docs/qa/combat-one-bar-2026-11-01/` and `docs/qa/hub-portraits-2026-11-09/`).

## 1. The look

- **Frame:** thick raised iron. A 14 px bevel (IRON_3 → IRON_1 → IRON_0, gradient bevel, not
  radius), 16 px 45° notched corners, a square rivet (IRON_2, VOID_1 rim) inset at each corner.
  Inside the bevel, a STONE_0 plate with an inset shadow.
- **Wells:** text the player reads (the dialogue line, the message log) sits in a VOID_0 well,
  sunk into the plate (inset shadow, a 1 px IRON_0 inner rule).
- **Bronze:** one bronze element per screen, unchanged rule. The combat bar's 2 px bronze top
  rule stays and END TURN is the bronze button; dialogue has no bronze.
- **Type, colour and states:** unchanged DS rules (Cinzel labels, Cormorant body, Fira Code for
  numbers only, cinder = damage, mote = Breath, violet = selection, 42% disabled).

## 2. Dialogue panel

- A **240 px framed portrait** (10 px iron bevel), name in Cinzel and role in italic beneath it.
  It replaces today's wide portrait card with a small image.
- The speaker's line in a well at 28 px Cormorant.
- **Numbered replies** `1.`–`9.` (Fira Code numerals), selectable with the number keys as well as
  the mouse. A skill check shows a chip `SWAY 45%` before the line, iron-ruled; a concealed check
  shows the chip without odds (owner, 2026-12-21, #713). An earnable locked reply keeps today's
  42% and reason; hidden locks stay hidden.

## 3. Combat bar

Left to right, as today, with SoulGauge rightmost:

1. Active member's framed portrait (150 px) and name.
2. HP, Breath (meters in sunk channels), charge, and the worst injury in cinder.
3. **The message log, now the widest column** (flexible, min 640 px): the last six lines in a
   VOID_0 well, oldest dimmest (ASH_FAINT → PARCHMENT), damage numbers in cinder, scrollable back
   through the fight. It reads the existing log feed; no new log events are invented here.
4. Action slots (64 px iron buttons, 3 × 2), MORE stays.
5. END TURN (bronze), then SoulGauge.

The field HUD bar takes the same frame and portraits; its content does not change.

## 4. Engineering notes

- New look = theme type variations and DS tokens in `ui/theme/ds.gd` and
  `ui/theme/theme_builder.gd` (e.g. `IronFramePanel`, `IronWell`, `IronPortraitFrame`,
  `IronRivet`, `CheckChip`). No per-node overrides. Rivets are a reusable scene or StyleBox
  layer, not a texture, unless the art lane supplies one.
- Keep node paths and `uid://` references of `combat_bar.gd`, `dialogue_balloon.tscn` and the HUD
  regions where tests reach them; widen the existing `LogColumn` rather than adding a second log.
- Number-key reply selection must not collide with existing bindings; a combat hotkey wins only
  in combat.
- Verify with rendered frames at 1920×1080 and 1366×768 (combat, dialogue with a check and a
  locked reply, the field HUD), saved under `docs/qa/`.

## 5. Not decided here

Texture art for iron (Codex art lane, optional), sound on hover/press, and whether menus (pause,
inventory, sheet) take the full frame or a lighter one. Ask before extending the frame to them.
