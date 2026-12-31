# Dashboard

The home screen after login: user header, reviews/lessons cards, upcoming-reviews graph, extra study, current level progress.

## Sub-features
- Header: user name, "Level N · M kanji learned", `Search` and `Settings` buttons
- Reviews card (count, `Start`) or "All caught up on reviews"
- Lessons card (count, `Pick`, `Start`)
- Upcoming reviews graph and "Next level-up review"
- Extra study rows: "Review recent lessons", "Review apprentice leeches", "Review all leeches"
- Current level progress ("Radicals", kanji...)

## How to get to it (user POV)
Launch the app while signed in; it is the first screen.

## Driving it with verify.sh
1. `scripts/verify.sh up`, wait ~10 s, `scripts/verify.sh shot dashboard`.
2. `scripts/verify.sh labels` and expect: the user name, `Level 37 · ...` style header, `Lessons: N, ready`, `EXTRA STUDY`, `CURRENT LEVEL`, `Search`, `Settings`.
3. Back to it from anywhere: `tap Back` repeatedly.
Proof: screenshot shows the header with the real account name and counts that match `labels`.

## Gotchas
- Counts come from the account's real state and change over time; assert presence/format, not fixed numbers.
- The first ~10 s after launch show a black screen, then a sync.
- Mac Catalyst/iPad use a split view (`MainSplitViewController`); this skill only covers iPhone.
