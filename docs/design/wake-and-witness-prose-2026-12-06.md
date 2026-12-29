# Wake lines and witness prose: drafts for the owner's edit

**Status:** APPROVED 2026-12-28 (owner item 54). The wake line is **option B** and is in the
game. The three witnesses' lines are approved as drafted; #601 builds them.

**Rulings this answers** (`docs/owner-decisions.md` §5, 2026-12-06):
- **Item 38:** `10%, as built, Claude drafts`. 2–3 wake lines for an ambient defeat.
- **Item 40:** `Approve; same; Claude drafts`. Each witness gets four pieces: an offer line,
  a scene, an already-done line and a journal lead. A witness reads the same for everyone.

**Sources.** The drafts use only what is already authored:
- each witness's canon entry under `canon/<hub>/characters/`
- `docs/design/witness-list-2026-11-08.md`
- the vault's "being witnessed and remembered by others" (`cosmology/souls.md`)

They invent no rite, office or fact. The player-facing state name is the one the game already
shows: **Hollowed**.

---

## Item 38: the wake notice (SR7)

**When it shows:** once, on arrival at the hub after a lost ambient fight. The arrival is
`GameFlow`'s pending defeat wake.

**What else already shows:**
- The combat log says "The company falls back and recovers to half strength."
- The Reputation entry shows its authored `loss_cause` through the consequence notice.

**What this line adds:** the place, and the coin.

**Slots:**
- `{hub}`: the hub's display name.
- `{gp}`: the gp taken, 10% of carried gp.

When `{gp}` is 0, the second sentence drops.

| Option | Line | Reads as |
|---|---|---|
| **A** (recommended) | "You come to in {hub}. {gp} gp did not make the trip back." | Plain, a little dry. It says where and what, and nothing about how |
| B | "You wake in {hub}, sore and lighter by {gp} gp." | Shortest, one sentence. The gp reads as part of the bruising |
| C | "{hub}. You don't remember the road back. Your purse is {gp} gp lighter." | The most mood. The lost road matches a defeat the player did not see end |

**Zero-gp forms:**
- A: "You come to in {hub}."
- B: "You wake in {hub}, sore."
- C: "{hub}. You don't remember the road back."

---

## Item 40: the three witnesses (SR1)

**Slot:** `{name}` is the protagonist's display name. The witness repeats it back, and the
repetition is the remembering (witness list, "What each witness needs").

**Cadence:** once per hub per WorldClock day (SR1). Each scene is **2–4 lines**; the player's
choice line is the account they give.

### Dom: Irka Stonebreath, Hospice scar keeper, River Shrine Hospice

Authored: "Irka keeps the trial-broken names." The call site is `~ dom_irka_stonebreath` in
`dialogue/dom_townsfolk.dialogue`.

- **Offer** (a choice shown only while Hollowed): "Tell Irka your name, and ask her to keep it."
- **Scene:**
  - Irka Stonebreath: "Sit. Say it plainly, and I'll write it plainly."
  - *(player)* "My name is {name}."
  - Irka Stonebreath: "{name}. Came in on their own feet and said it themselves. That goes in
    the book with the others."
  - Irka Stonebreath: "Someone in Dom knows you now. Come back if it starts to slip."
- **Already done** (same day): "You're in the book today, {name}. Ink keeps. Come back
  tomorrow."
- **Journal lead:** "Irka Stonebreath keeps the trial-broken names at the River Shrine
  Hospice in Dom. Being known by someone may help you hold together."

### Kesselford: Mender Ivo Threnlow, Wayfare-Mender, Mender Stone

Authored: he "counts the notes that come back late", and sings in a pair "so someone is
there to catch the note that does not come back". This is new dialogue: he has warm and
hostile lines only.

- **Offer:** "Ask Ivo to listen to you."
- **Scene:**
  - Mender Ivo Threnlow: "Say it once, all the way through, the way you'd sing it. I'll catch
    what comes back."
  - *(player)* "I'm {name}."
  - Mender Ivo Threnlow: "{name}. Late, but it came back. I counted it."
- **Already done:** "I've counted you once today, {name}. Let it rest until the next dawn."
- **Journal lead:** "Mender Ivo Threnlow sings the ford at Kesselford's Mender Stone and
  counts the notes that come back late. Ask him to listen."

### Ashlaren: Warden Tamsin Flatbell, Bell warden, Weighing Square

Authored: she "rings the shrine-bell to seal honest measure and keeps the list of flat
days". This is new dialogue: she has warm and hostile lines only.

- **Offer:** "Ask Tamsin to write you down."
- **Scene:**
  - Warden Tamsin Flatbell: "I keep a list of the days the bell sounds flat. I can keep a line
    for you. Go on."
  - *(player)* "Write down {name}."
  - Warden Tamsin Flatbell: "{name}. Same ink as the flat days, different page. Honest measure:
    someone weighed you and wrote it down."
- **Already done:** "You're on today's page already, {name}. It won't fade before the evening
  weighing."
- **Journal lead:** "Warden Tamsin Flatbell rings the shrine-bell in Ashlaren's Weighing
  Square and keeps a list. Ask her to put you on it."

---

## For the owner

1. **Item 38:** pick A, B or C, or edit one.
2. **Item 40:** edit any line. Three checks are worth a look:
   - Irka's **"the book"**. Canon says she keeps the names, not where. "The book" is the
     plainest reading, but it is a new object.
   - Ivo's **"until the next dawn"**. It leans on his authored dawn singing.
   - Tamsin's **"evening weighing"**. Her routine has her at the bell in the evening; canon
     does not say a weighing happens then.

**Unchanged by this doc:** the Soul amount for one witnessing (#601, item 5) and the
once-per-day flag.
