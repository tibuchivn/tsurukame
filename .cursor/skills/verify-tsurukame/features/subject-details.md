# Subject details

Detail page for a radical, kanji or vocabulary item: meaning, reading, components, mnemonics, notes, synonyms, SRS stage.

## Sub-features
- Meaning/Reading sections, radicals list, explanations with highlighted terms
- SRS stage chip (e.g. `Burned`)
- `Add note`, `Edit synonyms` controls
- Mazii Han Viet / Vietnamese meanings (local addition, see `MaziiClient.swift`)

## How to get to it (user POV)
Tap an item in search results, the catalogue, or a review summary; or open a `tsurukame://` link.

## Driving it with verify.sh
1. From the dashboard: `scripts/verify.sh link kanji/水`; `sleep 5`; `scripts/verify.sh shot kanji-water`.
2. `scripts/verify.sh labels` expects `Water`, `すい`, `MEANING`, `READING`, `RADICALS`, `Back`, plus a stage label.
3. Also try `link subject/440` (radical "Ground") and `link vocabulary/<word>`.
4. `tap Back` until the dashboard.
Proof: screenshot of the page plus labels containing the expected meaning/reading.

## Gotchas
- Links to subjects not in the local cache silently do nothing (check `logs`).
- Each link pushes another page on the stack.
- Don't tap `Add note` / `Edit synonyms` and save: that writes to the real account.
