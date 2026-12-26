# Owner decisions — running list

The one place for everything that is waiting on Adam: rulings, approvals, and things only the
owner can provide. Agents add to it and never resolve an item silently. Started 2026-10-19.

**How to answer:** reply in chat with the item number and your answer (`3: B`), or edit the
item in place. When an item is done, an agent strikes it through with the date and moves it to
§5. One line is enough; the packet linked from an item has the detail if you want it.

**Adding an item:** use `docs/templates/owner-proposal.md` (three options, 60 words or fewer each,
plain language). `python3 tools/lint_owner_decisions.py` checks it, and CI runs it.

Each item's text from before 2026-12-26 is kept word for word in `docs/owner-packets/`.

## Blocked right now

Sorted by how much work each answer frees. Items not listed here do not hold up agent work.

| Decision | What it blocks | Minutes |
|---|---|---|
| 42. Do the eleven Soul-cost choices read right? | Six Soul tasks in a row (#594, #596, #598, #600, #601, #599), then #717 | 45 |
| 13. When do outside players try the game? | The outside playtest (#93), the one release check that needs people | 60 |
| 26. Finish or cut the six unfinished quests? | Three finished side quests, about an hour of play | 1 |
| 54. Which line greets a beaten party? | The way back from Hollow (#601) | 15 |
| 82. Is Chapter 2's record the right shape? | The record Chapter 2 reads (#616) | 10 |
| 28. Make the first two race models now? | The unit art lane (#632) | 20 |
| 14. When do you measure the frame rate? | The frame-rate check (#175) | 30 |
| 80. Do the companions' attributes look right? | Companions using their own attributes | 5 |
| 98. How do players earn harmony? | Four combined-class cards nobody can use | 2 |
| 63. What do two empty level-four picks give? | Two class picks that do nothing | 2 |
| 62. How slow is a crippled fighter? | The Cripple effect | 2 |
| 81. Do the December 11 lines stand? | Rebuilding the translation file | 10 |
| 19. Merge the lore vault's change? | Four towns and 20 people being official lore | 5 |

---

## 1. Rule now — blocks agent work

### 42. Do the eleven side-quest choices that cost Soul read right?
**Blocks:** most of the Soul work: what each band changes, the price shown, the way back · **Your time:** 45 min

- **A:** Review the five drafts that lean hardest on new lore first, starting with the Fifth Echo, and approve or edit each. Building can start on those while the other six wait. It is still a real reading session.
- **B:** Approve all eleven as drafted. The Soul work starts at once. Any line you dislike gets changed after it is in the game.
- **C:** Send them back with a note on what is wrong. You get a better draft. The Soul work keeps waiting.

**No recommendation:** the draft suggests a reading order, not an answer.

**Answer:** `42: A`
([full text](owner-packets/42.md); docs/design/paradox-definition-routes-2026-12-06.md; #594, which holds #596, #598, #600, #601, #599 and #717)

### 54. Which line greets a party that lost a fight and wakes in town?
**Blocks:** the repeatable way back from Hollow · **Your time:** 15 min

- **A (recommended):** “You come to in Dom. 40 gp did not make the trip back.” Plain and a little dry. It says where you are and what it cost. It says nothing of how you got there.
- **B:** “You wake in Dom, sore and lighter by 40 gp.” The shortest. The loss reads as part of the bruising, so it is easier to miss.
- **C:** “Dom. You don't remember the road back. Your purse is 40 gp lighter.” The most mood. It is the longest of the three.

**Answer:** `54: A`
([full text](owner-packets/54.md); docs/design/wake-and-witness-prose-2026-12-06.md. The same reply approves the three witnesses' lines unless you edit them there; three lines are flagged at its end; #601)

### 26. Which of Dom's six unfinished side quests get finished, and which get cut?
**Blocks:** three finished quests, about an hour of play · **Your time:** 1 min

- **A (recommended):** Finish the message, the ledge and the two rolls; cut the cadence, the clause and the tally. Adds 45 to 75 minutes of play with real consequences. A saved but never filed note says you answered exactly this on November 30; this confirms it.
- **B:** Cut all six. The town stops offering threads that go nowhere, with little work. Chapter 1 loses the extra play time it is short of.
- **C:** Leave all six as they are. No work now. Players keep meeting quests that open and then stop.

**Answer:** `26: A`
([full text](owner-packets/26.md); docs/design/stub-dispositions-2026-11-14.md; recheck: stale? The November 30 note is in `git stash` on the main checkout; roadmap ruling R11)

### 82. Is the record that Chapter 2 will read from a finished game the right shape?
**Blocks:** building that record · **Your time:** 10 min

- **A (recommended):** Yes, as recommended: carry the Zhavar ranks, leave gold out, keep Karma, and count only written fates. Nothing useful is lost for good. The record holds a few things nobody reads yet.
- **B:** Yes, but leave out the Zhavar ranks or Karma too; name which. The record is smaller. A finished game can never get them back.
- **C:** Wait until Chapter 2 is planned. The shape would fit better. Games finished before then may have to be converted.

**Answer:** `82: A`
([full text](owner-packets/82.md); docs/design/chapter-end-export.md, §2 to §6; #616)

### 28. Do the first two race models get made now?
**Blocks:** the unit art lane · **Your time:** 20 min

- **A:** Yes. Read the batch plan, add your approval to it, and set the service key in your own shell. The two pilot bodies get made and you judge the look early. It spends service credits.
- **B:** Change the batch plan first; say what. The pilot fits what you want. Unit art waits for another round.
- **C:** Hold the art lane until outside players have tried the game. No money is spent before then. Units keep their placeholder bodies.

**No recommendation:** the item asks for your approval and gives no advice.

**Answer:** `28: A`
([full text](owner-packets/28.md); docs/qa/units-u3-2026-11-09/batch-plan.md; docs/handoff-art-units-codex.md; #632. Open anatomy lines are answered on the identity sheets)

## 2. Rule when you can — content and tuning

### 60. Should outside testers see the extra late content?
**Blocks:** what the outside playtest covers · **Your time:** 1 min · Yes/no

- **A:** Leave it on. Testers can reach the Deep Trial and the follow-up scenes. You learn more. They may see rougher material.
- **B:** Turn it off for testers only. Every session covers the same finished path. The later scenes get no outside eyes.

**No recommendation:** the item gives both choices without advice.

**Answer:** `60: A`
([full text](owner-packets/60.md); `prototype_extended_content`, on by default; docs/design/paradox-routes-2026-11-08.md)

### 80. Do the six companions' attributes look right?
**Blocks:** companions using their own attributes · **Your time:** 5 min

- **A:** Approve all six as drafted, 22 points each. They can be wired in. Health, attack and defence do not change.
- **B:** Change some rows; name the companion and the numbers. They match how you see each person. It takes longer.
- **C:** Leave companions without attributes. Nothing to check. Their character sheets stay thinner than the leader's.

**No recommendation:** the item asks for approval or changes only.

**Answer:** `80: A`
([full text](owner-packets/80.md); docs/design/companion-attributes-draft-2026-12-11.md; #695)

### 81. Do the short lines written after your December 11 answers stand?
**Blocks:** regenerating the translation file · **Your time:** 10 min

- **A:** Approve them as they are. The opening objective, level notice, inn button and refusals are finished. The translation file can then be rebuilt once.
- **B:** Edit the ones you dislike; name each line and its new words. They sound like you. The translation file waits a little longer.
- **C:** Leave them as drafts for now. No reading today. The translation file stays out of date.

**No recommendation:** the item asks for approval or edits only.

**Answer:** `81: A`
([full text](owner-packets/81.md); every line is quoted in the packet; #695, #696, #698)

### 94. Should foes who heard a fight still come when it starts far from them?
**Blocks:** nothing · **Your time:** 1 min · Yes/no

- **A (recommended):** Yes, everywhere: once they hear it, they come. The warning you see is always true. Some fights grow larger than today.
- **B:** No, set how far foes hear on each map by hand, as on the North Road. Each map is tuned. Every other map keeps the fault until someone does it.

**Answer:** `94: A`
([full text](owner-packets/94.md); split: the other half is item 97; #609, #740)

### 97. Should a leader who travels alone meet fewer demons on the North Road?
**Blocks:** nothing · **Your time:** 2 min

- **A:** Keep all four demons. Travelling alone is dangerous, which pushes players to find company. In automatic play a lone leader won only four fights of eight.
- **B:** A lone leader meets fewer. Playing alone stays possible. The road's planned order of scout, pack and thief is lost for those players.
- **C:** Wait for real players before changing it. The eight automatic fights are a small sample. Some players may hit a wall first.

**No recommendation:** the item asks for your choice; its advice covers only item 94.

**Answer:** `97: A`
([full text](owner-packets/94.md); split from item 94 (a); one companion won 7 of 8, a party of four 6 of 6; #609, #740)

### 103. Should the Bloodbellow attack the moment the North Road pack is beaten?
**Blocks:** nothing · **Your time:** 2 min

- **A (recommended):** No. It holds back until the party walks toward it. The player gets a moment to heal, save and spend the new level. The road loses one surprise.
- **B:** Yes, as it plays now. The road is brutal and memorable. In the test game the leader went into it with one health point, straight from the last fight.
- **C:** Move the thief back so the pack fight ends further away. The gap returns as it was. The order of scout, pack and thief gets tighter.

**Answer:** `103: A`
(new item; found 2026-12-26 playing the exported game with every open change merged; world/dorthkor_road.tscn, #740; answer with item 97)

### 95. Is it fair that a badly hurt party can lose a road ambush before it acts?
**Blocks:** nothing · **Your time:** 2 min

- **A:** Keep it. Travelling hurt is a real danger, and Ear for Trouble is worth taking. A lone leader near death can lose without a turn, then wakes at half health.
- **B:** Ambushers act first but cannot down anyone in that first round. The danger stays and the player always gets a turn. Ambushes lose some of their bite.
- **C:** Never ambush a party whose leader is badly hurt. Nobody loses unseen. Being hurt then becomes a kind of protection.

**No recommendation:** this was found on December 26 while testing the open work together, and has not been played.

**Answer:** `95: A`
(new item; found testing #735 with #738; until now the map wrongly said no fight could form)

### 96. Which side quests should go wrong if the player takes too long?
**Blocks:** nothing; no quest has a deadline today · **Your time:** 5 min

- **A:** None for now. Players explore without a clock. The stranded crew and the fouled cistern wait forever, which reads as false.
- **B:** The stranded crew and the fouled cistern only. Both already speak of people running out of time. You choose how many days, and whether they close or go on worse.
- **C:** All four candidates, adding the missing veteran and the runner's message. The world feels alive. Slow players lose the most, and the message quest is still unfinished.

**No recommendation:** the item lists candidates and asks you to choose.

**Answer:** `96: A`
([full text](owner-packets/92.md); split from item 92 (c); The Last Safe Course, Ash in the Rain, The Cold Bowl, The Compromised Message; #732)

### 92. Do the new road scenes, road rest and their numbers stand?
**Blocks:** nothing · **Your time:** 7 min

- **A:** Approve the four road scenes, the rest messages and the numbers as built. They go in as they are. Tuning waits for play.
- **B:** Edit the lines or numbers; name them. The scenes sound like you. It takes a careful read.
- **C:** Leave them marked as drafts and decide after playing the roads. You judge them in place. Draft text stays in the game until then.

**No recommendation:** the item asks for approval or numbers only.

**Answer:** `92: A`
([full text](owner-packets/92.md); text in globals/travel/road_oddities.gd; docs/design/world-travel-2026-12-21.md; #732, #738)

### 91. Does the new iron frame look right with eight action buttons?
**Blocks:** nothing · **Your time:** 5 min

- **A:** Fine as built: eight buttons in two rows, on keys 1 to 8. Your earlier ruling stands. The bars are taller than before and cover more of the field.
- **B:** Go to six buttons, as the frame's design asked. The bar is calmer. Two quick slots are lost.
- **C:** Keep eight, and also take the bronze edges off the notices and the target tooltip. The whole screen matches. It is a little more work.

**No recommendation:** the item lists what the build chose and asks for your view.

**Answer:** `91: A`
([full text](owner-packets/91.md); frames in docs/qa/730-iron-post-2026-12-22/; docs/design/ui-frame-iron-post-2026-12-21.md; #730, #739)

### 88. Do the surrender lines and numbers stand?
**Blocks:** nothing · **Your time:** 3 min

- **A:** Approve them: the kneeling lines, SPARE and FINISH IT, two Soul for sparing, and surrender below a quarter health. The scene is done. The kneeling pose is still a squashed sprite.
- **B:** Edit the lines or numbers; name them. The scene sounds like you. It takes a few minutes more.
- **C:** Wait for proper kneeling art and judge it all together. You see the real scene. The drafts stay until then.

**No recommendation:** the item asks for approval or edits only.

**Answer:** `88: A`
([full text](owner-packets/88.md); #612, #734)

### 87. Do the four road foes' new move lines and numbers stand?
**Blocks:** nothing · **Your time:** 10 min

- **A:** Approve all four moves as written: the guard's stand, the bellow, the grave grip and the boar's charge. They are finished. Balance can still change after play.
- **B:** Edit lines or numbers; name the move. The fights sound and feel the way you want. It is the longest read of these drafts.
- **C:** Fight each foe first, then answer. You judge the moves in play. The lines stay drafts until then.

**No recommendation:** the item asks for approval or edits only.

**Answer:** `87: A`
([full text](owner-packets/87.md); data/combat/actions/102 to 105; #606, #728)

### 86. Do the hound's bite and the thief's snatch read right?
**Blocks:** nothing · **Your time:** 10 min

- **A:** Approve the lines and numbers as written. Both road demons are finished. Balance can still change after play.
- **B:** Edit the lines or numbers; name them. The fights sound like you. It takes a careful read.
- **C:** Fight both first, then answer. You judge them in play. The lines stay drafts until then.

**No recommendation:** the item asks for approval or edits only.

**Answer:** `86: A`
([full text](owner-packets/86.md); data/combat/actions/100 and 101; #606, #724)

### 89. Does the new character-building text stand?
**Blocks:** nothing · **Your time:** 10 min

- **A:** Approve it all: traits, shared perks, tag skills, sheet labels and the ambush line. Character building is finished. Wording can still change later.
- **B:** Edit in place; the strings are listed in the pull request. The sheet sounds like you. It is a long list.
- **C:** Make a character first, then answer. You read the text where players will. It stays draft until then.

**No recommendation:** the item asks for approval or edits only.

**Answer:** `89: A`
([full text](owner-packets/89.md); docs/design/character-build-2026-12-21.md; #726, #735; strings marked `owner item 89` in locale/project.pot)

### 85. Does one of the old combat goals get new wording?
**Blocks:** nothing · **Your time:** 2 min

- **A (recommended):** Yes: every fight runs on charge time, and no other turn system remains. The goal matches your later ruling and what is built. The old wording is replaced.
- **B:** Yes, with your own wording; write it in the reply. It says exactly what you mean. It takes a minute more.
- **C:** Drop the goal. One less line to check. Nothing then records that fights use a single turn system.

**Answer:** `85: A`
([full text](owner-packets/85.md); Gate T criterion 10; docs/qa/gate-t-current-evidence.md; #604, #704)

### 62. How much slower should a crippled leg make a fighter?
**Blocks:** the Cripple effect · **Your time:** 2 min

- **A:** A quarter slower. It is noticeable and a fight can still turn around. Players may not feel it in short fights.
- **B:** Half as fast. A crippled foe is nearly out of the fight. It hurts badly when it happens to the party.
- **C:** Leave it without a penalty for now. Nothing to tune. The effect's name promises something it does not do.

**No recommendation:** the item asks you to name the number; these are starting points, not measured.

**Answer:** `62: A`
([full text](owner-packets/62.md); split: the other half is item 98; the shape was answered 2026-12-11, §5)

### 98. How should players earn the harmony that four combined-class cards need?
**Blocks:** four cards nobody can use · **Your time:** 2 min

- **A:** Lower what the cards need until they can be played. They work soon. They lose a condition that made them special.
- **B:** Give a combat action that raises harmony. The cards stay special and there is something new to do. It is the most work.
- **C:** Hide the four cards until there is a way. Nobody sees a dead card. The combined classes look thinner.

**No recommendation:** the item asks you to name the route.

**Answer:** `98: A`
([full text](owner-packets/62.md); split from item 62 (c); the cards need Vär +2 and nothing in play writes it)

### 63. What should two level-four picks give, when their class already has the feature?
**Blocks:** two class picks that do nothing · **Your time:** 2 min

- **A:** Hold the feature back until level four. The pick matters. Those two classes start weaker than today.
- **B:** Write new picks for level four. Nothing is taken away. Two new features need designing.
- **C:** Leave them. No work. A player can spend a pick and get nothing.

**No recommendation:** the item gives the first two choices without advice.

**Answer:** `63: A`
([full text](owner-packets/63.md); split: the other half is item 99; Nothing Wasted and Jam the Gears)

### 99. Should hidden magic and throat wounds matter more?
**Blocks:** nothing · **Your time:** 2 min

- **A:** Defer it. No work now. Veiling and throat wounds keep doing little, and their text promises more.
- **B:** Make some actions need a voice. Throat wounds and muting start to matter. Every action has to be sorted.
- **C:** Make foes react to magic they can see. Veiling becomes useful. Enemy planning has to learn it.

**No recommendation:** the item's sample answer defers it but gives no reason.

**Answer:** `99: A`
([full text](owner-packets/63.md); split from item 63 (c); Veil, Unveil)

### 66. What about the character-creation promises that do nothing?
**Blocks:** nothing · **Your time:** 5 min

- **A:** Mark each one as not yet in effect. Players are told the truth. The screen shows unfinished parts.
- **B:** Build them, one line at a time; you give the numbers. The promises come true. It is several small design tasks.
- **C:** Remove them from the screen. It is clean and honest. Some flavour goes with them.

**No recommendation:** the item gives choices without advice.

**Answer:** `66: A`
([full text](owner-packets/66.md); recheck: stale? The peoples' half may be settled since #677; five backgrounds and Root Note Mastery remain)

### 67. When does the expert's once-per-scene reroll come back?
**Blocks:** nothing · **Your time:** 1 min

- **A:** Each time the party enters a map. Players use it often and remember it. Leaving and coming back refreshes it for free.
- **B:** Each new day, once per map. Walking out and in gains nothing. Players must rest or wait to use it there again.
- **C:** Keep today's rule, once per map for the whole game. Nothing to build. Most players will use it once and forget it.

**No recommendation:** the audit that found this did not weigh the options.

**Answer:** `67: A`
([full text](owner-packets/67.md); item 67 (d); expert skill rank)

### 72. Who should be able to talk to Hadrik once his register is closed?
**Blocks:** nothing · **Your time:** 3 min

- **A:** Everyone. His later talk is seen by most players. It was written for a Hollow player and may need a read.
- **B:** Only a Hollow player, as today. It stays a rare scene. Most players find he has nothing more to say.
- **C:** Everyone, with different lines for a Hollow player. Both get something. It needs new writing from you or a draft.

**No recommendation:** the item asks what the scene is meant for.

**Answer:** `72: A`
([full text](owner-packets/72.md); dialogue/hadrik_vale.dialogue)

### 73. What word should the Soul Gauge show at half?
**Blocks:** nothing · **Your time:** 1 min

- **A:** Keep “Whole”. Nothing changes. It reads oddly when half of it is gone.
- **B:** Choose a different word and write it in the reply. The gauge says what you mean. The other bands may need a matching look.
- **C:** Show no word at half, only the gauge. Nothing reads wrong. Players lose a hint about where they stand.

**No recommendation:** the item says the word is yours.

**Answer:** `73: A`
([full text](owner-packets/73.md); item 73 (b))

### 37. Do the Lower Trial Hall's room lines read right?
**Blocks:** nothing · **Your time:** 10 min

- **A:** Approve them as written: the store door, the blast seam and the blasting charge. The first room every player sees is settled. No more edits planned.
- **B:** Edit them in place. The opening sounds like you. It takes about ten minutes.
- **C:** Leave them unreviewed until outside players have tried it. No reading today. Testers will see unapproved text.

**No recommendation:** the item asks for your review only.

**Answer:** `37: A`
([full text](owner-packets/37.md); dialogue/lower_trial_hall_rooms.dialogue; canon/dom/items/blasting-charge.json; #583)

### 51. What happens to the eight loose ends in character measures?
**Blocks:** nothing · **Your time:** 10 min

- **A:** Leave all eight as they are. Nothing blocks on them. Some promises on the sheet stay empty.
- **B:** Answer some now, by letter from the packet. The ones you care about get built. Each one is its own small task.
- **C:** Remove the text for anything that does nothing. The sheet stops promising what the game lacks. Some ideas are lost until they are rebuilt.

**No recommendation:** the item lists open questions without advice.

**Answer:** `51: A`
([full text](owner-packets/51.md); docs/design/calling-and-measures-2026-11-25.md, §5; letters f to m in the packet)

### 55. Should the lore vault's attribute page match the game?
**Blocks:** nothing · **Your time:** 2 min

- **A:** Update it to the seven attributes the game uses. Both sources agree. The older pairs are gone from the page.
- **B:** Leave it as an older layer. No work. Anyone reading the vault learns rules the game does not have.
- **C:** Keep the page and add a note at its top saying the game uses the seven. The history stays readable. Two systems remain in one place.

**No recommendation:** the item gives both choices without advice.

**Answer:** `55: A`
([full text](owner-packets/55.md); ../dramgid-vault/systems/character-creation.md; RFC-0001; vault pull request 35 fixes only the fizzle term)

### 8. Do the companion lore packets stand as recommended?
**Blocks:** nothing · **Your time:** 30 min

- **A (recommended):** Take every packet as recommended, including six Renown for both of Serai-Lun's answers. The companion lore is settled in one reply. You accept details you may not have read.
- **B:** Answer packet by packet, one line each. You control each piece of lore. It takes the full half hour.
- **C:** Leave them open. No reading today. The companion quests keep their unconfirmed names and places.

**Answer:** `8: A`
([full text](owner-packets/8.md); docs/canon-review/: packets A, B and C, the trust-language redlines and the Serai-Lun note in its README)

### 53. Are the inherited gifts of the twelve peoples outside play settled?
**Blocks:** nothing until one of them gets art · **Your time:** 30 min

- **A:** Ratify all twelve now. Any people can be added later without a new round. Some gifts may not fit once the people is seen in play.
- **B:** Edit the ones that feel wrong, then ratify. The set is yours. It is the longest read on this list.
- **C:** Leave them as proposals and rule each when it gets art. No reading today. Each addition then waits on you.

**No recommendation:** the item asks for your approval; its document is a proposal.

**Answer:** `53: A`
([full text](owner-packets/53.md); docs/design/ancestry-inheritances-2026-12-01.md, §4; Dwermo's Kin stays held until its patron is ruled)

### 30. Do the combat movement and effects look right?
**Blocks:** nothing · **Your time:** 15 min

- **A:** Fine for now. Poses, timing and effect sizes stand until real animation frames exist. Nothing more to do. Known rough spots stay.
- **B:** Name what reads wrong after watching the class demo from the title screen. It gets fixed. It takes about 15 minutes to watch.
- **C:** Wait for the real walk, attack, hit and fall art. You judge the final look. The placeholders stay until then.

**No recommendation:** the item asks for your eyes only.

**Answer:** `30: A`
([full text](owner-packets/30.md); CLASS DEMO (5V5) on the title of a debug build; the demo's crit and side split are provisional too)

### 34. Do the hex movement numbers stand?
**Blocks:** nothing · **Your time:** 5 min

- **A:** Keep them as built. Rounding, pushes, pulls and marked areas stay the same. Nothing to do. Odd rounding cases stay.
- **B:** Change some; name them from the packet. Fights feel the way you want. Each change needs its tests adjusted.
- **C:** Answer after you have played more fights. You judge from play, as you planned. The numbers stay marked as unsettled.

**No recommendation:** the item asks you to play first.

**Answer:** `34: A`
([full text](owner-packets/34.md); docs/design/hex-grid-plan-2026-11-03.md; the packet also asks whether Wound Lip's void should be blocked)

### 35. Can the walk-in buildings stand as they are until the art pass?
**Blocks:** nothing · **Your time:** 10 min

- **A:** Yes, they can stand. The four floor plans stay with placeholder pieces. Work can go elsewhere. The buildings look unfinished until the art arrives.
- **B:** Change the layouts first; say what. The plans are right before art is made. Building work comes back to them.
- **C:** Look at the review page before you decide. You see all four plans together. The question stays open.

**No recommendation:** the item asks for your eyes only.

**Answer:** `35: A`
([full text](owner-packets/35.md); docs/qa/building-layouts-2026-11-04/; https://claude.ai/artifact/1TVbWAnzJ6G113uWgqjFez)

### 12. What are the Steam price and release date?
**Blocks:** the store page · **Your time:** 5 min

- **A:** Keep waiting until outside players have tried the game, as you ruled on December 6. The price then rests on real reactions. The store's 30-day wait starts later.
- **B:** Choose $9.99 now, with a date, and say whether the partner account exists. The page can be prepared. The lower price earns less for each copy.
- **C:** Choose $19.99 now, with a date, and say whether the partner account exists. The page can be prepared. Players will expect more for it.

**No recommendation:** you deferred this on December 6, and nothing since changes it.

**Answer:** `12: A`
([full text](owner-packets/12.md); deferred until after Gate T-6)

## 3. Provide — things only you can do

### 13. When do outside players try the game?
**Blocks:** the only release check that needs people · **Your time:** 60 min

- **A:** Book six to eight people once a build passes its own check. Nobody's session is wasted. Booking waits for the open work to be merged and one Windows build to be tried.
- **B:** Start asking people now, with dates to follow. Finding testers takes time and can run beside the work. You may have to move dates.
- **C:** Hold until Chapter 1 is longer. Testers see more. The game goes longer without any outside opinion.

**No recommendation:** the booking hold of November 20 has not been lifted; its five gaps are now closed.

**Answer:** `13: A`
([full text](owner-packets/13.md); recheck: stale? #652's gaps are merged, and #746 fixes five faults found in the exported build; #93, #711; docs/playtest-recruitment.md, docs/playtest-protocol.md; your time is spread over days)

### 14. When do you measure the frame rate on your real machine?
**Blocks:** proof that the game holds 60 frames a second · **Your time:** 30 min

- **A:** This week, on today's build. The number is known early. It may need repeating after the open work is merged.
- **B:** After the open work is merged. One run covers the current game. The answer comes later.
- **C:** Just before release. Only one run is needed. A bad number then leaves little time to fix it.

**No recommendation:** the item asks for the run and gives no date.

**Answer:** `14: A`
([full text](owner-packets/14.md); docs/fr-904-runbook.md; #175)

### 19. Can the lore vault's waiting change be merged?
**Blocks:** the four towns and 20 people being official lore · **Your time:** 5 min

- **A:** Merge it now. The game and the vault agree. The translation file waits until the draft lines are approved.
- **B:** Read it first, then merge. You see every new entry. It takes longer than one click.
- **C:** Leave it open. Nothing to do. The vault keeps missing people the game already has.

**No recommendation:** the item lists the click as yours.

**Answer:** `19: A`
([full text](owner-packets/19.md); vault pull request 34; then regenerate locale/project.pot after item 81)

## 4. Housekeeping — say the word

### 100. Should November's finished two-week plan be closed?
**Blocks:** nothing · **Your time:** 1 min

- **A (recommended):** Close it and point it at the current tracker. There is one place to look. The old notes stay readable but nothing new goes there.
- **B:** Rename it and keep using it. One long thread survives. November's plan and today's get mixed.
- **C:** Leave it open. No click now. Two trackers then disagree about what is current.

**Answer:** `100: A`
(#617; H1 of #706)

### 101. Should the ten enemy tasks lose their Codex tag?
**Blocks:** nothing · **Your time:** 2 min

- **A (recommended):** Remove the tag from all ten. The tags then match who builds, since Claude now writes the game code. It is ten clicks or one command.
- **B:** Swap it for the Claude tag. The owner of the work is clear. That tag's own description says it is for planning.
- **C:** Leave them. No clicks. A worker that reads tags may pick the work up by mistake.

**Answer:** `101: A`
(#603 to #612, `delegated-to-codex`; H2 of #706)

### 102. What should happen to the two missed deadlines?
**Blocks:** nothing · **Your time:** 2 min

- **A (recommended):** Clear both dates until measured play shows how fast the work goes. Nothing reads overdue. There is no date pressure either.
- **B:** Push both back four weeks. A deadline stays. The new dates are a guess.
- **C:** Leave them. No click. Both keep reading overdue.

**Answer:** `102: A`
(the Phase 2 and Phase 3 milestones; H3 of #706)

## 5. Answered (log, newest first)

- 2026-12-19 — Answered in session, two questions:
  - ~~79. Act I extension plan~~ — `all yes`, each as recommended in `docs/design/act-one-extension-plan-2026-12-09.md` §8. (1) The four beats N1–N4 and the build order (session clock → N4 → N2 → N3 → N1) are approved. (2) The chapter-complete recap moves from the Broken Muster ruling to the end of the Unanswered Roar, for the extended chapter only; Gate T-6 stays on today's build. (3) The Third Bloodbellows' column is staged on the Long Verge, recorded as "established by Soul Meter" in the vault's Long Verge entry. (4) The Contract Party and Wound-First benches get unnamed speakers for now. (5) The Restoration's captive-Taubstummer offer waits for Act II. (6) The session clock is built first, and nothing past N1–N4 is sized before measured times. Tracked in #708 (#712–#716).
  - How decisions reach the owner — `A now, C later`. Open items become short proposals on one screen: three options, one short paragraph each, in plain language. A daily digest of the top three follows once the format holds. Tracked in #710.
- 2026-12-21 — Asked in session as multiple choice, steering the open issues toward Fallout 2's play (combat, talk and choices, world and travel, character build) and a grim, hopeless tone; the look keeps the gothic palette with heavier frames, a message log and dialogue portraits. Every answer was the recommendation. All numbers PROVISIONAL.
- 2026-12-22 — #609 and #611 staging, asked in session as multiple choice; every answer was the recommendation. (1) **Scout, pack, thief** on Dorthkor Road: one hound alone, two more that hear the fight, a scavenger last for the loot. (2) The warning is **body language**: demons raise themselves and turn to the party with a small mark above them, and a faint line on the ground shows who will hear. (3) The turn strip shows **who is coming, not when**, in its own COMING row. Positions, earshot and the warning distance are PROVISIONAL.
- 2026-12-22 — ~~90. #613 Serai-Lun's mercy talk~~ — answered in session. (a) `yes def need a diff line for those killer characters`: a leader who finished someone kneeling hears "You blurred it. One knelt, and you finished it. So tell me why you'd hold it now." in her personal quest. The drafted lines, that one included, were listed in full and answered `yeah`; they stand as written in `dialogue/companions/serai_lun.dialogue`. Still PROVISIONAL: three resolved surrenders make a pattern (`CompanionRestTalk.PATTERN_COUNT`).
- 2026-12-21 — Item 88 (a)–(c), asked in session as multiple choice. (a) **The Mustered Bloodbellow is dead and never yields** (supersedes the earlier "Bloodbellow soldiers yield" in the #612 ruling below): a soldier the chasm's muster keeps standing; its intent set stays `call`, `hold`, and only Gnaal Rift-Scavengers without loot surrender for now (#607's living deserters can kneel later). (b) and (c) **as built, the recommendation**: a kneeling foe left unchosen in a lost or fled fight slips away unrecorded; saving stays refused in fights and each spare or finish choice autosaves. Item 88's DRAFT lines and numbers stay open.
- 2026-12-21 — Item 87 (a) and (b), asked in session as multiple choice. (a) Grave Grip lasts **through the gripped character's next turn**, as built. (b) **Weighted means a later turn and double walk cost everywhere**, from every source, not only the grip; the Tham Imposition from spells and items follows in a later change, and Kaan's "Weighted ends sooner" then needs a default duration long enough to shorten. Both were the recommendation. Also ruled: the UI frame is **Direction A, "Iron Post"** (thick bevelled iron, rivets, a black inset log well, numbered replies with skill-check chips), chosen from three mockups; spec and build follow.
- 2026-12-21 — Asked in session as multiple choice, steering the open issues toward Fallout 2's play (combat, talk and choices, world and travel, character build) and a grim, hopeless tone; the look keeps the gothic palette with heavier frames, a message log and dialogue portraits. Every answer was the recommendation except two in #607: filling toward ~24 fights with new foes rather than remixing the six, and picking all four new foes where two or three were suggested. All numbers PROVISIONAL.
  - **#606 enemy special moves:** Gnaal Breach-Hound `Hamstring lunge` (leaps in from up to 2 hexes and bites a leg: leg injury). Gnaal Rift-Scavenger `Snatch and run` (a hit takes one unit of the party's most valuable food, medicine or material; it then flees; once 8 hexes clear of the whole party it escapes with it, the item is lost and it pays no XP; killed, it drops the item into the won fight's spoils). Cleaned Jawbrace Guard `Hold the line` (steps in front of an adjacent ally and takes the hit). Mustered Bloodbellow `War bellow` (nearby allies' next turn comes sooner). Bog Wight `Grave grip` (target Weighted, cannot walk away freely). Loam-Maddened Boar `Gore charge` (straight-line charge, hits hard, knocks back 2 hexes). Log tone `Grim and specific`: body parts named, crits nastier, lines DRAFT. Ship `Road demons first`: hound and scavenger in one PR, the other four in a second.
  - **Built (agent log):** #606 part 1. The lunge and the snatch are enemy-only actions (`gnaal-hamstring-lunge`, `gnaal-snatch`), keyed per archetype in `CombatRules.enemy_abilities`. The leap is the hound's own walk, then the bite, in one turn; Sacred Clarity names the move and gives the bite's odds from the landing hex. Stealable means `consumables/` and `materials/` items, not equipped, highest value first. Saving is already refused during a fight, so the theft cannot be saved half-done. An escaped thief leaves the field and the roster; the rest of the fight goes on. Known limit: if the party loses or flees a fight after killing the thief, the dropped item is lost with the field. Lines and numbers are item 86.
  - **Built (agent log):** #606 part 2. Hold the Line, War Bellow, Grave Grip and Gore Charge are enemy-only actions (`jawbrace-hold-the-line`, `bloodbellow-war-bellow`, `bog-wight-grave-grip`, `boar-gore-charge`) keyed beside part 1's. Hold the Line reuses Hold the Door's rule: a Jawbrace whose guard-ally turn ends beside its friend takes the next weapon blow a foe aims at that friend, until its next turn; the player's forecast and target tooltip name who will take the blow and quote the Jawbrace's odds, and an aim at the friend's body does not carry over. War Bellow is its own plan, shown with the call icon; Sacred Clarity names it and how many fellows it would rouse. Weighted had no rule before: here it means a later next turn and double walk costs through that turn. Kaan's "Weighted ends sooner" changes nothing yet, since the grip already lasts the one-turn minimum. Gore Charge uses the lunge's leap-then-strike turn; on squares a charge line is a row or a column. Lines, numbers and two questions are item 87.
  - **#612 surrender:** `Thinking foes only`: Rift-Scavengers and Bloodbellow soldiers can yield; beasts, hounds and the undead (the Bog Wight, the Jawbrace armor) fight to the death, and the Bloodbellow's intent set gains flee, which becomes surrender. `Keeps running`: a Scavenger holding stolen loot never yields and runs for its escape; without loot it can yield. `Click it: two buttons`: click the kneeling enemy for a small prompt with one grim line and SPARE / FINISH IT. `Spare +2 Soul, finish 0`: sparing pays +2 Soul, tagged Agreement; both choices are recorded for companion and NPC reactions.
  - **Built (agent log):** #612. Below the flee line a Scavenger with empty hands plans `surrender` (`EnemyIntentPlanner.SURRENDER`): the strip shows the flee icon, and Sacred Clarity's read says "surrender" with no odds. On its turn `CombatController.surrender()` drops the weapon (log line), kneels it in place (its cell stays occupied, no side counts it, nothing can target it) and takes it out of `enemies` and charge time without downing it. A Scavenger holding loot is refused and keeps running (#606); an archetype without flee in its set is refused too. The Bloodbellow keeps `call`, `hold` (item 88 (a)). The fight is won when no one else stands. Battle pays the kneeling enemy's group XP, spoils and defeated flag as for a fallen foe. The field body takes a new `Hostile.State.SURRENDERED`: not a chain-alert source, never re-alerted, kept past the session's end. Clicking the body opens `SurrenderPrompt` (HudPopover, BronzeButton SPARE, DangerButton FINISH IT), once per enemy; CONTINUE opens it first if a choice is unmade. `resolve_surrender()` writes exactly one row to the new append-only `GameState.surrender_outcomes` (additive save key; read with `surrender_outcome_entries()` / `surrender_count()`, signal `surrender_recorded`) for #610 and #613. SPARE adds +2 Soul under the `act_of_agreement` tag (cause `surrender:spared:<kind>`) and the body leaves the field; FINISH IT pays 0 and leaves a body. A lost or fled fight lapses the choice, unrecorded. Frames: `docs/qa/612-surrender-2026-12-21/`. Open: item 88.
  - **#608 balance bands** (the five bands stay): Chaosward `Wild casting`: spells cost 1 less Breath and fizzle 10 points more. Orderward `Steady hands`: spells fizzle 10 points less and cost 1 more Breath. The band data is Pandora's (`data/generated/combat_identity.json`): it changes in Pandora and is regenerated, never edited by hand.
  - **#609 / #611 reinforcements on Dorthkor Road:** `Howl + log + ground marker`: a howl, a log line ("Claws on stone, to the north.") and a marker on the ground where the group will enter, never colour alone. `Dim portraits, ARRIVING`: the turn strip shows the arriving enemies dimmed at its end, tagged ARRIVING with how soon.
  - **#607 encounters toward ~24:** `Add new foes first`, not the recommended remix of the six. `Near the breach only`: the Gnaal demons appear on Dorthkor Road, the Wound Lip and routes touching them, nowhere else. `Skill check to avoid`: a journey encounter offers a scouting or stealth check to slip past, or the choice to engage; a failed check means they catch you. `Yes, 3–4 rare ones`: rare, grim road scenes without a fight, drawn from vault lore; Claude drafts them and you approve the prose.
  - **#607 new foes:** all four, where two or three were suggested. Placeholder art first (tinted existing human sprites), Codex draft art later for your approval. Kord-Rite chasm zealot, `Breath of the Hush`: opens a jar carried up from below, and everyone near is Muted for a turn. They fight only if you intrude on their night rites at the Wound Lip shrines; a Doctrine or faith check talks them down. Iron Company deserter, `Company drill`: two deserters beside the same target both hit harder. They rob the Long Verge and Kesselford roads; a Recall check names the company they fled and they scatter (no toll option). Open Clause blade-hunter, `Disarm hook`: the weapon is torn away and lands on a nearby hex, to be picked up (a new dropped-weapon rule). They come only if you carry a Taubstummer blade: hand it over and they leave, refuse and they attack (no talking option). Restoration enforcer, `Officer's mark`: the target is Exposed and every hireling goes for it. They escort recruiters on the roads out of Dom and fight only if you interfere; the larger Restoration story stays in Act II (you accepted the risk of the two meeting early).
  - **#607 new foes, round two** (each the recommendation): the last ~10 encounters are half new-foe variants and half mixed groups of the old six. Reputation after a won fight: zealots, the Ironbrand Sentinels approve; deserters, the Iron Companies approve; blade-hunters, nobody; enforcers, the Iron Companies disapprove. A hunter may grab a dropped Taubstummer-pattern blade and run (the 8-hex escape). The Taubstummer Axe sold in Dom becomes a lesser pattern-copy, which hunters still mistake for the real thing. Balance lean: zealots push toward chaos (−1), blade-hunters toward order (+1). Zealots never surrender. The two ideas that go past the vault (the Hush carried in a jar; deserters who ran after hearing their own names called) went to the vault as a Claude-drafted PR, dramgid-vault#36, which you accepted as proposed (breath-jars, name-fled deserters, pattern-blades), folded into kord-rite, iron-companies and open-clause. The packet is PR #725, `docs/design/new-foes-2026-12-21.md`. Nothing in #607 is built yet.
- 2026-12-15 — #605 and Gate T-2: asked in session, answered with the recommendation, `Pin it to the old AI`. #605's threat score (lowest HP in reach first) breaks Gate T-2 (closed as PASSED 2026-08-24): the pre-registered positional arm splits the party and loses the newly selected `phase2-undead`, and none of five score variants passes. The gate's pass depended on the old AI striking the first living party member. The harness alone now runs enemies with no intent sets and first-member targeting (`EnemyIntentPlanner.first_member_targeting`); its output is byte-identical to #604's. Play uses the #605 AI, so Gate T-2 measures positional depth against the pre-#605 enemy. Evidence: `docs/gate-t2-evidence.md`, run 8.
- 2026-12-15 — #605 planner scope: four questions, asked in session, each answered with the recommendation. All numbers PROVISIONAL.
  - **Call:** `Alert neighbours now`. The caller spends its turn, and every idle hostile within 2× its chain radius is alerted now through the existing alert and admission path; invariant A1 still holds. Otherwise chain alerts keep spreading one hop per measure. Ambient fights only, since set-pieces have no idle neighbours.
  - **Guard-ally:** `Body-block + Guard`. The enemy moves next to its most threatened friend (lowest HP, or a caster), standing between that friend and the nearest party member, then Guards itself. No interception rule is added.
  - **Flee (until #612):** `Retreat, stay in fight`. Below 25% HP, an archetype with flee in its set moves away from the party. It stays in the turn order and can still be hit. #612 later turns this into surrender.
  - **Intent sets:** `Approve as listed`. Every enemy keeps strike, and advances when no target is in reach. Bog wight: hold. Jawbrace guard: hold, guard-ally, call. Breach hound: flank. Rift scavenger: flank, flee. Maddened boar: strike only. Bloodbellow: call, hold. A threat score picks the target: lowest HP in reach, then caster, isolated, flanked.
- 2026-12-13 — ~~84. Phase 3 waits for Phase 2 acceptance~~ — answered in session with the recommendation, `Lift it, except Soul slices`. The 2026-11-08 planning answer held P3.2 onward until Phase 2 acceptance, which cannot come before Gate T-6 (item 78 holds #691). Enemy work now proceeds: #604 (retire the AP scheduler), #605 (the planner), #606, #607, #609–#611 and #613. Still behind Phase 2 acceptance: #608 (balance bands) and #612 (surrender writes Agreement Soul). Every number stays PROVISIONAL.
- 2026-12-21 — Answered in session, item 89 (a)–(d), multiple choice; every answer was the recommendation:
  - ~~89 (a) Ear for Trouble~~ — an **ambush** is a road encounter whose Wayfinding slip-past check (the #607 check, `EncounterDirector.avoidance_chance`) failed by 30 points or more (PROVISIONAL). In an ambush the enemies start with a full charge bar and act first. Ear for Trouble, held by any active party member, cancels it and the fight starts normally. Ear for Trouble is now in play. Built in PR #735.
  - ~~89 (b) Muted's source~~ — Muted gets its source with #607's Breath of the Hush (not built yet). Quiet Ears and Grim Resolve stay wired at the imposition gate. This was Claude's reading of #725 and was not asked.
  - ~~89 (c) Claude's calls~~ — "Accept all": every call listed in (c) stands as made. The free tag only halves the cost and does not make the skill Trained. "Beside" means within one cell. A conversation is one dialogue. Field Mender is once per holder per in-game day and uses no supply. Thin-Souled halves quest and companion Agreement Soul. Haggler and Company Brat cancel out. Picking a trait or the free tag hands back creation points. Lean Years' speed is not in the SPEED readout.
  - ~~89 (d) Where the shared pool lives~~ — it stays in code (`globals/stats/general_perks.gd`).
- 2026-12-11 — Answered in session, three questions:
  - ~~83. T-6 tile evidence after item 74 (a)~~ — `a`. The run-of-show asks each tester once, during the Dorthkor Road field fight, **"Please cast a spell at an enemy."**, if they have not cast one yet. The packet's tile line says the same. One cast does not guarantee a charge: the #652 rerun's four Kindle casts gave two hits and one charge. The question's wording is the agent's draft (item 81 applies).
  - ~~#639's hold (item 43)~~ — lifted (`yes lift the hold`). Guard's 25% rule is built as item 43 ruled.
  - The #652 Windows kit is built from `main` on the agent's machine (`yes`).
- 2026-12-11 — **Built from the answers below** (agent log, no owner action). PR #695 (presentation): 56, 70, 71, 73 a–d, the item 69 draft (now item 80). PR #696 (combat): 57, 58, 59 a, 62 a, 63 a, 74 a and `bcaedfb5`. PR #697 (world): 61, 64 a–c (save schema 12 copies `defeated_bog_wight` onto the new Hollowmere and Long Verge flags), 67 a–c. PR #698 (item 65): Sever, Hold Note and Anchor aim at what the fight makes; Reclaim and Rot the Brace are offered only where the map placed material, and Kindle and Douse show their object half only there. New lines are under item 81.
- 2026-12-11 — Answered in session, three questions, each answered with the recommendation; the session opened with `merge all our PRs`, which also answers item 19's PR rows.
  - ~~78. The T-6 tester path ends husked under item 75~~ — `b`, hold #691. The T-6 build keeps the 12-06 ruling costs (−8 / −6 / −6); #691's A+D lands after Gate T-6.
  - ~~56, 57, 58, 59, 69, 74~~ — `Accept all six`. (56) (a) a member downed in a won fight stands at 1 HP; (b) an inn rest heals to full, priced under item 5. (57) Every fighter has `jump` 1; an authored unit row overrides it. (58) An all-zero generated attribute block counts as unauthored, so the trial enemies keep their authored 18/4/1 (Warden) and 22/5/2 (Keeper). (59) (a) One walk-and-act order when banked charge covers the walk and the action; otherwise it refuses and names both prices. (69) Claude drafts all seven attributes per companion from `docs/dramgid-numbers.md` §2 and §4 and the shipped stats, keeping HP, attack and defence; the table comes back to §2 for approval. (74) (a) Weapon attacks ignore tile charge; then the ranged-card residue fix (`bcaedfb5`) is restored.
  - 60–68 and 70–73 — `Accept all; Claude drafts copy`. As recommended: ~~61~~ cap sales at the cheapest counter's buy price, then restock on day change; 62 (a) the AP-derived CT default for the thirteen class commands, (b) Cripple becomes a charge-speed penalty; 63 (a) same-side no-damage cards land without a roll; ~~64~~ (a) the authored group, (b) ambushes never touch field flags, (c) separate Bog Wight groups; ~~65~~ build targeting for what a fight creates and hide object promises until objects are placed; 67 (a) a trial-side defeat wakes the party in the hall until the tutorial is complete, (b) side-quest givers gate on the authored participants, (c) Field Debt is offered only after the ruling; ~~68~~ `ok`, all four calls stand; ~~70~~ only the party ghosts a building; ~~71~~ the hero is drawn on top of a stacked party; 73 (a) the PROVISIONAL banner shows in debug builds only, (b) the Soul Gauge hides until a game exists. New player-facing lines are drafted and marked DRAFT. Parts with no recommendation stay in §2: 60, 62 (b)'s number and (c), 63 (b) and (c), 66, 67 (d), 72 and 73 (b)'s word.

- 2026-12-09 — Answered in session, one line: `merge; 75: A+D; 76: approve; 77: a, 6h yes`. All four were the recommendations.
  - Merges — `merge`: Claude merged #673 → #682 → #683 → #684 → #685, then #686 and #689. #688, #690 and this list followed once their CI passed. #679, #680 and #681 were not in the batch and stay yours.
  - ~~75. The all-Agreement path ends far above R3~~ (#599) — `A+D`. (A) The main-quest ruling costs triple to −24 (The Broken Muster), −18 (The Unanswered Roar) and −18 (The Deep Trial), on every option. (D) Companion quests credit their act-of-Agreement Soul for at most two companions a chapter; a third still resolves, with Renown and no Soul. Both PROVISIONAL until Gate T-6. Accepted consequence: a player who skips every act of Agreement goes Hollow by the Deep Trial. `docs/design/agreement-spend-sizing-2026-12-09.md`.
  - ~~76. Soul log strings~~ (#597, PR #683) — `approve`, as written.
  - ~~77. Chapter 1 is short~~ — `a, 6h yes`. Extend the main quest first. The 6 h critical-path line is ratified. Claude drafts an Act I extension plan (new main-quest beats and set-pieces, canon-checked against the vault) for review before any prose.
- 2026-12-06 — Owner questions asked one at a time in session, each with a recommended answer. The owner chose the recommendation every time except item 42's shape (rethought) and item 12 (deferred).
  - ~~47. Blocked spawn markers~~ — `Move all five`. Each marker moves to the nearest walkable cell in front of where it stands: Dom `SpawnFromRiverShrine` to (1100, 1625), Dorthkor Road `SpawnFromHollowmere`, and the Weftlumin anchors Ashlaren `SpawnSlotFieldMargin`, Long Verge `SpawnSlotGraveMound` and Hollowmere `SpawnSlotReedShallows`. The spawn test's known-exception list empties, so a new blocked spawn fails it.
  - 42. Paradox routes, shape and numbers (the prose stays open in §2). (1) Shape: `No, rethink the shape`, then `Both trees, one per quest`. Each side quest's Soul-cost route is a Paradox route (Maiiam: holding-both, mirror-walking, permeability, mercy-with-teeth, probability-bending) or a Definition route (Kronos: binding, stasis, judgment, truth-compulsion, unmaking-by-naming), whichever fits the quest. Basis: the original design doc §4.2, where the two trees are "the temptation engine"; the 2026-11-08 drafts read as self-sacrifice, not temptation. Tree lean: `Record it, hidden`. Each route writes +1 to a hidden Paradox or Definition tally. Chapter 1 shows no meter; read-backs and NPCs may notice; the chapter-end export carries both counts. (2) Costs: `Approve both`. Routes −4 to −10; the three main-quest rulings −8 / −6 / −6 on every option; all PROVISIONAL. (3) Reputation on a route: `None`. (4) `Yes, Hollow is the price`: full tree play at the Agreement path's unavoidable spend ends the chapter Hollow. (5) Chips: `Show both`. The five Agreement outcomes show SOUL +8.
  - ~~5. Breath / Soul economy numbers~~, with item 45 (a) and (c) from PR #648 — `Ratify; live overreach`. Breath costs 3 / 6 / 12 / 24, pools 15 / 30 / 60, Luth 6 and Mozh 12 are ratified working numbers, still tunable. Overreach keeps the live rule, 1 Soul per unpaid Breath point; `docs/casting-economy.md` §(b) is corrected to match. Pools: no change.
  - 45 (b). Set-piece length — `Phase 5 acceptance line`: a set-piece lasts 4+ rounds with a full party, beside R14.
  - ~~38. SR7 ambient defeat~~ — `10%, as built, Claude drafts`. 10% of carried gp; the beating group's authored loss stake; Claude drafts 2–3 wake lines for review.
  - ~~39. Zhavar outside the Wilds~~ — `No, Wilds only`. #535 closes.
  - ~~41. Chapter-end export~~ — `Yes to all four` (Zhavar rungs carry; gold rebuilds; Karma stays inside Renown; only authored fate flags are fates), plus item 42's hidden tree-lean tally.
  - ~~40. Witness list~~ — `Approve; same; Claude drafts`. Irka Stonebreath (Dom), Mender Ivo Threnlow (Kesselford), Warden Tamsin Flatbell (Ashlaren). A witness reads the same for everyone. Claude drafts each hub's offer line, scene, already-done line and journal lead for review.
  - 53. Companion kits (the other twelve stay in §2) — `Ratify three; CT Double-Tap`. The Ghorr, Orthos and Snarlin kits are ratified as written for Wyneth, Korrath and Maura. Under charge time, Orthos's Double-Tap reads "your next turn comes 30 charge sooner" (PROVISIONAL). Kin applies to player characters only. (f)–(j): `Accept f–j; strings OK`. All five readings stand, PROVISIONAL, and item 53's new strings are approved.
  - 51 (a)–(e) (row on PR #671). (a)–(c): `Accept a–c; enemies no`. Enemies keep today's hit chance until Phase 3's enemy work. (d) `Everyone inside, +10 fizzle`: any caster in a Hushwarden field, the warden too, gets +10 points of fizzle and pays +1 Soul on a cast that already costs Soul (PROVISIONAL). (e) `Decorum via Consonance`: spell damage and healing gain +1 per Decorum point above 3 (PROVISIONAL). (f)–(m) stay "later".
  - 28 (d), (g), (i). (d) `The gallery look`: Maura presents as the lore gallery's Snarlin (lean human build, pale skin and eyes, slight ear points, hood and patched cloak over Husk-bearer kit). (g) `Dom's mix for all` four non-Dom hubs. (i) `Yes, join the art lane`: six companion busts in the shipped opaque style, at most 2 generations each, as a draft PR with a contact sheet.
  - ~~7. DRAMGID leftovers~~ — `Confirm all; Fame stays raw`. Items 2–7 confirmed; the 22-skill table (RFC-0005) is ratified; Fame stays the raw reputation + infamy sum; the canon-doc fix that names Intuition as the fizzle attribute is still to be made in the vault and mono copies.
  - ~~29. Hexgame Element Atlas~~ — `No units; keep DS.WHEEL`. The Atlas stays a look reference.
  - 12. Steam — `Decide later`, after Gate T-6.
  - ~~11. Game-identity open questions~~ and item 19's stale issues — `Close all of them`: #530–#535, #555, #553, #282, #301, PR #592 and milestone #30, each with a comment naming why. Item 11 was answered by R7 (2026-10-31).
  - Merges — `Yes, merge in that order`: Claude merges #666 → #644 → #671 → #672 → #648 → the ancestry-kits PR, each rebased on `main` with green CI, and stops on any failure or conflict that needs judgement. The art drafts and the lived-in maps stay the owner's.
- 2026-12-02 — ~~53 (a), (b) for Chapter 1, (c), (d), (e). Ancestry Inheritances~~ — answered in session: "yeah go for it", accepting the recommended line `53: a yes; b yes (Ch1 five); c npc; d goliath, five; e yes`. (a) The kit shape is ratified: one once-per-battle Signature plus Blood, Pattern and Kin. It amends Phase 0 D4 and PRD FR-701; every canon racial trait is kept. (b) The five Chapter 1 kits (Vael, Kaan, Vaerin, Weftkin, Kes'reth, with the Keepers/Marchers and Mirror-Veil/Ash-Bound cultures) are ratified as written. Their numbers stay TUNABLE. The other fifteen stay open (§2, item 53). (c) Dragons are NPC-only. Their kit is the rules reference for dragon encounters. (d) Giants are playable only at Goliath scale, and the Chapter 1 roster stays at five. (e) "Discord-inflicted condition" in the Kaan and Kes'reth canon traits means the nine Impositions. Implementation is on branch `claude/ancestry-kits`.
- 2026-12-01 — ~~28 (e). Mirror-Veil~~ — answered in session, through the ancestry-kit questions: "Yes, culture swaps 1 trait" for Vael and Kes'reth. Mirror-Veil stays, as one of the two Kes'reth cultures (Mirror-Veil of Vervulling, Ash-Bound of Karrn-Vash), matching the vault, chargen, the two likeness labels and Serai-Lun's race string. The art bible's drop of it is the one place to reconcile when the bible is next touched. Kit detail: `docs/design/ancestry-inheritances-2026-12-01.md`, item 53.
- 2026-11-30 — ~~52. Quest system sprint (draft PR #672)~~ — answered in session: `52: a keep, b approved, c keep`. Tracking ships as built (the Track toggle and the HUD line that follows it). The five new strings are approved as written: TO BE CONTINUED, NEW QUEST — *name*, *QUEST* — *step*, Track / Tracking, and the tooltip "Show this quest on the field's objective line." The journal line "This page changes nothing." stays. Next on quests, by the same answer: review PR #646 (R11 stub dispositions, item 26, and the Kesselford/Ashlaren proposals) together. Markers over quest givers stay unbuilt and unasked-for.
- 2026-11-20 — ~~50. Enemy planner: the #603 rerun still fails, and the field is why (#603, PR #661)~~ — answered in session: `50: a`. Judge the planner by its cost over the control. Cached adds +3 to +11 ms frame p95, and its own refresh is 9–10 ms. The absolute frame budget stays with FR-904's rendered gate (#175). The populated field's own cost is filed as #663: with 100 hostiles and no planner, no-action frames run at 33–37 ms p50. P3.1's legibility capture still stands at 2/3 until #639 (item 43). Ruling 6's capacity is unchanged.
- 2026-11-20 — ~~49. Combat cost: the ally turn sits at the 16 ms bar (#642, PR #647)~~ — answered in session: `49: a`. Accept the remaining cost (GPU ally turn 158 ms on `main` → mean 17.3 ms, median 16.6, 2 of 6 runs under 16 ms; enemy decision 16.3 → 6.5–6.9 ms) and go to the #603 planner rerun. The snapshot contract is unchanged. The item's row was on #647's branch and never reached `main`.
- 2026-11-20 — ~~48. Gate T-6 session rules (#652)~~ — answered in session: `48: a free roam, b require, c minimal, d rocks, e routes`.
  - (a) A tester who reaches the chapter-complete screen before 45 minutes keeps playing in free roam until 45 minutes. The facilitator says only "Keep playing as you like."
  - (b) Themka Gaath's charge requires two companions and points to the Four Arms, as Marshal Coiljaw's commission does.
  - (c) Minimal mock NG+: **Begin Mock NG+** carries the style points and a completion marker into a fresh game (PR #656). The packet's Mirror Shop row reads "n/a until M10".
  - (d) Dorthkor Road's low rock outcrops become climbable high ground (height 1–2, PROVISIONAL). This reverses item 34's "big props block their base" for those rocks only.
  - (e) The Bloodbellow's "Speak Its Muster-Name" and "Release the Bound Soldier" count as the session's combat speech (PR #654). No new prose. FR-106's parley first meets players at the first Harem Stet encounter.
  - Follow-up ruling the same day: (a) and (c) collided, because Continue Exploring moves the chapter to free roam and the chapter-complete screen never returns. **Begin Mock NG+ also goes on the pause menu once the chapter is in free roam** (owner: "Pause-menu entry").
- 2026-11-19 — ~~46. Region-map journeys broken from the pause menu~~ — `approve #649`. Implemented on `claude/649-journey-flow-fix`, stacked on #650: Paused gains `enter_battle` → Battle and `travel` → Loading; a fight paused under the menu refuses journeys; a refused ambush returns the prompt and CANCEL works; Dom's ground now covers its camera rect. Both directions of the chapter road pass end to end (`docs/qa/649-journey-flow-fix-2026-11-19.md`). The River Shrine spawn left over is item 47.
- 2026-11-13 — ~~19. GitHub clicks (items 1–7)~~ — merges authorized in session (`merge and continue`); the agent's `gh pr merge` now works. Landed with merge commits, each after green CI: #588, #585, #583, #593; the landing chain #586 → #587 → #589 → #591; #590; #618, #619, #620, #621, #623, #625, #626, #627, #629, #638 and #640. The originals the landing PRs carried are closed with a "Landed via" comment, after checking that each head commit is in `main`. #641 is closed: its commit landed with #589 as a cherry-pick. Fixed while landing:
  - #589's CI stalled at the 60-minute limit. gdUnit's `assert_error()` never removes the engine logger it installs, and when suite order ran those suites first, deferred-call errors recursed inside error printing. The four suites now extend `test/helpers/error_assert_suite.gd`, which removes each logger after its test; the vendor addon is unchanged.
  - #638's new test awaited `RenderingServer.frame_post_draw`, which the headless CI renderer never emits. It now samples per process frame.
  - #629 and #638 both edit `test/manual/combat_legibility_after_capture.gd`. Both changes are kept: #629's hidden log, as #281's sentence requires, and #638's notice checks. The rendered run passes.
  - #629's first CI run stopped at random in a suite it does not change; a rerun passed.
Branches were retargeted, not deleted.
- 2026-11-13 — ~~44. Enemy planner: the spike failed, and the planner is not why (#603)~~ — answered in session: `44: a`. Profile and cut the combat controller's turn and decision cost, then rerun the spike. The profile is on PR #640 (`docs/qa/p3-1-planner-spike-2026-11-09/gpu-2026-11-13/controller-profile/`). About 110 ms of each ~130 ms ally turn is `snapshot()` pricing the active ally's reach on every event. An enemy decision (13.6–16.7 ms, D9 says 2 ms) splits into the event snapshot, position scoring and a repeat path search; the planner itself takes 0.08 ms. Idle fight frames (~21 ms) stay at that cost with all scene processing off, so they are rendering and outside this ruling. The cut is #642 (Codex), with an identical event stream as its acceptance. Claude reruns the 8-run GPU spike when #642's PR is up. #604–#613 now wait on that rerun.
- 2026-11-09 — ~~43. Guard's damage reduction (#639)~~ — answered in session. Guard cuts the next landed hit by three-quarters: the target takes 25% (`Cut by three-quarters (0.25)`), not the legacy half. A miss still does not spend Guard, and the forecast shows the reduced number. UNSEAT's own hit is **not** reduced: UNSEAT breaks Guard before its damage lands (`No, full damage`). #639 is on hold at your request (`Hold it`); its body now carries both rulings.
- 2026-11-09 — Art batches for Codex (asked in session: `lets queue up a bunch of art tasks for codex to work on today`). The owner approved four batches and chose `File issues + start now`. Ground rules: drafts only, at most 2 generations per asset, each returns as a draft PR with a contact sheet, and nothing replaces shipped art until you merge. This hands these four batches out of your graphics lane (2026-11-04):
  - SR5 intent icons: six SVGs (strike, hold, flank, guard-ally, call, flee) for #605. Issue #630, draft PR #634. #605's "new icon art is the owner's lane" no longer applies to these six.
  - Painterly building kit: the 36 walk-in pieces reskinned at the same names and pivots. Issue #631, draft PR #637. The 2026-11-04 ruling ("variety of structure is more important than the color/skin/art for right now") is met: all four layouts ship.
  - U3 pilot, Vael + Ghorr: issue #632; Phase A is draft PR #635, which carries the hash for you to sign. This is item 28's `U3 go`. The live Meshy run still waits on your approval marker and `MESHY_API_KEY`.
  - Hub NPC portraits: 20 busts. Issue #633, draft PR #636. Race ruling `Like Dom's Wave Z`: plain human-looking working people as in the 88 Dom portraits; the Ashlaren steward is Ghorr (canon) from the U1 sheet; no other race is recorded, and item 28 (g) stays open. Found while briefing: the bible's Part II portrait template asks for a transparent bust, but the 88 shipped portraits are opaque. #633 matches the shipped set and raises the conflict in its PR.
- 2026-11-08 — Fifteen system-design questions for the two-week roadmap (`docs/roadmap-2026-11-08.md`; asked in session, each with best guesses plus one "random" option). The owner chose the recommended option on all fifteen. Every number stays PROVISIONAL. Cited elsewhere as SR1–SR15:
  - **SR1** Leaving Hollow: `Be witnessed`. One named NPC per hub hears your account and remembers you; repeatable once per hub per day; an act of Agreement, so it works without Wyneth (P2.8).
  - **SR2** Active Hollow: `Full package`. Casting refused, some dialogue options lost, no new recruits, no favourable Sway pricing, elective solo travel refused. Each clears on the first positive Soul write; the permanent ceiling stays (P2.7).
  - **SR3** Paradox routes: `Always listed`, as a normal option carrying its SOUL −N chip; the cost is the only gate (P2.1).
  - **SR4** Soul log: `Chapter end only`. During play the world reads Soul back; the full ledger shows on the chapter-complete screen and in the playtest export (P2.4).
  - **SR5** Enemy telegraph: `Coarse icon on all`. Every alerted enemy shows its intent kind; Sacred Clarity still adds target, aim and odds and locks it, as ruled 2026-10-29 (P3.3).
  - **SR6** Fleeing enemies: `Surrenders`. It drops its weapon in place; you spare or finish it; the outcome feeds Serai-Lun's reaction and the Agreement ledger (P3.11, P3.10).
  - **SR7** Losing an ambient fight: `Wake at the hub`. The nearest discovered hub; injuries kept; some coin lost; a Reputation cost with the faction that beat you. Sets the stake `globals/battle.gd` left open under FR-905.
  - **SR8** Downed companions: `Injuries only`, as built. No trust change, no death.
  - **SR9** Tones and casting: `On-tone bonus`. Wire `SkillCheck.tone_bonus_for` so held tones lower fizzle; no off-tone penalty. Closes item 27.
  - **SR10** Bypassed fights: `Same as winning`. Getting past a fight by talk, stealth or Soul pays its kill XP.
  - **SR11** Hostile Reputation bands: `Prices and doors`. Worse barter, refused services, closed dialogue options; no attacks on sight.
  - **SR12** Quest time: `No expiry` in Chapter 1. Time changes who is where, not what you can do.
  - **SR13** Party: `Swap at any hub`, at a tavern or inn between quests; benched companions keep their state (P4.1 draft).
  - **SR14** Companions leaving: `No, they stay` in Chapter 1; they react with barks and refusals only.
  - **SR15** Chapter 2 carry-over: `End-states only`. Flags for who lived, what you ruled, Soul, Renown and Reputation; party, gear and levels rebuild in Chapter 2. This replaces the default assumed on 2026-10-31 with a ruling.
- 2026-11-08 — Planning for the two weeks (asked in session): `Week 2, in parallel` (the P3.1 planner spike runs 11-16 to 11-22 while Phase 2 waits on prose review; it ships nothing, and P3.2 onward still waits for Phase 2 acceptance); `Phases 2–3 + new rulings` are filed as issues, and Phases 4–6 stay drafts in `docs/roadmap-issues-2026-10-30.md` until Phase 3 nears acceptance; `Conservative` milestone dates: Phase 1 11-19, Phase 2 12-02, Phase 3 12-22 (PROVISIONAL, roadmap §4.1).
- 2026-11-08 — ~~Item 27, how tones affect casting~~: answered by SR9 above; the row leaves §2.
- 2026-11-07 — Long Verge paymaster's afternoon spot (asked in session, found by the landing chain's whole-tree run): `Beside the Split Stone`. His routine spot (1400, 1200) stood on blocked ground, out of the player's reach. #593 moves it to (1453, 951), on the moor road at the stone's north edge: the nearest spot that is reachable and keeps him in view (checked in rendered frames). A new test checks every routine person on every painted map in every phase.
- 2026-11-07 — Item 36, the Lower Trial Hall rooms (#583; asked in session): `Played, approve it`. #583 is approved as built and joins the first merge batch; every number in it stays PROVISIONAL (mob count and spots, the 128 px hearing radius, the SLIP 40 latch, the 3 s fuse, the loot). Not ruled by this answer: its new prose (now item 37) and the PLACEHOLDER looks (the art lane). On the landing chain its Blasting Charge became Pandora id 633, because P1.2f already used 613.
- 2026-11-07 — Numbering note (landing branch `claude/land-rest`, merging the roadmap branch #528): items 27, 29 and 30 were each used twice while #528 and `main` kept separate lists. Open rows keep their `main` numbers (27 tones, 29 Hexgame atlas, 30 combat looks); the 2026-10-31/11-01 entries below for the earlier 27, 29 and 30 are marked "roadmap list". Rows 26 (R11) and 28 (unit art lane) come from #528 unchanged; row 9 stays closed (#527).
- 2026-11-04 — Item 35, building layouts. The owner, after the polished prototype: "the layout is good - we definitely need multiple different like building layouts : 1 floor small shop, 1 floor bigger inn style tavern with tucked away corners so they arent all just big boxy barns ... the variety of structure is more important than the color/skin/art for right now" (with Fallout 2 screenshots as references for structural variety only). A plan page with four floor plans and a clickable preview: https://claude.ai/artifact/1TVbWAnzJ6G113uWgqjFez. Three questions asked in session. (1) Which walls drop when the party is inside: the owner chose `Your room opens (Recommended)`: walls in front of the party's room drop to stubs, another room's wall turns see-through where it would hide part of that room, and the rest stay up. (2) Which layouts go in first: the owner chose `All four` over the recommended tavern and shop: the Wayhouse becomes a 16 × 13 tavern (replacing the 12 × 9 of 2026-11-03), the Ford Chandlery becomes a walk-in shop (its separate interior scene retires, as the Wayhouse's did), and a cottage and a warehouse are added. (3) Where they stand: the owner chose `Cottage + warehouse south` over the recommended spots beside the tavern and by the ferry: both go on open ground south of the Dom road. The cottage and warehouse are unnamed scenery: no owner, no story, nothing added to canon. Engineering choices stated on the page, not asked: every wall stands in the middle of the cells it blocks (inner walls have no footprint edge to follow), and the roof is computed from the outline (it rises from every outer wall, with ridges, hips and valleys), so the Wayhouse's gable ends become sloped ends.
- 2026-11-04 — Item 35, the walk-in prototype (PR #580). The owner, after the review page: "yeah thats much more what I'm thinking!!" Asked which buildings convert next (Kesselford's Chandlery; Kesselford and Ashlaren; every single-floor building; or polish the prototype first). The owner chose `Polish the prototype first`: the corner posts that showed above the roof, and furniture drawn for this camera. Built in PR #580: the kit renders at a 30° camera pitch, at which a floor cell is the exact 64 × 32 diamond (the sprite tool's 26.57° drew it 64 × 28.6 and put the roof about 15 px off the grid); the roof sits on the post tops; the counter, table, bench, stool and chest are kit pieces (plain boxes in wood tones, PROVISIONAL until the Blender kit). Units and props keep the sprite tool's pitch. Converting more buildings waits for the owner's word.
- 2026-11-03 — Item 35, shots through windows. After the walls were made to stop a line of fire, asked whether a window cell (a wall cell, so it stops a walk) should stop a shot too. Options: windows block (recommended), shots pass windows, or pass with a hit penalty. The owner chose `Shots pass windows`: a window cell stops a walk but not a shot, with no penalty. A corner cell lets a shot through only when both of its wall pieces have a window. Built in the same PR (`WalkInBuilding.blocks_fire_cells()`).
- 2026-11-03 — Item 35, fights inside walk-in buildings. Canon had marked the retired Wayhouse room `no_combat_zone: true`, while the Kesselford map allows fights. Asked after the build; the owner answered in session: "yeah fights can happen there". The walk-in Wayhouse follows Kesselford: a fight can start or spread inside it, and its walls block movement on the battle grid as any painted cell does. Painted cells never blocked a line of fire, so the build adds that: `tools/paint_blocking.gd` writes each walk-in building's wall cells into the map's combat terrain (`CombatTerrainLayer.blocks_fire_cells`). A shot through the doorway passes; a shot through a wall is blocked. The room's `no_combat_zone` flag retired with the room. Walk-in Wayhouse built as draft PR #580.
- 2026-11-03 — New item 35, from the owner's map feedback after PR #578: Long Verge is "a pretty good map, albeit small" with the fewest "clearly copy pasted" tile images (its road tiles still show); Hollowmere has "a ton of those tiles we need to blend more into the actual background map"; buildings should be ones "you can walk into without transitioning", like classic isometric CRPGs. Four questions asked in session; the owner chose every recommended option: `Modular kit (Recommended)` (floor, wall and roof pieces on the grid; the roof lifts and the front walls drop to stubs inside); `One prototype (Recommended)` (the Kesselford Wayhouse first); `Placeholders now (Recommended)` (agent placeholder pieces from the existing render tool, replaced later by the owner's Blender captures to a kit spec); `Soft blend pass (Recommended)` (all maps, no new art, before/after frames before the PR).
- 2026-11-03 — Item 35 walk-in plan (page with mockup frames: https://claude.ai/artifact/GJjChytsAWShKHGU9y1445). Three questions asked in session; the owner chose every recommended option: `One-cell wall line (Recommended)` (a wall blocks the row of grid cells it stands on, so today's movement and hex combat need no new pathfinding); `Grow to 12 × 9 (Recommended)` (room for a party of five, the keeper, the grain factor and furniture; the road sign moves about 80 px east); `Retire, redirect saves (Recommended)` (the door transition and the separate room go; a save made inside the room loads inside the walk-in Wayhouse on the Kesselford map). Found while planning: canon marks the room `no_combat_zone: true` while Kesselford allows fights; left open on item 35, not resolved. Ground blend built as draft PR #579.
- 2026-11-03 — Item 34 follow-up, after building #577: asked whether to enlarge the collision shapes the new grid walls copy (a house is blocked only along its front wall line; Dorthkor Road's pillars, cliffs, tents and carts have none). The owner's answer: `Full bases, all maps (Recommended)`: size each building and big prop to its base in the art, then repaint; walking changes the same way; all sizes PROVISIONAL; a separate PR after #577.
- 2026-11-03 — Item 34, H4: the FR-105a amendment ("Square grid positioning" → hex grid positioning; elevation and facing numbers unchanged), shown word for word (asked in session). The owner's answer: `Ratify as drafted (Recommended)`. Written into `docs/prd-amendment-tactical-layer.md` (FR-105a and its status line).
- 2026-11-03 — Item 34, after H3b (#575): asked to check, in the 5v5 demo, in Kesselford and in a fight of their own, the overlap of bodies on touching hexes, the floor grid's strength and area, the movement range (1 AP walks 2 hexes) and the hex wording. The owner's answer: `yeah thats all fine I guess lets keep developing !`. Taken as accepting the overlap (about 40% of a body), the grid at 0.24 in a fight and 0.10 while exploring over 3 cells past the farthest fighter (5 around the lead), the move range, #575's 19 hex strings, and #574's two strings ("Show hex grid while exploring" and its tooltip). Still PROVISIONAL (not asked): an odd-hex move rounds up; a push shoves 2 hexes; a pull needs a foe 4 hexes out on a hex axis; a working that marks N cells marks N hexes; the acting unit's rim at twice a hex; the seat walk at 260 px/s. Next: H4, the FR-105a amendment for ratification.
- 2026-11-03 — Item 34: `go: start H0 now` (asked in session, the recommended option). H0 is draft PR #571.
- 2026-11-03 — Item 34, the hex grid plan's rulings (asked in session). H-a hex size: `Fallout scale` (a hex is half a cell along each ground axis, about four per cell; the owner chose it over the recommended one hex per cell). H-a2 movement: `1 AP walks 2 hexes` (a turn covers today's ground; ranged reaches and radii double in hexes; melee is touching hexes). H-a3 bodies: `one hex each, slight overlap` (no art changes). H-b rows: `left to right` (pointy-top, squashed 2:1). H-c visibility: the owner's own answer, `option to toggle faint grid always on but by default its only combat` (a Settings toggle, off by default; fights always show the grid). H-d roll-out: `every map at once` (derived at load from the square layers). Plan: `docs/design/hex-grid-plan-2026-11-03.md`; the build waits on item 34.
- 2026-11-02/03 — Item 33, after the owner played the 5v5 demo (asked in session; all five recommended options). Reported: most units could not be moved and no ranged attack could be used (only the unit whose turn it is can act; the lines start 5–7 cells apart on 5 AP; spells sat under MORE), the combat screen is very busy, and the demo should be fully AI-run with outcomes that vary run to run. Hex grid: `plan first` (a Fallout-style hex grid over the current art, one grid for walking and fighting so a fight starts without a screen change; the plan comes for approval and is built as its own wave after the demo work). Crits: `add a provisional crit` (a landed hit whose roll falls in the lowest tenth of the hit chance does ×1.5 damage after armour and reads CRITICAL; a rolled miss reads DODGED). Dice: `every fight` (each fight draws a fresh seed; tests pin it, `scripts/test.sh` sets `SOUL_METER_FIXED_DICE=1`). Deployment: `drop it on the map` (fights on a map, the Trial Hall and the class demo, open in place; journey ambushes and off-map fights keep their deployment flow). Gate T-1: `win rate over 40 seeds` (each build wins at least 80% of 40 seeded fights per encounter, replacing the single fixed-dice win, since one unlucky crit could flip a close fight). Built on `claude/demo-ai-vs-ai` (draft PR #568); the icon hotbar with hover cards is draft PR #569; then the hex plan.
- 2026-11-02 — Item 32 (asked in session; all three recommended options). Finished greebles: `approve all` — the 84 sprites on the four contact sheets in `docs/qa/lived-in-2026-11-02/` are approved assets. Masters: `keep, like Dom` — the 117 MB commit stays on PR #565. Next for maps: `calm the ground first` — Kesselford's painted ground is calmed (no hue shift; highlights compressed, fine detail quieted) before the M6 roll-out. The owner's playtest judges the look.
- 2026-11-02 — Item 31 (asked in session): `approve all ~84` — the greeble asset list in `docs/design/map-lived-in-plan-2026-11-02.md` as written. Codex image_gen batches start, ground first; each finished batch comes back as a contact sheet for a second approval.
- 2026-11-02 — Lived-in maps (asked in session; all four recommended options). Request: overhaul the maps to read like Fallout's, with many small greeble assets so the world feels lived in. Greebles: `painterly batch via Codex` (the Dom props pipeline; the asset list is approved first, item 31, and each finished batch after). First map: `Kesselford, then roll out`. Density: `dense; small decor walkable` (small greebles are walk-through decor, bigger pieces are solid and give cover, routes and interactables stay clear; replaces the art bible's restrained field-dressing rule). Palette: `keep our gothic palette` (borrow Fallout's density, ground variety and clutter, not its colours). Plan: `docs/design/map-lived-in-plan-2026-11-02.md`.
- 2026-11-02 — After the owner played the chargen overhaul and the battle spoils (asked in session; all four recommended options). Reported: the one-screen chargen (PR #563) is "much better" and the right direction; balancing, polish and copy edits come later, so its strings stay draft. The post-combat loot screen is much better. Combat next, on `claude/combat-polish` (stacked on #556): clicking a creature out of reach walks the unit into reach and acts as one order; when the AP covers the walk but not the action: `preview, then refuse` (hover shows the path and "Move n + Strike m = t AP"; a plain ground click still moves). 5v5 demo with one unit per class: `you lead 5, AI runs 5` (a class-aware enemy AI that uses its own kit). Animation: `motion on current art` (tween motion on the existing idle frames; real walk/attack/cast frames go on the art list). Effects: `one look per tone + class flourishes` (per-tone cast, travel and impact shared by every spell of that tone, plus a flourish per class command).
- 2026-11-02 — After U3 opened (asked in session). Mythic rarity frame: `amber edge` (the audit had misread the solid amber tile as a selection; mythic now gets an amber edge on the dark well, like rare's violet edge; folded into #562). PR #562 and #561 draft strings: `approve all`. The journal's empty "Quests entered" column: `hide while empty` (folded into #562). Next: `wait for your playtest` of U1–U3 before more PRs are stacked; playtest notes fold into the open PRs.
- 2026-11-02 — After the owner's playtest of U1–U3 (asked in session; all four recommended options). Reported: convo UI and the Four Arms recruitment screen much better; inventory items could not be dragged; battle spoils opened behind the combat HUD; QUICK START and RANDOMIZE work. Fixed in #562: inventory click and drag (the slot frame swallowed the mouse; a drop now equips and swaps), and screens opened on top now draw on top, with the spoils an opaque window. Combat HUD (the fight was played without #552/#556): `add them, then declutter` — every element names something you act on, the rest goes behind BREAKDOWN (B); the combat stack is in the playtest build and the declutter is folded into #556. Character creation: `one screen, tabs, ready anytime` (every choice pre-rolled, tabs Origin · Calling · Measures · Name in any order, portrait and live summary always visible, BEGIN from any tab; plan and mockup for your approval before the build). Class preview: `ability tiles with hover cards` from the existing ability tables (gaps listed, never invented). Prop scale: `all interiors` against the 112 px adult; art faults a scale cannot fix (front-on plank floor, wall lanterns mid-room, the trial hall's placeholder gate bands, already ruled "with the art pass") go on your art list.
- 2026-11-02 — UI rework next steps (asked in session). PR #559's 9 draft strings: `approve all` (RECORDED, SOUL, RENOWN, INFAMY and the five lock-reason lines). Order: `U2 and U3 together` (U2 field HUD, then U3 panels straight after, each its own PR, without waiting on #559's review). Key-hint strip: `hide after first use` (each hint goes once its key is pressed; a Settings toggle brings the strip back). Party line: `portraits + bars` (small portrait, HP and Breath bars per member, sized for six; numbers on hover or focus). U2 built as draft PR #560; U3 as draft PR #562 (items 1–5) and #561 (item 6, chargen stack).
- 2026-11-02 — Chargen overhaul plan, PR #563 (asked in session; both recommended options). Plan and mockup: `approve; build it` (one screen, tabs, opens on CALLING, slices B1–B5). Tones in the preview: `show it honestly` ("Your tones" plus "+N in other tones", hotbar fill unchanged, no combat rule change); the mechanic is item 27.
- 2026-11-01 — Playtest shortcut and the UI rework (asked in session). Character creation quick path: `Add QUICK START`, built as draft PR #557 (stacked on #550): a debug-build button on page one that rolls every leaf, names an unnamed hero `Tester` and accepts into the game. The 2026-11-01 request for a heavy rework of the UI buttons and info was meant for Soul Meter, not Site K (an earlier session had routed it to Site K's M8). Plan in PR #558 (`docs/design/ui-rework-plan-2026-11-01.md`), with rulings: locked dialogue choices, `only earnable locks` (skill/attribute check, standing, Renown or Soul locks stay visible, dim with their reason; quest-state, flag, NG+ and patron locks are hidden; an authored tag overrides); choice effects, `exact numbers` (mono chips read from the branch's mutations, the prose promise on the focused choice only); skill-check odds, `show your chance`; plan `approved; U1 first` (conversations, then the field HUD, then panels, each its own PR). Numbers in conversations: `today supersedes` — showing odds and exact effect chips overrides the 2026-08-28 Wave 0 ruling 2 ("tagged, no numbers") for conversations; `docs/fallout2-adoption-spec.md` marks it superseded; field notices outside a conversation stay non-numeric. U1 built as PR #559.
- 2026-11-01 — Combat bar follow-ups to PR #552 (asked in session). Commands: `8-slot hotbar, auto-filled`, built on `claude/combat-hotbar` (stacked on #552). Keys 1–8 fire the slots. The default fill is Strike, Guard, the class signature, Defining Strike, the two cheapest usable weapon arts and the two cheapest usable spells (`keep as built`, asked after seeing the warden-fight fill on PR #556). Slots stick for the battle and dim while locked. A command chosen from MORE takes the least-used slot, and a resolution, Defining Strike or parley that opens up joins the bar on its own. #552 draft strings: `approve all` (the 17 listed in the PR). #550 button label: `RANDOMIZE`. Trial Hall gate art: `with the art pass` (#552 merges with the placeholder gates).
- 2026-11-01 — Combat action count (asked in session, PR #552: ~25 usable actions at level 1): **option A, a hotbar** — "We will go with option A with like additional hotbars 1-9 or something." The bar shows a 9-slot hotbar bound to keys 1–9 with additional hotbar pages; every other action stays reachable under MORE/ALL. Presentation only; class kits unchanged. Page count defaults to 3 (agent default, owner may change).
- 2026-11-01 — Combat bar details (asked in session): **B** opens the breakdown and **Space** ends the turn; the bar must fit without clipped labels down to **1366 px** wide; the weather chip **stays on the turn strip**; the combat-start sound **keeps the reused heavy bell** for now (a dedicated cue goes on the audio list).
- 2026-11-01 — Combat presentation (asked in session, after a screenshot of the Trial Warden fight: "I don't really want combat to go to a separate screen, you know, the way Fallout 2 does it"): **one bar, both modes** — the field HUD's bottom bar stays in combat and grows its combat parts (AP, actions, END TURN, message log); no side or top panels; the map stays full-screen. **Detail on hover, breakdown behind a toggle** — hovering an enemy shows name, HP, hit % and damage; the accuracy/power breakdown and attunement panel open on demand, closed by default. **Field camera, follow the actor** — no reframing, zoom or stage window; the camera pans to whoever acts and the player scrolls freely on their turn. **Bar change plus a short cue** — the bar's combat parts slide in with a brief edge vignette, a combat sound and a one-line log entry. Applies ruling 6 (same-map combat); no rules change.
- 2026-11-01 — Slice F icons (asked in session, PR #549): **the 18 item icons are approved** as shown on `docs/qa/item-icons-2026-11-01.png`. New requests the same day: a **randomize-all** control on character creation, and a **dev room** reachable from the title menu for play-testing new work without the full start-up.
- 2026-11-01 — Item packet build gaps (asked in session): **grid and stack follow the existing pattern** — food and materials 1×1, stack 10 (5 for bulky forge coal and grain meal); tools 1×1 stack 1, except Tent Pegs stack 5 and Map Case 1×2. **18-icon batch approved** — 256×256 painterly inventory icons with alpha in the existing Wave AE style, one per accepted item, generated with provenance; the owner sees a contact sheet beside existing icons before they ship.
- 2026-11-01 — P1.4 weapons (asked in session, after the item 29 (roadmap list) packet `docs/qa/weapon-stat-draft-packet-2026-11-01.md`): **flat bonuses**, PROVISIONAL — Forge Hammer +2 attack; Roadwarden Spear +1 attack, +1 defense; Taubstummer Axe +3 attack, −1 defense (on the existing +2 scale of flank, cover and balance; the packet's own recommendation was zero). **Per party member** — each member gets their own equipment slots; the save format and inventory UI change accordingly, and saves with the old flat record migrate it to the protagonist.
- 2026-11-01 — Items 29 and 30 (roadmap list; asked in session, answered inline): 29: **b** — an agent drafts a PROVISIONAL combat stat table for the three equippable weapons (`forge_hammer`, `roadwarden_spear`, `taubstummer_axe`) as a review packet; nothing ships until the owner accepts it; unblocks P1.4 (#533). 30a: **accept all** — the 18 items and 6 loot tables in draft PR #546 are approved for implementation through Pandora with the repository tools. 30b: **approve as is** — the six shop strings in #543. 30c: **move to townsfolk** — the two Dom pockets added in #544 move from Hadrik Vale and Sella Varn to unnamed Dom townsfolk with a natural skill (Slip/Tread); Bellow-as-pickpocket is withdrawn. 30d: **hubs too** — Long Verge and Hollowmere count as hubs as well as wilds and get full hub density (PROVISIONAL ≥4 locks, ≥3 pockets, ≥4 loot-table containers each). 30e: **now, natural checks** — close the distinct-skill gap to the PROVISIONAL 15 with object skill checks where an unused skill fits naturally; no stretched mappings.
- 2026-10-31 — Item 28 (b) sheets and (c) (asked in session): `accept it all! c go` → all 78 U1 rulings accepted as proposed (recorded per race in `docs/art-aesthetics-bible.md` Part III as “Accepted 2026-10-31”; kit proposals in the PR #539 sidecars), which also answers (f) race height factors (Ghorr 1.15, Orthos 1.1, Kaan 0.9, others 1.0) and Ghorr weapon arms per kit, and (h) no faction colour for Haeren, Vhorr, Fickah. (c) go: U2 (shared pipeline P0–P1) dispatched to Codex. Not yet given: `MESHY_API_KEY`; not yet approved: the U3 Meshy batch.
- 2026-10-31 — U0 and U1 delivered (same day): PR #538 (U0; Claude found and fixed a regression where the two trial enemies, which ship art without a manifest row, would have fallen back to crowd sprites) and PR #539 (U1; 23 of 34 approved generations used; owner-list pointer kept here, not on the art branch). Both stacked on #528.
- 2026-10-31 — Item 28 (b) (asked in session): `b go` → the U1 identity-sheet batch approved under the bible's draft policy and dispatched to Codex as #537 on branch `codex/unit-art-u1` (bounded: 17 sheets, ≤34 generations, Codex built-in image tool, drafts only). Approval of the finished sheets is a separate ruling and gates U3.
- 2026-10-31 — Item 28 (a) (asked in session): `yeah that looks good - lets get codex to work on it` → U0 (code contracts, no art) dispatched to Codex as #536 on branch `codex/unit-art-u0`. It does not answer (b) the U1 identity-sheet batch or (c) P0; both still wait.
- 2026-10-31 — Unit art lane (asked in session): `can we write up some detailed instructions for Codex to generate art assets for this game … models for the different races … incorporate all the classes` → `docs/handoff-art-units-codex.md`, the go-ahead to *plan* the `CODEX_ACTION_PLAN.md` M6 unit-model lane: seven Chapter 1 race bodies × ten class kits × role dressing, player sprite resolved from ancestry and class, crowds on the canon Dom mix, enemies bespoke, no Hollow body. It approves no generation batch; the gates and the anatomy decisions only you can make are item 28.
- 2026-10-31 — Item 27 (roadmap list; asked in session): `Ratify docs/game-identity-addendum-2026-10-31.md §1 as proposed.` The three extensions (first proven combat moment is C with a grounded companion reaction; exactly three unavoidable set-pieces with every other combat bypassable by talk, Tread or Soul; playable Hollow with strong, legible reasons to recover through Agreement) now sit in `docs/game-identity.md` under “Addendum 2026-10-31”. The addendum's §2 stays implementation under R13–R15.
- 2026-10-31 — Item 26 (asked in session): `26: R1 yes; R2 per scene; R3 down; R5 approve, five; R6 four; R7 yes; R9 defer; R10 defer; R12 yes; R13 0.5; R14 yes; R15 C+reaction; R16 yes`. R7 in full: ≥15 of 22 skills incl. Bellow, ≥5 instances per verb, per hub ≥4 locks / ≥3 pockets / ≥4 containers (also answers 11a and 11c). R4 and R8 were already fixed; R11 stays open until Phase 5 and is all that item 26 now holds. Answers ratify each recommendation's shape; tuning numbers still marked PROVISIONAL (Paradox costs, Breath pools, band names) remain under items 5 and 11.
- 2026-10-31 — Roadmap revision-2 direction (asked in session): `C for sure or D or maybe those two are combined` settles C—alerted mobs streaming into the CT order—as the required proven beat and leaves D conditional on a grounded cause; it does not settle the Phase 3 party/reaction composition (R15) or authorize a hostile companion turn. `yeah that sounds good for now` settles three unavoidable combat set-pieces, one per main-quest ruling, with every other encounter bypassable by talk, stealth or Soul; it does not approve the three encounter identities, the Hollowmere narrative bridge, or the per-encounter bypasses (R14). `definitely C but the negatives should make them very incentivized to try and get UnHollowed` confirms Hollow as a permanent playable state and requires strong, legible reasons to recover; it does not set the ceiling ratio (R13), exact negatives, recovery amount, or recovery mechanism. `like 20 hours` sets the planning capacity at approximately 20 owner hours per week; it does not establish review throughput or delivery dates. `somewhere between C and A` sets a prose-first, readable-and-consistent polish bar rather than a cinematic one; it does not approve the exact P6.3 cuts (R16). The design-binding statements are proposed for ratification as item 27 (`docs/game-identity-addendum-2026-10-31.md`).
- 2026-10-30 — Item 9, the rest (review page part two): 32 of 34 items approved: class signature blurbs, combat buttons 68–73, the Hollowmere NPC documents and greetings, the quest text, trial gauntlet names, and Themka's hook summary. Two redlines. Read Aloud now reads "While Reveal is prepared, allies' spell forecasts show their true terms this round." (the round limit stays). Sacred Clarity becomes a **scan**: "…its target, aim, weakness, resistance and odds are shown, and it is held to them." The scan names every defining weakness and marks it discovered, as a passed check would; it shows the enemy's element and the elements it resists (itself and its two wheel neighbours); the lock stays. **Item 9 is closed.**
- 2026-10-30 — Item 9, dialogue prose (asked in session, review page): `all approved`. 43 blocks across 12 files: `hollowmere_side_quests`, `council_elder`, `lower_trial_hall`, `main/unanswered_roar`, `dom_fame_reactions` (Fame and Karma routes), `marshal_coiljaw` and `iris_illepah` read-backs, Themka Gaath's context line (`dom_townsfolk`, regenerated from canon), and the four `locations/*` ambient files. Their PROVISIONAL markers became a canon-reviewed note. The rest of item 9 stays open.
- 2026-10-30 — Item 25 (asked in session): place `Hollowmere stake` (the Reed Landing; giver Mender Corrin Vell); outcomes `hold vs file` — `hold-the-stake` re-Agrees `hollowmere-reed-landing` (+8 Soul, Menders +6, Karma +5) and `file-the-true-reading` sends the honest reading to Verspch (Menders +4, Karma +5, no Soul); zone `−15, 5×3 cells` at the instrument stake. Every number is PROVISIONAL (item 5), and the prose is under item 9.
- 2026-10-29 — Places re-Agreed (#520, asked in session; packet `docs/places-reagreed-packet.md`): R1 `AccordZone + agreement_id`; R2 `quest outcome` (`restores_agreement`, field verb later); R3 `full lift, +8` (the negative delta lifts permanently; +8 is PROVISIONAL, item 5); R4 `mechanic only for now` → item 25. Built on `design/520-places-reagreed`.
- 2026-10-29 — Acts of Agreement (#519, asked in session): scope `side + companion quests` (places re-Agreed → #520); `+8 each` (PROVISIONAL, item 5); Dom outcomes Rainbound `restore-the-entry`, Unclaimed Bed `return-the-name`, Cold Bowl `bring-them-home` (plus living-tag's `restore-the-name`); companion quests `either answer` returns +8 once per companion. Also: ship gates #93/#301/#175/#282/#106 `keep open`; #299 and #242–#245 `close as deferred post-gold`; #112/#115 `owner exports the design files`.
- 2026-10-29 — #285 slice 5, enemy intents (asked in session): Sacred Clarity `1 Clarity, 1 AP` (Fading = Clarity per the vault); binding `locked` (target and aim held for the enemy's next turn; re-plans only if they close); telegraph `action, target, aim, odds`; Read Aloud `shared reveal, this round`. Packet `docs/enemy-intents-draft.md`; issue #517; wired in draft PR #518.
- 2026-10-26 — #285 slice 4 (asked in session): Reflection `arm it, reflect next attack` (once per battle, 50/50, "spell" became "attack"); Last Washing `auto, strikes the name`; Debt of Arms `pay 6 HP: +6 damage`; Second Casting `auto on a fizzle`; Tuned Thunder `top storm row = crit`; Sequenced Verdict `18 dmg in 3 rounds, 1/battle`; The Unspoken Term `Cash In + cast condition` (a cast contract cannot trigger until enemies cast); Sacred Clarity and Read Aloud `defer to an intents slice`. Wired in draft PR #516.
- 2026-10-26 — #285 slice 3 (asked in session): Pocketed Gear `next Jam is free` (a waiver; the Gauge never rises, ruling 3 holds); Even Hand `fizzle steadies you` (first fizzle each battle returns to Balance); Spectacular Failure `ally within 2 tiles`. Wired in draft PR #515.
- 2026-10-26 — #285 slice 2 (asked in session): Steadier Hand `auto-redraw lowest` (once per battle a lowest-row Attribution draw is drawn again; no new UI); Second Footing `forgive once, reword` (once per battle the unbalancing repeat is forgiven; blurb drops "a third time"). Wired in draft PR #514.
- 2026-10-25 — Karma (`karma`): scale `Doctrine 5 = 1.0×` (Karma lands as base × Doctrine / 5; Upright reachable from Doctrine 3); perk Karma gates `on` (item 22's `wait` lifted now that Karma has writers); Dom Karma routes `yes, provisional prose` (Gerren, Orrik at Troubled; Holst at Upright; under item 9). Wired in draft PR #513.
- 2026-10-25 — Item 24: `24: as proposed` — +1 on each level-2 resource perk (Scars, Hunger, Failure Tokens, Sentences, contracts, Clarity start and cap), Feed the Husk refunds 1 Hunger, the three delay perks are 20 CT. Flag B: Longer Ledger becomes "the first name to pay each battle pays twice". Flag C: Named Storm becomes "draw twice, keep the higher" (item 6 adopted the tailed table). `docs/perks-draft-285.md` §6.
- 2026-10-25 — Item 6: `6: ratify B11` — `MAX_SCARS` 5 → 3, `VhorrHunger.MAX_HUNGER` 5 → 3, both Breath refunds (Vhorr, Haeren) 1 → 3, Attribution table → tailed `[1, 1, 2, 2, 3, 6]`; the other eight constants stay as shipped. The B11 flags (Dom-inert Instructive Failure, Locksmirk's unreachable upside, the 95 % clamp) stay open design questions.
- 2026-10-24 — Item 23: names ok — "Wilds", "Dorthkor Road", "Wound Lip" stay as written in canon by PR #507.
- 2026-10-24 — Item 22: `perks: approved`, `perks karma gate: wait` — the four Karma-gated capstones ship ungated and gain their gate when Karma is wired. Unblocks #285 (Claude implements; no Codex per the 2026-10-23 instruction).
- 2026-10-24 — Item 21: `karma acts: approved`, `karma theft cap: 25` — `docs/karma-acts-draft.md` is the table to wire.
- 2026-10-24 — Item 20: as recommended — Fame raw (not Decorum-scaled), keep the RFC tier floors, keep +3 per won group.
- 2026-10-22 — Item 18 (#342): A1 + B1 — optional facets on the location document plus a `weftlumin.route.v1` document per route; the location id wins, one v9 → v10 save migration. Codex handoff follows.
- 2026-10-22 — Item 17: 56 merged, clean worktrees removed; 12 merged-but-dirty refused without `--force` (`soul-meter-wt/{a5,b0b,bw,bw2,c3,c4,c5,c6,c8,ct-hang,integrate,perf-282}`) and 20 unmerged kept; 33 registered now.
- 2026-10-22 — Item 15: Gemini art pipeline dropped for gold; #298 post-launch (close under item 19); PR #457 icons stay under art review.
- 2026-10-22 — Item 11b: yes, a wild same-map fight ends when the party leaves the alert radius; set pieces stay committed. Filed as #506 (ratification of the shipped D7 rule).
- 2026-10-22 — Item 10: (a) `bellhouse_repair` keeps one ending; (b) go — read-back lines for `field_debt` and `loamroot_sprigs`, PROVISIONAL under item 9.
- 2026-10-22 — Item 4: Kesselford, Ashlaren, The Long Verge and Hollowmere ratified as authored, names and values (balance pass may tune). Vault entities for the 20 NPCs follow; #500–#503 merged 2026-10-21.
- 2026-10-22 — Item 2: as ruled 2026-10-16 — cap **6**, perks at 2/4/6, suspended stubs pay no quest XP. `CHAPTER_LEVEL_CAP` and `QuestRegistry.turn_in` changed in PR #505.
- 2026-10-22 — Item 1: **B** (tier gates on existing surfaces) plus `karma acts: yes` (table drafted for review). Packet §4.1–4.3 sub-rulings moved to item 20.
- 2026-10-22 — Item 3 struck (D9 decision time, #282): already ruled on 2026-10-16 with the FR-904 gate: frame-time p95 is the gate, the 2 ms per-decision line is an advisory regression signal, not a budget to hold or lift (issue #282, `docs/ship-plan-2026-10.md` §7). The item was re-asked on 2026-10-20 without that ruling in view.
- 2026-10-20 — Item 16: the 2026-10-19 batch committed on `feat/c3-long-verge` (journal/standing backdrop, quest-audit fixes, three dialogue read-backs, Yothmeru tier gates, owner docs).
- 2026-10-16 — Four location rulings recorded in `docs/ship-plan-2026-10.md` §Owner decisions 5–8 (PR #500).
- 2026-10-09 — Chapter 1 level cap 7, kill XP scaled by level gap (`docs/progression-bound-packet.md`).
- 2026-10-06 — Enemy curves and ±15 % wild variation (#412, `docs/enemy-curve-packet.md`).
- 2026-09-08 — "Roll with it": enemy stats vary in the wild; the question stays unsolved on purpose.
- 2026-09-04 — Ship plan intake: episodic Chapter 1 first; stubs visible in-world; Gemini for images.
