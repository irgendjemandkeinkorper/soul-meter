# Template — owner decision

Use this for every decision that waits on the owner. It goes in `docs/owner-decisions.md`, in
§1 to §4. The owner answers with one line, so the item must be readable without opening anything.

`python3 tools/lint_owner_decisions.py` checks the shape. CI runs it.

## The shape

```
### <number>. <The question, as one plain sentence?>
**Blocks:** <what waits on this, or "nothing"> · **Your time:** <N> min

- **A (recommended):** <what happens. The main reason for it. The main cost.>
- **B:** <what happens. The main reason for it. The main cost.>
- **C:** <what happens. The main reason for it. The main cost.>

**Answer:** `<number>: B`
[<references: issues, pull requests, design documents, frames>]
```

## The rules

1. **Three options.** Use two only for a true yes or no, and write **Yes/no** at the end of the
   `Blocks` line, after another ` · `.
2. **Sixty words or fewer per option.** Say what happens, its main advantage and its main cost.
3. **One option is marked recommended.** If the design document recommends none, mark none and add
   the line `**No recommendation:** <why>` after the options. Never invent one.
4. **Plain language in the question and the options.** No issue or pull request numbers, no rule
   codes, no "PROVISIONAL", no file names. All of those go in the bracketed reference line.
5. **One decision per item.** Two questions are two items, or two letters of one item with their
   own options only when one answer settles both.
6. **Detail lives elsewhere.** Link the design document. If there is none, write a packet in
   `docs/owner-packets/<number>.md`.
7. Numbers are never reused. Take the next free one, counting open pull requests too.

Something only the owner can do (play a build, run a machine, book people) uses the same shape.
Its options are when or how to do it.

## Worked example

### 67. When does the once-per-scene reroll come back?
**Blocks:** nothing · **Your time:** 1 min

- **A:** It comes back each time the party enters a map. Players see it often and remember they
  have it. Leaving and coming back refreshes it for free.
- **B:** It comes back each morning, once per map. Leaving and returning gains nothing. Players must
  rest or wait to use it again in the same place.
- **C:** Keep today's rule, once per map for the whole game. Nothing needs building. Most players
  will use it once and forget it exists.

**No recommendation:** the audit that found this did not weigh the options.
**Answer:** `67: B`
[audit of 2026-11-22; expert skill rank reroll]
