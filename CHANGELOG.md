# Changelog

Newer-first changelog: one section per published release; the version here must match `pubspec.yaml` and the Git tag.

## 0.7.0 — 2026-11-29

Fixes broken formatting and layout inside Anki decks, resolves P0/P1/P2 bugs across the app, and polishes the UI shell.

- **Anki deck formatting & layout fixed.** Both Anki fields and card templates are sanitized into Koe text (`cleanAnkiHtml`), converting `<hr>` to section dividers and `<ruby>/<rb>/<rp>/<rt>` to `{base|reading}`, stripping `<style>`/`<script>`/comments, preserving `[sound:]` and `[img:]` markers inside bracket filters, and supporting `{{kanji:}}`, `{{kana:}}`, chained filters, `{{cloze:}}`, `{{type:}}`, and `{{Tags}}`/`{{Deck}}`.
- **Modern `.apkg` media & templates.** Extracts zstd-compressed `MediaEntries` protobuf indexes and media blobs, orders schema 18 `fields` by `ord`, reads `templates.config` / `notetypes.config` protobuf tags, imports all cloze ordinals, and removes stale media folders when replacing or deleting decks.
- **Redesigned deck study & library.** `AnkiStudyScreen` now uses scroll-safe framed front/answer cards with `<hr>` prompt headers, typographic hierarchy, lazy audio playback, `End` confirmation, and batch finish summaries. `DecksScreen` gains study progress bars, `PopupMenuButton` actions, and styled error banners.
- **Database v5 migration.** Automatically sanitizes HTML already stored in existing `anki_cards` rows on upgrade, fixes `>999`-card delete/replace crashes (`SQLiteException: too many SQL variables`), and fixes due-before-unseen ordering across all drills.
- **Shell & screen bug fixes.** Added `SafeArea(bottom: true)` and a `secondary` action slot to `KoePage` (fixing swallowed primary buttons on `RetellScreen` and `SpeakingDrillScreen`), fixed the `SpeakingDrillScreen` tab-root pop crash, aligned `FuriganaText` to `PlaceholderAlignment.bottom`, and unified Material 3 surface/dialog/sheet/button themes.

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
