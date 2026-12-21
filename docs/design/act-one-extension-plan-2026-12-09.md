# Act I extension plan: a longer main quest (owner item 77)

**Status:** DRAFT for owner review. No prose, data or code yet. Owner item 77, answered
2026-12-09 (`a, 6h yes`): extend the main quest first, and plan to the ratified 6 h
critical-path line. Every new beat below comes from a vault hook, cited. Its player-facing text
will be PROVISIONAL and canon-reviewed when it is written.

**Built from:** `docs/act-one-beat-sheet.md` (the Act I spine and its guardrails),
`docs/status/content-hours-2026-12-09.md` (the gap and the unit times used here),
`docs/roadmap-2026-10-30.md` Phase 5, and the vault. The vault sources are `cities/dom.md`,
`characters/themka-gaath.md`, `characters/branek-coiljaw.md`, `factions/trial-council.md`,
`factions/iron-companies.md`, `factions/ironbrand-sentinels.md`, `factions/kord-rite.md`,
`locations/the-long-verge.md`, `locations/kesselford.md`, `locations/hollowmere.md`,
`locations/ashlaren.md` and `canon/open-questions.md`.

## 1. The gap

- **The critical path today** is 0.9–3.6 h (midpoint 2.2 h), by the bottom-up model. No timed
  run exists.
- **The line** is 6 h (R8 `hold`, confirmed 2026-12-09).
- **Phase 5 as planned** adds +0.2–0.8 h to the critical path, and leaves 1.6–4.9 h uncovered.
- **Main-quest content today:** three main quests, three mandatory fights (each over by round
  3–4) and one conversation (the Unanswered Roar). Four of the eight exterior maps (the Long
  Verge, Kesselford, Ashlaren, Hollowmere) are not on the critical path at all.

## 2. Rules this plan keeps

1. **Extend the spine; do not build a second main quest.** This is the beat sheet's §0 finding,
   and it still holds. New beats sit between the existing ones and read back their rulings.
2. **Reuse what is built.** No new exterior map. The beats use the four unused maps, Dom's
   existing interiors (the Council Chamber, the Garrison Yard, the Iron Companies hall) and the
   eight existing routes, `long_verge-kesselford` included.
3. **No new mandatory fight beyond R14's three.** The Hollowmere set-piece is the third, already
   planned in Phase 5. Any other fight a beat offers has a talk, Tread or Soul route.
4. **No Soul cost on any new choice** in this pass, so item 75's R3 band (40–46) holds. Any
   Agreement or Paradox weight a beat wants is sized against R3 first.
5. **No canon resolution.** §5 lists what each beat must not say.

## 3. The spine, old and new

| # | Beat | Where | Status |
|---|---|---|---|
| 1 | The Trial | Lower Trial Hall | built |
| 2 | The Council's Charge | Dom, Themka Gaath | built |
| 3 | The Field Debt | Dom, Coiljaw | built |
| 4 | The Broken Muster | Dorthkor Road (vanguard, the Dead Muster) | built, set-piece 1 |
| 5 | Dom's Ruling | Dom, Coiljaw | built; today the chapter-complete screen opens here |
| **N1** | **The Column** | **The Long Verge** | new |
| **N2** | **The Wound-Watch** | **Dom, the Jawbrace and the chasm-edge** | new |
| **N3** | **The Petition** | **Dom: Council Chamber and three benches** | new |
| 6 | The Deep Trial | Wound Lip, the Empty Post | built, set-piece 2 |
| 7 | The Unanswered Roar, **with N4 The Measure carried out** | Dom → **Long Verge → Kesselford → Hollowmere** → Dom | conversation built; **the journey and set-piece 3 are new** |
| — | Act II hook | Dom, Gaath | built |

**Finding: the chapter-complete screen fires at beat 5.** `ChapterOneProgress.awaiting_recap()`
is true as soon as `chapter_one_resolution` is set, so the recap opens after the Broken Muster
ruling. The Deep Trial and the Roar come after it. The beat sheet makes the Roar "structurally
Act I's closer", so the extended chapter should end there. That would move the recap later than
Gate T-6's protocol expects (question 2).

## 4. The new beats

Hours use the content-hours unit times: leg 0.5–1.5 min; ambush prompt 0.5–1 min avoided or 3–8
fought; field map 3–8 min; interior 0.5–1.5 min; 200 wpm (×1.5 for choosing); set-piece of 4+
rounds 6–15 min. Highs compound, so the high end is an outer bound.

### N1. The Column (the Long Verge)

- **Canon hook:**
  - The callings have moved on to *current* Company rolls, in marching order. They reach the
    Third Bloodbellows: "four hundred living soldiers hearing their own names"
    (`iron-companies.md`).
  - The Long Verge is "marched by Iron Company columns". Its mile-cairns "mark reliability
    instead of distance — and have been migrating toward Dom" (`the-long-verge.md`).
- **Staging choice, which needs approval:** the Third Bloodbellows' column is on the Long Verge,
  marching to Dom. The gazetteer does not place them (question 3).
- **Giver:** Coiljaw, after Dom's Ruling. He carries the Iron Companies' blood-debt into
  doctrine, and the Muster's Bloodbellow answered a *living* name.
- **The player:** goes out on the Verge and finds the column at a cairn that has moved. They
  meet the vault's existing Long Verge people: the sergeant, the paymaster, the recruit, the old
  soldier and the cairn warden. Then they decide what the column carries into Dom.
- **Outcomes (three, PROVISIONAL):**
  - The column marches on to Dom.
  - It halts at the cairns.
  - It sends its roll ahead and stays out.
  - Each writes Iron Companies ledger events and a flag that N2 reads.
- **Fight:** none required. The route's ambush (0–1 prompt each way) stays bypassable.
- **Hours:** +0.2–0.75. **Prose:** 10–14 blocks.

### N2. The Wound-Watch (Dom)

- **Canon hook:**
  - "The Wound-Watch's casualty ledger is no longer small." The High Warlord must decide
    whether to forbid Dom's soldiers the chasm-lip (`themka-gaath.md`).
  - The voices call the names of the living, in muster-roll order. Those who answer leave
    their armor cleaned on the ledges (`dom.md`).
- **Giver:** Gaath. The Jawbrace and the chasm-edge are under his direct ward.
- **The player:** stands one watch while the callings come. If N1's column came to Dom, the
  names are theirs. Three callings, three choices: hold the soldier (Sway), restrain them
  (Might or Tread), or let them go. Each fails forward.
- **Outcomes:** how many the watch lost. This writes a flag, with Wound-Watch and Iron Companies
  events, and N3 reads it.
- **Fight:** none. **Hours:** +0.13–0.33. **Prose:** 10–14 blocks.

### N3. The Petition (Dom)

- **Canon hook:**
  - "Branek petitions the Council for the first sanctioned descent in Dom's history"
    (`branek-coiljaw.md`).
  - The Council is "fracturing three ways — Contract Party, Debt Party, Wound-First"
    (`themka-gaath.md`).
  - "The Kord Rite offers to guide them" (`branek-coiljaw.md`).
- **The player:** canvasses the three parties before the session. Coiljaw speaks for the Debt
  Party; the other two have no named canon speaker (question 4). The player brings what they
  hold: the Muster ruling, the column, the watch. Then they speak at the session, with Gaath
  presiding.
- **Outcomes:** the petition always passes, because the Deep Trial is on the critical path.
  What the canvass changes is *on whose terms* it passes, written as ledger events:
  - which party backs it;
  - whether the Kord Rite's offer to guide is taken;
  - one read-back line inside the Deep Trial.
- **Fight:** none. **Hours:** +0.2–0.5. **Prose:** 18–22 blocks.

### N4. The Measure carried out (inside the Unanswered Roar)

- **Canon hook:**
  - Gaath wants "a fourth number from someone who owes none of them anything"
    (beat sheet §3).
  - Hollowmere reads "lower than anything near Dom". The Menders' instruments file it "below
    every reading in the Dom country", and its Mender files the Agreement reading
    (`hollowmere.md`).
  - The Long Verge cairns mark reliability and migrate toward Dom (`the-long-verge.md`).
  - Kesselford's river "now rises on no rain" (`kesselford.md`).
- **The player:** takes the Roar's measure in Dom, as built. To vouch for the number, they carry
  it out along the Menders' road and set it beside three readings:
  - the Long Verge cairn record;
  - Kesselford's ford register;
  - Hollowmere's filed reading and the Watcher's daily sentence.

  Each reading is one scene and one fail-forward check. **Hollowmere hosts set-piece 3.** R14
  approved the set-piece, but the roadmap left its bridge to the Roar for owner approval; N4 is
  that bridge, and question 1 covers it. This puts the set-piece on the critical path. Gaath's ruling (beat C,
  as built) then reads which readings the player holds and whether they are certain.
- **Route:** Dom → Long Verge → Kesselford → Dom → Dorthkor Road → Hollowmere and back. That is
  7 legs and 2–9 ambush prompts.
- **Hours:** +0.5–2.4. Most of the spread is in the ambushes. **Prose:** 15–20 blocks, plus
  Phase 5's 8–12 for the set-piece.

## 5. What each beat must not say

- **All beats:**
  - Never name Maiiam, Rhea or the Waning as the cause. Act I establishes the pattern and
    leaves its name for Act II (beat sheet §3).
  - Never say what calls from the Hush, or what "remembers them perfectly".
  - No descent past the first ledge.
- **N1:** the cairns move toward Dom on screen. No one explains why.
- **N2:** the callings are heard. The ones who go are not followed.
- **N3:**
  - The Rite "has apparently been down there". The offer is surfaced; what the Rite found is
    never confirmed.
  - The session rules on the descent only. Whether the Council *can* forbid its soldiers the
    chasm-lip stays open (a vault open thread).
- **N4:** the readings show a gradient. Hollowmere stays placed directionally, with no named
  front line.
- **Not in this plan:** the Restoration's offer of the captive Taubstummer. It is a canon hook
  (Gaath, Coiljaw, the Council), but it brings in a new faction and an open question, "whether
  the Council hears him". I recommend holding it for Act II (question 5).
- **Named NPCs:** only the vault's existing characters. Any new named speaker needs a vault
  proposal first.

## 6. Does it reach 6 h?

| | Critical path |
|---|---|
| Today | 0.9–3.6 h |
| N1–N4 | +1.0–4.0 h |
| Phase 5 items not inside N4 (item 45(b) set-piece length) | +0.05–0.13 h |
| **After** | **1.9–7.8 h (midpoint 4.9 h)** |

**The four beats reach 6 h only in the slower half of the range.** At the midpoint they leave
about 1.1 h. Two honest ways to close it:

1. **Measure before sizing further.** Build Phase 5 item 4 (the session clock) first. Then time
   the T-6 sessions and one full internal run. The model's 2.2 h is a guess with a ×4 spread, and
   a measured baseline settles whether N1–N4 are enough.
2. **Optional fifth reading in N4:** Ashlaren's weighing-bell "has started sounding flat"
   (`ashlaren.md`). It adds +0.15–0.6 h. It risks being a fourth reading of the same kind;
   the PRD counts repetition against density.

More ambush fights would raise the high end. That is repetition, so it is not offered.

## 7. Cost

| Item | Estimate (PROVISIONAL) |
|---|---|
| Prose | 53–70 normalized blocks for N1–N4 (Phase 5 rates them at about 5 lines each: roughly 270–350 lines, about 3,700–4,900 words), plus the Hollowmere set-piece already counted in Phase 5 |
| Code and data | New `ChapterOneProgress` stages between `COMPLETE` and `DEEP_TRIAL_OFFER`; three new main-quest resources (N1–N3) and N4's objectives on the Roar; flags and read-backs; the recap moved to the Roar if question 2 is yes |
| Encounters | Set-piece 3 only (already in Phase 5) |
| Tests | Each beat adds its step to `test_first_chapter_journey.gd`; the slice harness follows the protocol path |
| Sessions | About 8–12, at the roadmap's Phase 5 rate (about 18 sessions for 80–120 blocks plus code) |
| Review | 53–70 blocks of PROVISIONAL text for canon review. That is the largest owner load here |

**Build order:** session clock → N4 (it carries set-piece 3, which Phase 5 needs anyway) → N2 →
N3 → N1. If the measured gap is smaller, cut from the end of that list.

## 8. Questions for the owner (one at a time; each has a recommendation)

1. **Approve the spine (N1–N4) and the build order?** Recommend yes. Nothing is written before
   this answer.
2. **Move the chapter-complete recap from the Broken Muster ruling to the end of the Roar?**
   Recommend yes for the extended chapter. Keep Gate T-6 on today's build, which ends at the
   Muster, because the protocol's 45–90 min sessions time that slice.
3. **Stage the Third Bloodbellows' column on the Long Verge** (Soul Meter staging, recorded as
   "established by Soul Meter" in the vault's Long Verge entry)? Recommend yes.
4. **Speakers for the Contract Party and Wound-First benches:** use unnamed bench-holders, or
   propose two named vault characters? Recommend unnamed for now; naming them is a vault
   proposal.
5. **The Restoration's captive-Taubstummer offer:** hold it for Act II? Recommend yes.
6. **Build the session clock first** and size past N1–N4 only on measured times? Recommend yes.

Related, already on the owner list: item 78 (the T-6 tester path ends Chapter One husked under
item 75). More route fights mean more casting, so N1 and N4 make item 78 likelier.

### Answered 2026-12-19 (owner item 79: "all yes")

All six questions above were answered with their recommendations: the spine and build order are
approved; the recap moves to the end of the Roar for the extended chapter, and Gate T-6 stays on
today's build; the Third Bloodbellows' column is staged on the Long Verge; the Contract Party and
Wound-First benches have unnamed speakers; the Restoration's offer is held for Act II; the session
clock comes first.

### Answered 2026-12-21 (Act I rulings, owner)

- **N1 The Column:** pull levers, then decide. Each of the five Verge people (the sergeant, the
  paymaster, the recruit, the old soldier and the cairn-warden) gives one lever. The levers the
  player gathers decide which of the three outcomes they can push for.
- **N2 The Wound-Watch:** if the column came to Dom, the third calling is the recruit met on the
  Verge. One try per calling. A soldier who fails walks into the dark; their cleaned armour is found
  the next morning, and the loss count shows it.
- **N3 The Petition, extra levers** (all three):
  - lie about what you hold (a Deceit check; if caught, that bench turns);
  - pay the Contract bench (gold);
  - lean on a bench-holder (Bellow; the others remember you as a bully).

  The petition still always passes.
- **N3 echoes:** a lie or bribe that worked surfaces later. Coiljaw or Gaath learns of it in the
  Deep Trial and says so, and one dialogue option there changes.
- **N4 The Measure carried out:** a failed reading check hands the player a wrong number, and they
  are not told. Gaath's ruling later exposes it in front of everyone. Each reading is recorded as
  held, held-wrong or not held.
- **Voice for new Act I lines:** terse and bleak. Plainspoken soldiers and clerks, short sentences,
  little hope, no jokes. Claude drafts; the owner reviews. Every new line is PROVISIONAL/DRAFT until
  then.

- **N4 follow-ups, asked on PR #729** (owner, in session, multiple choice; every answer was the
  recommendation):
  1. A concealed check hides its odds. The choice shows its skill chip ("[WAYFINDING]") and no
     percentage; every other check is unchanged.
  2. Being exposed by Gaath costs one step of Trial Council standing, once per exposure, through
     the Reputation ledger. The codebase defines no standing "step", so the step is −5,
     PROVISIONAL.
  3. The Hollowmere reading waits for nothing until set-piece 3 is designed. The hook
     (`RoarReadings.set_piece_3_encounter`) stays, unset.
  4. Mender Ivo Threnlow keeps the Kesselford ford register.

**Built in #713 (N4):** set-piece 3 has no encounter yet (roadmap Phase 5 names only a PROVISIONAL
working title). N4 builds the bridge (`RoarReadings.set_piece_3_encounter`, empty until an
encounter is authored) and leaves the encounter itself to the owner.

**Claude's default, not asked:** while the Hollowmere reading is open it borrows Mender Corrin
Vell's conversation, except while his own quest, The Instrument Stake, is under way; then the
quest keeps him and the reading waits.
