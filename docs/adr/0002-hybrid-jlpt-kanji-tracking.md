---
status: accepted
---

# Hybrid JLPT N5–N1 Kanji Tracking (Manual Tap + Anki Easy Auto-Mark)

The learner focuses on spoken fluency rather than isolated kanji rote memorization, yet wants accurate visibility into JLPT N5–N1 kanji coverage. We store a dedicated `kanji_progress` table recording `(char, source, learned_at)` where learners can manually toggle any kanji in the JLPT grid or dictionary popup, and grading an Anki card `Easy` automatically extracts and marks any CJK kanji characters on that card with `source = 'anki_easy'`.

## Considered Options

- Automatic-only tracking derived purely from Anki review history.
- Manual-only checklist disconnected from deck study.
- Hybrid tracking combining manual toggles with Anki `Easy` auto-marking.

## Consequences

- Kanji learned through vocabulary decks populate JLPT progress via an explicit `Easy Kanji Picker` modal (never blindly marking every kanji on a card or example sentence), while kanji learned elsewhere can still be checked off manually.
- An `anki_easy` mark never overwrites an existing `manual` record, and unmarking removes the row cleanly regardless of origin.
