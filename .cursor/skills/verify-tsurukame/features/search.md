# Search

Search all subjects by meaning, reading or kanji from the dashboard.

## Sub-features
- Free-text search matching English meaning and romaji readings (`mizu` finds 水)
- Results list with SRS badge/level chip; tap opens Subject details
- `Cancel` and `Clear text` controls

## How to get to it (user POV)
Dashboard header, magnifier button.

## Driving it with verify.sh
1. On the dashboard: `scripts/verify.sh tap Search`; `sleep 3`.
2. `scripts/verify.sh type mizu`; `sleep 3`; `scripts/verify.sh shot search-mizu`.
3. `scripts/verify.sh labels` expects results such as `Water`, `みず`, `Congratulations`.
4. `scripts/verify.sh tap Cancel` to close.
Proof: screenshot with `mizu` in the field and the matching results; labels listing them.

## Gotchas
- Must start on the dashboard; the label `Search` is absent on other screens.
- The software keyboard covers the lower results in screenshots; rely on `labels`.
- `type` goes to whatever field is focused; verify with `shot` first.
