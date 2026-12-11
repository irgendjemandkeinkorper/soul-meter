# Ancestry Inheritances — racial kits for the twenty peoples

**Status:** RATIFIED 2026-12-02 for §1, §3, Dragons (NPC-only) and Giants (Goliath scale);
the other kits in §4 stay PROPOSAL (`docs/owner-decisions.md` item 53). Numbers are TUNABLE.
**Date:** 2026-12-01 · **Asked for in session:** "the unique races of the world and mechanical
characteristics that set them apart … kinda like the racial system in WoW, but focused on our
world, magic, lore, bonus and skill system."
**Owner choices made in session (2026-12-01):** all ~20 peoples get a kit; each kit is
**1 active + 3 passives**; Vael and Kes'reth pick a **culture** at creation that swaps one trait.

**Amends, if ratified:** Phase 0 D4 and PRD FR-701 ("1 mechanical inheritance, 1 dialogue-reactivity
package, 1 Wheel affinity nudge"). Every canon racial trait in vault
`systems/character-creation.md` §Races is kept. This doc adds to them; it does not replace them.
**Does not change:** the Chapter 1 playable roster (five: Vael, Kaan, Vaerin, Weftkin, Kes'reth).
The other fifteen kits are ruleset-complete. They become playable only when their art and a
chargen slot are ruled. The roster stays at five (item 53 d, ratified 2026-12-02).

Lore sources: `../dramgid-vault/peoples/*.md` (Origin, Traits & Alteration, Culture, The Waning),
`systems/character-creation.md`, `docs/ideas/deity-element-class-chart.md` (patron → element
columns). Skill meanings: dramgid-mono RFC-0004/0005 skill table.

---

## 1. The shape of a kit

WoW gives each race one active and a handful of passives. Here every people gets an
**Inheritance** in four parts, named for what the Weft wrote into them:

| Part | What it is | Budget (the anti-power-creep rule) |
|---|---|---|
| **Signature** (active) | One lore ability, **once per battle**. Costs **1 AP**, or **0 AP as a reaction** where marked. | Never deals damage by itself (the patron class owns damage). Most last "until your next turn." |
| **Blood** (skills) | One field skill **starts Trained** (`trained_skills`, the hook Weftkin already uses). Canon ±10 modifiers stay where the vault gives them. | One tier step. Every people owns a different skill. |
| **Pattern** (body + magic) | **Attunement:** one Wheel element whose workings get **−5 fizzle**. That is the FR-701 nudge, never a lock. Plus **one quirk** from how the Weft rewrote their body. | Quirk ≈ one Imposition round, 1 Breath a round, or 25% off one overreach. |
| **Kin** (world) | **Dialogue reactivity** (NPCs notice) plus **one** concrete hook: a **±10 reputation prior** (FR-702) or a field rule. | Priors sit under the ±15 band edge, so no one *starts* Warm or Cold. |

Leanings (attribute "nudges") stay informational, as ratified. No kit adds attribute points.

**Why attunement is fizzle-only.** `BattleActor.element_id` already feeds `ElementMatrix`.
On the *target* side that matrix halves damage from your own element (×0.5) and widens toward
the clash, with fizzle and Soul charges. That swing is far bigger than a "nudge," so party
actors stay **unattuned on the target side**. Ancestry attunement is a caster-side fizzle
discount only.

**Discord, defined for this doc.** Code has no separate "Discord condition" list. The canon
traits that name Discord (Kaan, Kes'reth) read it as the nine **Impositions** (Exposed,
Overgrown, Soaked, Weighted, Blinded, Decaying, Burning, Muted, Shocked). Ratified 2026-12-02
(item 53 e).

---

## 2. At a glance

| People | Attunement | Signature | Blood (Trained) | Kin hook | Ch1 |
|---|---|---|---|---|---|
| Vael *(Keepers / Marchers)* | none (−3 all) | Nole's Tense | +1 creation point | Hospice Chain / Solar Legature | ✅ |
| Kaan | Tham | Settle | Brace | Shattersteel Concord | ✅ |
| Vaerin | Sul | Greed for Truth | Recall | Circle of Readers | ✅ |
| Weftkin | Mozh | Palm to Soil | Sounding | Ssae-Seeders | ✅ |
| Kes'reth *(Mirror-Veil / Ash-Bound)* | Khash | Mirrored Scars / Cinder-Ink | Undertone | Ledger Party, Restoration −10 | ✅ |
| Ghorr | Khash | Hold the Door | Strain | Ironbrand Sentinels | |
| Fiel | Vekh | Way Through | Slip | Locksmirks | |
| Shimari | Luth | Give Before the Collection | Sway | Open Hand | |
| Orthos | Zhem | Double-Tap | Vantage | The Registry | |
| Lunari | Vel | Dreaming Growth | Wildlore | reactivity only | |
| Naolune | Luth | Light Under Water | Mending | Hospice Chain | |
| N'khalu | Zhem | Disbelieve | Unweave | reactivity only | |
| Snarlin | Vekh | Another Face | Falsetto | Worn Face | |
| Thysari | Sul | Moth to Flame | Ear | Widow-Watchers | |
| Velbrass | Khor | Purpose Upheld | chosen Purpose | chosen Origin Rite | |
| Zindari | Zhur | Stormstep | Wayfinding | Listening Heresy | |
| Khurnathi | Khor | The Mountain Answers | Vārum | Wayfare Menders | |
| Dwermo | Tham | Lay Up Stone | Varlore | held (patron open) | |
| Giants & Goliaths | Zhur | Old Rite | Devotion | Widow-Watchers | |
| Dragons | chosen | The Element's Duty | Bellow | above category | |

Each element is held by two peoples, except Mozh and Vel (one each). Vael have none, and a
Dragon chooses. Factions marked *live* below appear in Chapter 1 data today (Hospice Chain,
Shattersteel Concord, Ssae-Seeders, Ironbrand Sentinels, The Registry, Widow-Watchers, Wayfare
Menders). The rest are *dormant*: recorded at creation, felt when that faction appears.

---

## 3. The five Chapter 1 peoples

### Vael — the grief-keepers · leans Balanced · Haeren (Keepers) / Sulmae cult (Marchers)
*Seed: Nole, certainty about the past. The Weft's rewrite is temperamental, not anatomical:
the continent's baseline people.*

| Part | Name | Effect | Hook |
|---|---|---|---|
| Signature | **Nole's Tense** *(reaction)* | After one of your rolls fails (attack, fizzle, or skill check in battle), roll it again and keep the new result. | NEW reroll hook. Pattern exists in perk ops `redraw_lowest_once` / `draw_twice_keep_higher` |
| Blood | — | **+1 skill point at creation** (canon). | existing `creation_bonus_points` |
| Pattern | **Even Temper** | No attunement. **−3 fizzle on every element.** | NEW fizzle modifier |
| Kin — **Keepers** (Deivel Zeit) | **Name-Ledger** | **+10 Hospice Chain** *(live)*. Haeren clergy treat you as kin. You may record a fallen NPC's name in dialogue. | `Reputation.record(..., cause "ancestry")` |
| Kin — **Marchers** (Solmarch) | **The Held Course** | **+10 Solar Legature** *(dormant)*. You keep no ledger of the dead; Keepers read that as coldness. | same |

Culture swaps **Kin**. Lore line: "Both are grief. They differ only on whether to write it down."

### Kaan — the deep-time makers · leans Muster/Grit · Vicoar · Tweede, Grundvault
*Seed: Dieters, geological patience. Stone-fused bodies; the Waning "settles" them into rock.*

| Part | Name | Effect | Hook |
|---|---|---|---|
| Signature | **Settle** | Spend all remaining AP (min 1). Until your next turn: **+4 defense**, you **can't be moved**, and **no Imposition can be applied** to you. | NEW racial action; `apply_defining_effect(defense_delta)` |
| Blood | — | **Brace** (Composure) starts Trained. | `trained_skills` |
| Pattern | **Stone-Fused** · Tham | Canon "resistant to physical Discord": **Weighted and Burning end 1 round sooner** on you. Canon "vulnerable to Mozh-adjacent effects": **Decaying lasts 1 round longer**. | NEW Imposition duration modifier |
| Kin | **Craft-Courtesy** | **+10 Shattersteel Concord** *(live; the Tweede–Dom charter)*. Wintervast's emissaries may offer you the Preservation. | `Reputation.record` |

### Vaerin — the archivists · leans Reason/Intuition · Stuid · Pozor
*Seed: Reth, greed for truth. A destroyed record costs a Vaerin a year of life; their Soul
Gauge and the archive are entangled.*

| Part | Name | Effect | Hook |
|---|---|---|---|
| Signature | **Greed for Truth** | Reveal one enemy's attunement, resistances and weaknesses to the party. Your next attack on it this battle gets **+10 to-hit**. | existing `discovered_weakness_ids` / scan |
| Blood | — | **Recall** (History) starts Trained. | `trained_skills` |
| Pattern | **The Fading** · Sul | Canon: "access to the Fading resource regardless of class." You start with **3 Shelved Years** (max 5). Once per battle, when you overreach, **spend 1 Year instead of the Soul cost**. Shelving a written record you find (authored lore object, Recall success) adds 1 Year. | NEW per-character resource (serialized) |
| Kin | **What Have You Shelved?** | **+10 Circle of Readers** *(dormant)*. Archive NPCs ask what you've shelved, never your age. | `Reputation.record` |

### Weftkin — the grown · leans Intuition/Decorum · Vhorr (over Pazzah's depth) · Loamgate
*Seed: Iris, mycorrhizal communion. The youngest people; the Grafted elders are the Weft's
sensor grid.*

| Part | Name | Effect | Hook |
|---|---|---|---|
| Signature | **Palm to Soil** | Reveal hidden enemies, Aftertones and Discord signatures within 6 tiles. Until your next turn, **allies within 6 tiles can't be flanked**. | existing `discord_signatures_visible`; flank bonus |
| Blood | — | **Sounding** (Weft-Sensing) starts Trained (canon). | existing `trained_skills` |
| Pattern | **The Table** · Mozh | When any creature dies within 3 tiles of you, **regain 1 Breath** (once per round). "Everything is food for what comes next." | `_restore_breath` |
| Kin | **Present-Progressive** | **+10 Ssae-Seeders** *(live; the radical Weftkin faction reads you as kin, which is not the same as agreeing with them)*. You speak of the dead as "composting." | `Reputation.record` |

### Kes'reth — the horned later-arrivals · leans Decorum/Grit · Maiiam (Mirror-Veil) / Blidnisch (Ash-Bound)
*No crew seed; mass-emerged at Verleidenlot. Schismed in doctrine and, since the Facing-Away,
in body. Their true origin is a deliberate mystery. No line below hints at it.*

| Part | Name | Effect | Hook |
|---|---|---|---|
| Signature — **Mirror-Veil** (Vervulling) | **Mirrored Scars** *(reaction or 0 AP)* | Ratified. When an Imposition lands on you, or on your turn, **pay 10% max HP (min 3) to remove one Imposition** from yourself. The health-for-memory exchange. | NEW racial action |
| Signature — **Ash-Bound** (Karrn-Vash) | **Cinder-Ink** *(reaction)* | Names engraved so the Waning must *pry* them loose. When an enemy effect would **remove something from you** (a buff, an Aftertone, Breath, AP or Tempo), **prevent it** and pay 10% max HP (min 3). | NEW racial action |
| Blood | — | **Undertone** (Insight) starts Trained. | `trained_skills` |
| Pattern | **Heat-Blood** · Khash | **Burning deals half damage to you.** The birth-fire mark, read by the people themselves. | NEW Imposition damage modifier |
| Kin | **The Ledger of the Yoke** | **+10 Ledger Party, −10 The Restoration** *(both dormant; Deivel's normalizers vs. those who want the Dominion back)*. Haeren clergy meet you with penitent courtesy. Culture sets which city greets you as its own. | `Reputation.record` ×2 |

Culture swaps **Signature**. Lore line: the two cultures "diverge in *body*" (Vael diverge in
disposition). Keeping Mirror-Veil as a culture answers item 28 (e).

---

## 4. The other fifteen peoples

### Ghorr — the door-holders · leans Muster/Grit · Kero · Dom
*Seed: Strauss, wrath survived. Martial durability; Ironbrand brands slow Soul Gauge depletion.*

| Part | Name | Effect | Hook |
|---|---|---|---|
| Signature | **Hold the Door** | Choose an adjacent ally. Until your next turn, **the next attack aimed at them targets you instead**. | NEW redirect |
| Blood | — | **Strain** (Athletics) starts Trained. Canon: **bonus carry** and **−10 on Alacrity checks**. | `trained_skills`; NEW skill modifier; carry needs a grid-inventory rule |
| Pattern | **Scar-Banked** · Khash | Your **first overreach each battle costs 25% less Soul** (round down, min 1). | `_class_soul_cost` path |
| Kin | **Brutal Honesty** | **+10 Ironbrand Sentinels** *(live)*. **No Trial Council prior.** Dom rank is earned, never born. Dom NPCs read flattery as insult. | `Reputation.record` |

### Fiel — the unlocked · leans Alacrity/Reason · Fickah · Lefren
*Seed: Puer, certainty about the future. Glitch-thaumaturgy lives in reality's loose spots.*

| Part | Name | Effect | Hook |
|---|---|---|---|
| Signature | **Way Through** | Move up to 3 tiles **through occupied tiles**; remove Weighted from yourself. "Every lock has a way through." | grid `displace` |
| Blood | — | **Slip** (Sleight of Hand) starts Trained. Canon: **+10 vs relic-handling hazards**, **−10 on Muster checks**. | `trained_skills`; NEW skill modifier |
| Pattern | **Loose Spots** · Vekh | **Halve the Loom-zone fizzle penalty** on your workings (Skips, Feedback, the Hush). | `agreement_integrity` fizzle context |
| Kin | **Three Names** | **+10 Locksmirks** *(dormant)*. You may give any NPC a false name without a Falsetto check. | `Reputation.record`; dialogue tag |

### Shimari — the givers under the creditor · leans Reason/Decorum · Izhakel · Milinel
*Seed: Yungmi, envy turned into generosity. Their elemental register is unwritten seed
material, so this kit doesn't touch it.*

| Part | Name | Effect | Hook |
|---|---|---|---|
| Signature | **Give Before the Collection** | Give an ally within 3 tiles **Breath equal to your Decorum + 2**. You pay Breath equal to your Decorum. | `_restore_breath` |
| Blood | — | **Sway** (Persuasion) starts Trained. Canon "bonus to Lore and negotiation": **+10 Recall**. | `trained_skills`; NEW skill modifier |
| Pattern | **Unpayable Gift** · Luth | Breath you give to or restore on an ally **gains +1**. | `_restore_breath` |
| Kin | **Give First** | **+10 Open Hand** *(dormant)*. Milinel NPCs expect a gift and are unsettled by one given first. | `Reputation.record` |

### Orthos — the created, not born · leans Reason/Grit · Pazzah · Rennen
*Seed: Kalyi, the made frame. The double-tap heartbeat keeps the world's time; arrhythmia
reads as insolence.*

| Part | Name | Effect | Hook |
|---|---|---|---|
| Signature | **Double-Tap** *(reaction, end of your turn)* | **Bank up to 2 unspent AP**; start your next turn with them. Banked AP grants no unused-AP defense. | NEW AP carry (`ap_round_scheduler`) |
| Blood | — | **Vantage** (Tactics) starts Trained. | `trained_skills` |
| Pattern | **Steady Pulse** · Zhem | **Enemy effects can't lower your Tempo.** | `tempo` |
| Kin | **On Schedule** | **+10 The Registry** *(live)*. Orthos NPCs notice that you keep time. | `Reputation.record` |

### Lunari — growth that dreams · leans Intuition/Grit · Vhorr · Zwarten Bos
*Seed: Osse Vaal, altered, not erased. Body specifics are seed material.*

| Part | Name | Effect | Hook |
|---|---|---|---|
| Signature | **Dreaming Growth** | Root in place (can't move) until your next turn. At its start, **regain HP equal to 2 × Grit**. | NEW racial action; HP restore |
| Blood | — | **Wildlore** (Nature) starts Trained. | `trained_skills` |
| Pattern | **Rooted Dream** · Vel | **Overgrown has no penalty on you**; while Overgrown you get **+1 defense**. | NEW Imposition override |
| Kin | **The Fault-Line** | **Reactivity only.** The Ssae-Seeders *(live)* argue managed growth vs. the unbound Bloom with you. No prior, because which side the Lunari take is canon-open. | dialogue tag |

### Naolune — light under water · leans Intuition/Decorum · Haeren *(provisional)* · the rivers
*Seed: an unnamed crew member (a permanent hole in the record). Details are seed material.*

| Part | Name | Effect | Hook |
|---|---|---|---|
| Signature | **Light Under Water** | **Remove Blinded** from yourself and allies within 3 tiles; reveal hidden enemies within 3. | `light_field` |
| Blood | — | **Mending** (Medicine) starts Trained. | `trained_skills` |
| Pattern | **Submerged Glow** · Luth | **While Soaked, regain 1 Breath** at the start of your turn. | `_restore_breath` |
| Kin | **Passage-Keepers** | **+10 Hospice Chain** *(live; follows the provisional Haeren patron)*. | `Reputation.record` |

### N'khalu — logic wearing a body · leans Reason/Intuition · no patron · arriving
*Grown from ideological spores; eight-eyed and natively skeptical. Whether anyone suspects
their nature is a canon-open question, and no line here answers it.*

| Part | Name | Effect | Hook |
|---|---|---|---|
| Signature | **Disbelieve** *(reaction)* | When an enemy working targets you, **add +15 to its fizzle chance**. | `_fizzle_context` |
| Blood | — | **Unweave** (Investigation) starts Trained. | `trained_skills` |
| Pattern | **Verified Casting** · Zhem (the "Null Examiner" column) | **−5 fizzle** on workings aimed at a target whose weaknesses your party has revealed. | `discovered_weakness_ids` |
| Kin | **Credit Nothing** | **Reactivity only.** "How do you know?" dialogue options. No faction is lore-tied. | dialogue tag |

### Snarlin — the shape that survives · leans Alacrity/Decorum · Fickah · diaspora
*Shapeshifters; persecuted; tight clans. Base form is still open (item 28 d).*

| Part | Name | Effect | Hook |
|---|---|---|---|
| Signature | **Another Face** | Until you attack or cast, or the end of next round, **enemies more than 1 tile away can't target you**. | NEW targeting rule |
| Blood | — | **Falsetto** (Deception) starts Trained. | `trained_skills` |
| Pattern | **The Shape That Survives** · Vekh | **The first Injury** (called-shot wound) you'd take each battle **is negated**. | injury roll (`resolution.gd`) |
| Kin | **Worn Face** | At creation pick a second people. Strangers react to you as that people; anyone who knows you reacts as Snarlin. | dialogue tags |

### Thysari — the last light of a lost sky · leans Intuition/Alacrity · Widowed Tides *(provisional)*
*Moth-featured, light-drawn; lunar functions with no parent body left. Seed material.*

| Part | Name | Effect | Hook |
|---|---|---|---|
| Signature | **Moth to Flame** | Move to **any lit tile within 6** (light field or Burning). With no light in range, move 3. | `light_field`, `fire_field`, `displace` |
| Blood | — | **Ear** (Perception) starts Trained. | `trained_skills` |
| Pattern | **Orphaned Light** · Sul | Workings cast while you stand in light **cost 1 less Breath** (min 1). | breath cost path |
| Kin | **Moon-Rites** | **+10 Widow-Watchers** *(live; the vault calls the link "plausible")*. | `Reputation.record` |

### Velbrass — purpose, made flesh · leans follow your Purpose · the Term-Keepers
*Belief condensed at individual scale, possible only once sustained ritual existed.*

| Part | Name | Effect | Hook |
|---|---|---|---|
| Signature | **Purpose Upheld** *(reaction)* | After you fail a roll made with your **Purpose** skill, it succeeds instead. | NEW reroll hook |
| Blood | **Purpose** | At creation choose **any one field or Arms skill**: it starts Trained and is your Purpose. | `trained_skills` (chosen) |
| Pattern | **Formalized** · Khor | **−5 fizzle in high-integrity zones** (city Gauge-nets); **+5 in the Hush**. Their making depends on structured belief. | `agreement_integrity` |
| Kin | **Origin Rite** | At creation choose the institution you condensed from: **+10 with that faction**. | `Reputation.record` |

### Zindari — weather that decided to walk · leans Alacrity/Muster · Ofshütje vs. Widowed Tides (contested)
*Storm-born within the last century; a product of the Waning itself.*

| Part | Name | Effect | Hook |
|---|---|---|---|
| Signature | **Stormstep** | Move up to 3 tiles; **each tile you leave becomes Zhur-charged**. | `tile_state` charges |
| Blood | — | **Wayfinding** (Survival) starts Trained. | `trained_skills` |
| Pattern | **Weather-Made** · Zhur | **You can't be Shocked.** On a Zhur-charged tile your workings get **−5 fizzle**. | Imposition immunity; tile charge |
| Kin | **The Storm Hears** | **+10 Listening Heresy** *(dormant; "the storm has started to hear")*. | `Reputation.record` |

### Khurnathi — the mountain that answers · leans Muster/Decorum · Khor dragons *(provisional)* · near Verspch
*Highland seed people living the Giants' drum-and-shout weather culture at mortal scale.*

| Part | Name | Effect | Hook |
|---|---|---|---|
| Signature | **The Mountain Answers** | A shout: **push each adjacent enemy 1 tile**; allies within 4 tiles **gain +1 Tempo**. | grid `push`; `tempo` |
| Blood | — | **Vārum** (Performance) starts Trained. | `trained_skills` |
| Pattern | **Altitude** · Khor | **Your height bonus to hit is doubled.** | `height_mod_per_step` |
| Kin | **Trail-Song** | **+10 Wayfare Menders** *(live; Verspch's walking, singing trail-elders)*. | `Reputation.record` |

### Dwermo — coral of stone · leans Grit/Reason · patron **OPEN** · the deep places
*Beetlefolk makers who grow stone the way coral grows reef. Patron is a canon-open question.*

| Part | Name | Effect | Hook |
|---|---|---|---|
| Signature | **Lay Up Stone** | Raise **half cover** on one adjacent tile for the rest of the battle. | NEW cover creation (Tham's canon Rule-Bend; no cover API found in code) |
| Blood | — | **Varlore** (Arcana) starts Trained. PROVISIONAL: the lore of accretive making. | `trained_skills` |
| Pattern | **Accretion** · Tham | Each round you end **without moving**, **+1 defense** (max +3; resets when you move). | `defense_delta` |
| Kin | *held* | **No faction prior until the patron is ruled.** Any choice would answer the open question. | — |

### Giants & Goliaths — memory older than the count · leans Grit/Reason · Ofshütje · Verspch
*An elder people outside the seed system; they alone miss the three moons first-hand.
Playable form: Goliath scale (item 53 d).*

| Part | Name | Effect | Hook |
|---|---|---|---|
| Signature | **Old Rite** | **Remove one Imposition from each ally within 3 tiles** (not yourself). The rites everyone else forgot the reason for. | NEW Imposition cleanse |
| Blood | — | **Devotion** (Religion) starts Trained. | `trained_skills` |
| Pattern | **Immodest Scale** · Zhur | **+6 max HP** (one Grit's worth, HP only). **−10 Tread** (Stealth). | `max_hp`; NEW skill modifier |
| Kin | **Guest-Right** | **+10 Widow-Watchers** *(live; the old Giant strand)*. Hurrying a Giant elder in dialogue costs you. | `Reputation.record` |

### Dragons — element given a will and a duty · leans by element · will-fed
*Not a seeded people. "A few dozen per element worldwide." **NPC-only** (item 53 c, ratified 2026-12-02).
This kit is written so dragon encounters and the Wingward College have rules to read.*

| Part | Name | Effect | Hook |
|---|---|---|---|
| Signature | **The Element's Duty** | Your element's Rule-Bend fires without a working (e.g. Luth restores Breath, Sul reveals). | element Rule-Bends |
| Blood | — | **Bellow** (Intimidation) starts Trained. | `trained_skills` |
| Pattern | **Will-Fed** · chosen element | Overreach **never touches the Soul Meter**. You **can never cast your element's clash opposite**. | `_pays_soul`; clash pairs |
| Kin | **Above Category** | No priors. Ancestry reactivity is replaced by awe or terror; only the Wingward College speaks to you as an equal. | dialogue tag |

---

## 4a. Build status (branch `claude/ancestry-kits`)

**Step 1 of 4, data and passives — built 2026-12-02.**

- Kit table: `globals/ancestry/ancestry_kits.gd` (`AncestryKits`). Cultures: `ChargenData.CULTURES`.
- Members carry `ancestry_id` and `culture_id`. A save from before them reads both out of `race`
  and gains its people's Blood skill. The authored recruits get theirs the same way.
- Blood: Kaan Brace, Vaerin Recall, Kes'reth Undertone (Weftkin Sounding and Vael's point were
  already live).
- Pattern: the attunement fizzle relief (forecast and commit), Kaan's shorter Burning,
  Kes'reth's half Burning damage (rounded down, at least 1), Weftkin's The Table.
- Kin: written once, through `Reputation.record`, when the player character is created. A
  custom recruit's people move no standing.

**Step 2 of 4, the Signatures — built 2026-12-02.**

- Six commands (`data/combat/actions/80_*.tres` to `85_*.tres`), each with
  `CombatAction.ancestry_signature`. Only the people (and culture) that owns one sees it; the
  bar files it as "not in kit" for everyone else and gives it its own slot. Once a battle.
- Nole's Tense, Cinder-Ink: readied for 0 AP on your turn, then fire by themselves (item 53 f).
  Nole's Tense rolls a failed fizzle or to-hit roll again (`Resolution`, `reroll_failure`).
  Cinder-Ink keeps a Guard from Unseat, an Aftertone or Tempo a foe's working strips, and pays
  10% of maximum HP (at least 3); it does not fire if the price would kill.
- Settle: spends every AP; +4 defense, no shove or pull, no Imposition (Burning, Soaked,
  Blinded, Exposed are refused) until the Kaan's next turn.
- Under charge time (every field fight), each action ends the turn. Settle then costs the
  most an action can (60 charge), and the 0 AP Signatures cost no charge and keep the turn
  (item 53 j).
- Greed for Truth: the weakness scan plus a signature read on one enemy in sight; the
  Vaerin's next attack on it gets +10 to-hit (a named term in the forecast).
- Palm to Soil: tears the Veil and reads the signature of every enemy within 6; until the
  Weftkin's next turn, an ally within 6 reads as "front" to any attacker (no flank, no Open Seam).
- Mirrored Scars: 0 AP on your turn; pays 10% of maximum HP (at least 3) to remove one
  Imposition, Burning first (item 53 g).
- The Fading: `PartyMember.shelved_years` (saved; a Vaerin starts with 3, at most 5). The
  first overreach of a battle is paid with a Year instead of Soul (item 53 h).
- Mid-battle saves keep every Signature state under `__ancestry__`; Settle's defense is
  re-derived on restore, never saved twice.
- Radii in tiles go through `GridMetric.reach` (on hexes, 6 tiles is 12 hexes). The Table now
  does the same.

**Step 3 of 4, chargen and the sheet — built 2026-12-02.**

- Origin tab: a Vael or Kes'reth gets a CULTURE row (Keepers or Marchers; Mirror-Veil or
  Ash-Bound) with a one-line summary from the vault. Picking a people sets its first culture.
- The plate under the people's art lists the Inheritance: Signature, Blood, Pattern, Kin
  (`AncestryKits.inheritance_lines`). It fits at 1920x1080 and 1366x768.
- The identity line and the member's `race` use the culture's spelling ("Ash-Bound Kes'reth").
- The character sheet shows the same four rows under Attributes, and a Vaerin's Shelved Years
  ("Shelved Years: 3 / 5"). A people with no ratified kit shows no Inheritance section.
- The Kes'reth row is now "Kes'reth"; the randomizer matches likenesses by people, so an
  Ash-Bound roll still draws a Kes'reth likeness.

**The companions' kits — built 2026-12-06 (branch `claude/companion-kits`).**

Ratified 2026-12-06 in item 53 (`docs/owner-decisions.md` §5): Wyneth (Ghorr), Korrath
(Orthos) and Maura (Snarlin) carry their people's Signature, Blood and Pattern. **Kin is the
player character's alone:** a companion writes no prior, and the sheet shows a companion no Kin
row (`inheritance_lines(..., with_kin)`).

- Kit rows `ghorr`, `orthos`, `snarlin` in `AncestryKits.KITS`. Their peoples have no chargen
  row, so the Blood lives in the kit row (`blood`): Ghorr Strain, Orthos Vantage, Snarlin
  Falsetto. A member loaded from a save gains its Blood too, so a companion saved before
  2026-12-06 is not left without it.
- Attunement −5 fizzle: Khash (Ghorr), Zhem (Orthos), Vekh (Snarlin).
- Ghorr −10 on Alacrity checks: `AncestryKits.check_modifier`, added in `SkillCheck.preview`.
- **Hold the Door** (`86_hold_the_door.tres`, 1 AP): an adjacent ally (never the Ghorr). Until
  the Ghorr's next turn, the next weapon attack a foe aims at that ally lands on the Ghorr. The
  scripted strike, a class-kit enemy's attack and a read intent all show and resolve it on the
  Ghorr.
- **Double-Tap** (`87_double_tap.tres`, a 0 AP reaction): under charge time the Orthos's next
  turn comes 30 charge sooner (`TurnScheduler.hasten`; charge time only, PROVISIONAL reading of
  the 2026-12-06 ruling). The forecast names the charge the commit gives.
- **Another Face** (`88_another_face.tres`, 1 AP): until the Snarlin attacks or casts, or the
  round after this one ends, a foe more than 1 tile away cannot target it. The refusal names
  Another Face and the distance. Area effects that land on it without targeting it still do.
- **Scar-Banked:** the first overreach each battle costs 25% less Soul, rounded down, at least
  1 (`Resolution.discounted_overreach`, forecast and commit).
- **Steady Pulse:** a foe's effect cannot lower the Orthos's Tempo (a friend's still can).
- **The Shape That Survives:** the first Injury each battle is negated where the resolution
  is finalized, so the injury forecast shows "negated" too.
- Mid-battle saves keep the door, the face, and the once-a-battle Scar-Banked and Shape flags
  under `__ancestry__`.

**Not built yet:**

- Ghorr bonus carry. It needs a grid-inventory carry rule nobody has ruled.
- Double-Tap in the AP round economy (banking 2 AP). Chapter 1 runs charge time; in rounds the
  command is refused with its reason.
- Snarlin Worn Face (player-character Kin; no companion gets it, and the Snarlin look is art).
- Gaining a Shelved Year from a written record (Recall success on an authored lore object).
- Nole's Tense on the Defining Strike's skill check (it covers to-hit and fizzle rolls).
- The reaction half of Mirrored Scars ("when an Imposition lands on you").
- Kaan's Weighted and Decaying rows. Combat applies neither Imposition yet; the rows take
  effect when those Impositions are built.
- Step 4: Dom reactivity.

**Found while building:**

- Three Chapter 1 companions were of peoples with no ratified kit: Wyneth (Ghorr), Korrath
  (Orthos) and Maura (Snarlin). Asked in item 53; ruled and built 2026-12-06 (above).
- A cell working (Firebreak and the other cell-targeted cards) read the Signature terms but
  never spent them: a Vaerin's Shelved Year paid every such overreach, and a readied Nole's
  Tense rolled every such fizzle again. Fixed 2026-12-06: a cell working spends them as a
  strike does, and Scar-Banked with them.
- Ash-Bound Kes'reth have no chargen likeness. The randomizer gives them a Mirror-Veil one.
  The Origin plate also shows the one Kes'reth image (a Mirror-Veil city) for both cultures.
  Art belongs to item 28.

## 5. New plumbing this needs

Already usable: `trained_skills`, `creation_bonus_points`, `apply_defining_effect`,
`discovered_weakness_ids`, `_restore_breath`, `Reputation.record`, grid `push`/`displace`,
`light_field`, `tile_state` charges, `tempo`, `agreement_integrity`, height and injury rolls.

New, smallest first:

1. **Ancestry rows grow** (`ChargenData.ANCESTRIES`): `culture_ids`, `attunement`, `signature`,
   `skill_modifiers`, `pattern_op`, `kin_priors`. Same const-table pattern as today.
2. **PartyMember fields** `culture_id` and `fading_years`, in `to_dict`/`from_dict`, with a save
   migration (default empty / 0, so old saves load unchanged).
3. **Check and fizzle modifiers:** `skill_modifiers` read in `SkillCheck`, and the attunement
   discount in `_fizzle_context`.
4. **One racial action per BattleActor**, once per battle (BattleActor is per battle, so the
   used flag resets for free), shown on the combat icon bar. Five Chapter 1 signatures first.
5. **Kin at creation:** priors written through `Reputation.record(actor, faction, ±10,
   "ancestry:<id>")`. Dialogue conditions read `ancestry` / `culture`.

Combat-specific new rules, needed only by later peoples: redirect (Ghorr), AP banking (Orthos),
targeting restriction (Snarlin), cover creation (Dwermo), Imposition duration and damage
modifiers (Kaan, Kes'reth, Lunari, Zindari), grid-inventory carry (Ghorr).

**Size for the Chapter 1 five:** about 4–5 working sessions. Data and passives take 1. The
five signatures take 1–2. The chargen culture picker and sheet display take 1. Dialogue tags
plus 2–3 reactivity beats per people in Dom take 1. The other fifteen wait on art and roster
rulings, not code.

## 6. Balance notes

- Every canon trait is kept, including the two with penalties (Ghorr −10 Alacrity, Fiel −10
  Muster). Both also carry extra canon upsides (carry; relic hazards).
- Kin is uneven in Chapter 1. Vael Keepers, Kaan, Weftkin, Ghorr, Orthos, Naolune, Thysari,
  Khurnathi and Giants get a *live* prior. Vael Marchers, Vaerin, Kes'reth, Fiel, Shimari and
  Zindari get dormant ones. Lunari, N'khalu and Dwermo get reactivity only, because the lore
  names no faction. Snarlin and Velbrass get special rules.
- All numbers are **TUNABLE** (Phase 0 convention). Playtesting may move them without
  re-ratification; the shape of each kit may not move.
