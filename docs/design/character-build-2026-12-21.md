# Character build: traits, tag skills, a shared perk pool, Doctrine skill points (2026-12-21)

**Status:** RULED in shape (owner, 2026-12-21, in session, multiple choice). Every number below is
PROVISIONAL, set by Claude to match the shape, and tunable. Every new player-facing string is
DRAFT for owner review.
**Why:** the owner is steering the game toward an old-CRPG build feel: picks with real costs,
skills that are *yours*, and perks that change how you play. Today a character has no traits,
background skills are fixed, perks are class-only, and Doctrine does almost nothing
(`docs/design/calling-and-measures-2026-11-25.md` §1; owner item 51 (f)).

## 1. Rulings (owner, 2026-12-21)

| Question | Answer |
|---|---|
| Traits | **Yes**: 0–2 optional picks at creation. Each has a real upside and a real downside and is drawn from the world. Ten kept, two cut (Lip-Listener, Debt-Born). |
| Tag skills | **Background 2 + 1 free**: the background's two Trained skills stay, the player adds one free pick, and tagged skills cost half to raise. (The owner chose this over "pick 3 yourself".) |
| Perks | **Class + general pool**: at levels 2, 4 and 6 the pick is from the class perks *or* a shared pool. Each shared perk has stat or skill requirements. All twelve proposed shared perks kept. |
| Skill points | **Doctrine adds points**: 3 per level plus a Doctrine bonus. |

## 2. Traits (0–2 at creation)

Picked on the ORIGIN tab, beside the background. A trait is permanent for the chapter. The
Mirror Rewriting (D5) does not refund it.

| Trait | Upside | Downside |
|---|---|---|
| Company Brat | +1 damage on a weapon hit while another party member stands beside the same target | Barter prices 10% worse, buying and selling |
| Quiet Ears | Immune to Muted | −15 on Sway and Bellow |
| Lean Years | +1 charge speed (turns come sooner) | −6 max HP |
| Heavy Hand | +2 damage on weapon hits | Aimed attacks take 10 more accuracy penalty |
| Deep Breath | +3 max Breath | +5 fizzle |
| Oath-Kept | Positive Karma gains ×1.5 | −20 on Falsetto (deception, RFC-0004) |
| Thin-Souled | Spells cost 1 less Breath (never below 1) | Soul from acts of Agreement is halved (rounded down) |
| Grave-Patient | +15 Tread | Starts every fight with 20 less charge (acts later) |
| Hard Name | +15 Bellow | −15 Sway |
| Light Fingers | +15 Slip | A caught Slip attempt costs double the Reputation |

Skill figures are percentage points on the skill's effective chance and are applied before the
95% cap. A trait never stacks with itself.

## 3. Tag skills

- The background's two Trained skills are tagged. The player tags **one more** field or arms
  skill of their choice. Tone skills cannot be tagged: tones follow the class and SR9.
- A tagged skill costs **half** per +5% step, rounded up (bands 1 / 2 / 3 become 1 / 1 / 2).
- The ORIGIN tab shows the free pick; the sheet and the skill screen mark tagged rows **TAG**.

## 4. Skill points per level

`points = 3 + max(0, Doctrine − 3)`: 3 at Doctrine 1–3, 4 at Doctrine 4, 5 at Doctrine 5. An
uninvested build keeps today's numbers, as the patron measures do (`calling-and-measures` §2).
Authored companions read Doctrine 0 until item 69/80's attributes land, so they keep 3.

## 5. The shared perk pool (levels 2, 4, 6; each perk once)

The level-up perk pick shows two lists, **CLASS** and **GENERAL**. A general perk whose
requirements are not met shows dimmed, with its reason, the same as an earnable dialogue lock
(owner, 2026-11-01).

| Perk | Requires | Effect |
|---|---|---|
| Steady Aim | Alacrity 4, Keen or Loose 50% | Aimed attacks take 5 less accuracy penalty |
| Bonebreaker | Muster 4 | Aimed hits' injury chance +15 |
| Hard to Kill | Grit 4, Brace 40% | Once per fight, a blow that would down you leaves you at 1 HP |
| Grim Resolve | Doctrine 4 | Once per fight, the first Muted or Weighted that would land on you does not |
| Haggler | Decorum 3, Sway 40% | Barter prices 10% better |
| Silver Tongue | Sway 50% | Once per conversation, retry one failed Sway check |
| Roadwise | Wayfinding 40% | +20 on the journey check to slip past an encounter (the #607 check) |
| Ear for Trouble | Ear 40% | An ambush never catches the party unaware: the party acts first |
| Field Mender | Mending 50% | Once per in-game day, treat one injury anywhere, no healer needed |
| Scavenger's Eye | Unweave 40% | One extra roll on a container's loot and on battle spoils |
| Lore-Hoarder | Recall 50% | The first fight against a creature type marks its defining weaknesses discovered, as Sacred Clarity's scan does |
| Quiet Step | Tread 50% | Wandering enemies notice the party from 25% closer |

Party-level effects (Roadwise, Ear for Trouble, Quiet Step, Scavenger's Eye) apply when any
member in the active party holds the perk. They do not stack.

## 6. Engineering notes

- Save: `traits` and `tagged_skills` on `PartyMember` are additive, with empty defaults. An old
  save loads with no traits and with its background's two skills tagged. General perks use the
  existing perk record.
- Every effect reads through an existing seam: skill effective chance, `CombatRules` damage and
  aim terms, `breath_max`, fizzle, `ct_speed`, the barter price path, the Reputation write
  methods (never a direct ledger edit), Karma, the injury apply path, the Soul write for acts of
  Agreement.
- Data lives with the rest of chargen and perk data. Pandora-owned data is regenerated with the
  documented tools, never hand-edited in `data/generated/*`.
- RANDOMIZE, QUICK START and SUGGEST pick no traits, and tag the background's suggestion.

## 7. Not decided here

Trait and perk icons (art lane); trait flavour text beyond the one-line DRAFT descriptions;
whether Chapter 2 adds more traits.
