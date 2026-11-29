# Changelog

Newest first. One section per published release; the version here must match
`pubspec.yaml` and the Git tag.

## 0.6.0 — 2026-11-29

First release since 0.5.0. Everything below is new in the APK; the 0.5.0 APK on
the releases page predates all of it.

- **Anki deck import.** A `Decks` tab imports an `.apkg` straight off the phone:
  ZIP → collection (`anki21b` first, never the dummy `anki2` modern exports ship)
  → zstd → SQLite → templates → cards. Media (images, audio) is extracted next to
  the deck and removed with it.
- **Deck study screen.** Front is a guess, `Show answer` reveals the rendered
  answer with furigana, image and a `Play clip` button. Clips never autoplay.
- **One page shell.** All ten screens now share `KoePage`; every screen states
  one purpose and has exactly one primary action, one exit.
- **One card face.** Every drill renders through `CardFace`, so the same card
  cannot rearrange itself between screens.
- **Furigana** over kanji on every example sentence, after the answer.
- Database schema v4 adds `decks`, `anki_notes`, `anki_cards`, `anki_state`.
- Imports reset each card to new: the deck's own due dates and intervals are
  discarded on purpose.

Not in this release: FSRS scheduling (spec written, not built), and the deck
study screen uses the same binary `Didn't get it` / `Got it` as the other drills.

## 0.5.0 — 2026-10-30

The APK that was on the phone before deck import existed: 8 modules, 46 kana,
60 core words, speaking drill, grammar, naturalness and retell drills.
