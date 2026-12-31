# Reviews and lessons

The core study loop: answer review questions (meaning/reading) and learn new lessons, with answer checking and SRS upload.

## Sub-features
- Review session (`ReviewViewController`): question, answer field, correct/incorrect feedback, summary
- Lesson picker (`Pick`, `Lesson picker`) and lesson/quiz flow
- Extra study sessions (recent lessons, leeches): no SRS upload

## How to get to it (user POV)
Dashboard `Start` on the Reviews or Lessons card, or `Pick` for lessons; or `link reviews` / `link lessons`.

## Driving it with verify.sh
Not driven in the seed run. Safe reads only: `scripts/verify.sh tap Pick` then `labels`/`shot`, then `tap Back`. For answer-checking logic use the unit tests (`ios/Tests/AnswerCheckerTest.swift`) and snapshot tests (`SessionAndSettingsSnapshotTests`) instead.

## Gotchas
- Submitting a review or lesson answer in the clone uploads to the real WaniKani account. Do not do it unless the user explicitly provides a throwaway account.
- Extra study sessions (leeches, recent lessons) are the only flows that don't write progress; still verify that on the screen before answering.
- `Start` is disabled when 0 items are available (dashboard shows "All caught up").
