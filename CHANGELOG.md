# Changelog

## 0.16.0 — 2026-12-19

- **Offline Japanese TTS (`B1`, `lib/services/tts.dart`)**: Lazy `ja-JP` neural/OS speech playback wired into `WordDetailSheet` (`Listen` / `Slow` + example speakers), `WordsScreen`, `GrammarPatternScreen`, and `AnkiStudyScreen` (preserving `'Audio missing'` alongside a new `'Read aloud'` chip and auto-speak fallback when clip audio is absent).
- **Japanese Conjugation + Deinflector Engine (`B3`, `lib/services/conjugation.dart`)**: Pure-Dart conjugate + deinflect engine covering Godan (`行く` exception), Ichidan, `する`, `来る`, `い`-adj (`いい` exception), and `な`-adj forms plus casual spoken contractions (`〜てる`, `〜ちゃう`, `〜ちゃった`, `〜とく`, `〜なきゃ`) across a `40`-word Sprint pool.
- **Yomitan-Style Tap-Any-Word Lookup (`F1`, `lib/ui/tappable_jp_text.dart`)**: Tap any Japanese word or conjugated verb inside `GrammarLessonScreen`, `GrammarTurnPractice`, `SpeakingDrillScreen`, `GrammarPatternScreen`, `ConjugationSprintScreen`, or revealed Anki cards (`CardFace` / `AnkiStudyScreen`) to open `WordDetailSheet` with automatic deinflection, pitch accent, audio, and `+ Save to My Deck`.
- **60-Second Reflex Conjugation Sprint (`F2`, `lib/screens/conjugation_sprint.dart`)**: Timed/untimed rapid conjugation drill launched from `GrammarUnitsScreen` (`60s Reflex Sprint`) with category filters, streak tracking, auto-TTS reveal, and a missed-forms review list.
- **1-Tap A/B Shadow Loop (`F3`, `lib/ui/shadow_loop_bar.dart`)**: Plays native audio (asset clip or TTS) → records your voice with live waveform → plays *Native → You* back-to-back in `GrammarLessonScreen`, `GrammarTurnPractice`, and `SpeakingDrillScreen`.
- **Mobile Study Settings Sheet (`F5`, `lib/ui/settings_sheet.dart`)**: Calm modal settings drawer on `TodayScreen` for FSRS retention target (`85%`/`90%`/`95%`), daily new-card cap (`10`–`50`), TTS speed (`0.75×`–`1.15×`) + `Test voice`, auto-play, romaji toggle, and Midnight Mist / Soft Calm Daylight switch.

## 0.15.1 — 2026-12-19

- **Fixed Grammar `End` & System Back Exit**: Replaced `Navigator.maybePop()` calls in `GrammarTurnPractice` and `GrammarLessonScreen` (which were blocked by `KoePage`'s `PopScope(canPop: false)`) with `Navigator.pop()` so tapping `End` or pressing system Back exits cleanly from every Grammar session and stage.
- **Top-Left Back Button (`KoePage`)**: Added a dedicated top-left Back arrow button alongside `End` on every pushed screen (`onEnd != null`).

## 0.15.0 — 2026-12-19

- **Full Crash & Hang Audit (6 Root Causes Fixed)**:
  - Fixed `RenderBox` / `Expanded`-in-`SingleChildScrollView` crash on `GrammarLibraryScreen` (`scroll: false` on `KoePage`) and horizontal choice-chip overflow (`ListView.separated`) plus error/retry state on load failure.
  - Eliminated N1 (`1,401` kanji) UI thread freeze on `KanjiProgressScreen` by switching to a lazy `CustomScrollView` + `SliverGrid`.
  - Moved `835 KB` `patterns.json` + `3.84 MB` `words.json` parsing off the main UI isolate into `Isolate.run` (`lib/data/library.dart`) with `_inFlight` future deduplication.
  - Added async open locks (`_opening`) to both `AppDatabase` and `DictionaryDatabase`, atomic `.tmp` + rename copy of `assets/koe_dict.db` with `< 1 MB` guard, and safe `getApplicationSupportDirectory()` desktop routing with unit-test fallback.
  - Removed `PlayerMode.lowLatency` audio freezes on Windows/Android, guarded `stop()`/`dispose()` cleanup calls across `AudioPlayer`/`AudioRecorder`, and moved mic permission check (`hasPermission()`) lazily to tap-time in `SpeakingDrillScreen`.
  - Added load retry in `WordsScreen`, clamped quiz index in `KanaLabScreen`, and null guards in `GrammarBuilderScreen`.
- **Soft Calm UI & 4-Tab Navigation**:
  - Softened **Soft Calm Daylight** & **Midnight Mist** palettes (`theme.dart`, `tokens.dart`) with pill-soft `22px` corners, pastel teal + peach/honey accents, borderless elevated surfaces (`koeElevatedSurface`), and bundled static `Nunito` display typography.
  - Consolidated bottom navigation into **4 clean tabs**: `Home · Grammar · Vocab (My Decks + Word Bank) · Progress (JLPT Kanji + Kana Lab)` via new `KoeSoftTabs` hubs (`vocab_hub.dart`, `progress_hub.dart`).
- **SLA Research-Backed Grammar Overhaul (`docs/research/grammar-pedagogy.md`)**:
  - Added top Featured **Mixed Conversation** (12 interleaved friend & stranger turns across all 6 speech moves, following Suzuki & Sunada 2020) and live Japanese phrase previews on `GrammarUnitsScreen`.
  - Redesigned `GrammarLessonScreen` with 2-sided chat roleplay bubbles, register playback + hints, 1-tap contraction chips above input, rhythm chunk cards, and `Material`-backed checklists.
  - Updated `GrammarTurnPractice` with soft pill Friend / Colleague / Stranger switcher, chat bubbles, tappable `OTHER WAYS` chips, and explicit `WHY THIS SOUNDS NATURAL` stance contrast cards.

## 0.14.0 — 2026-12-19

- **Koe Studio Overhaul (Typography & Palette)**: Bundled self-hosted `Fraunces` (600/700 display titles) and `Plus Jakarta Sans` (400/500/600/700 body/labels/numbers); refined **Deep Ocean Dark** & **Washi Mist Light** contrast pairs with **Vermilion** seal and **Gold** counterpoint accents and soft directional elevation.
- **Signature Motifs (`koe_craft.dart`)**: Ambient top-right radial wash, Japanese `Hanko` seal stamps (`声`, `話`, `型`, `語`, `札`, `漢`, `済`), idle-safe live `KoeVoiceWave` bars, custom-painted 60-second `KoeRetellDial`, smooth animated `KoeProgressBar`, subtle `KoeStackedCard` deck depth, and tactile press micro-interactions.
- **Navigation & Tab Routing**: Replaced stock `NavigationBar` with custom compact pill bottom navigation + 160ms tab crossfade; fixed `TodayScreen` quick-links to open **Decks** (`4`) and **Kanji** (`5`).
- **Tactile Screen Upgrades**: Redesigned `TodayScreen` hero & greeting bar, `ReviewHeatmapCard` legend, `GrammarUnitsScreen` kanji emblems & hero library card, `WordsScreen` JLPT pills & color-coded FSRS grade buttons, `AnkiStudyScreen` stacked cards & waveform feedback, and compact above-the-fold horizontal N5–N1 ribbon on `KanjiProgressScreen`.
- **Caching**: Cached immutable `loadGrammarLessons()` and `Library.load()` asset parses in memory for instant tab switching.

## 0.13.0 — 2026-12-19

- **Easy Kanji Picker**: Grading an Anki card **Easy** when it contains multiple kanji opens a per-kanji bottom sheet so you pick which kanji to mark learned instead of assuming you know them all.
- **Pitch Accent (P1)**: Offline Kanjium pitch accent dataset (`108,021` entries) rendered as mora pitch contours and numeric pattern badges across Anki study, Dictionary, and Word Detail Sheets.
- **Speed Focus Mode (P2)**: Optional `5s` or `7s` countdown bar in Anki study that auto-reveals answers to keep speaking tempo brisk.
- **12-Week Teal Review Heatmap (P3)**: Daily review cadence heatmap on the Today screen backed by `revlog`.
- **Smart `i+1` Card Ordering (P4)**: Toggleable MorphMan-style due-card ordering on Decks that prioritizes cards introducing fewer unknown kanji.
- **Deck Browser (P5)**: Search cards, filter by `All` / `Due` / `New` / `Suspended`, and edit, suspend, or delete individual cards.
- **Speaking-First Vocab Modes (V1–V5)**: Added **Listen** (Audio-First) and **Speak** (Reverse Speaking) modes in Anki study, `SPOKEN CHUNKS` from Tatoeba on card reveal, 1-tap **+ Save to My Deck** from Word Detail Sheets and Grammar Builder, and a 3-word **Mini-Story Challenge** after finishing an Anki batch.

## 0.11.0

- Grammar is rebuilt around six **stance lessons**: React, Ask, Explain, Soften, Compress, Connect.
- Each lesson walks one real move: hear the model line, pick the register that fits, contract it into
  the spoken form, answer a friend out loud, then shadow the pieces — and drops you into the twenty
  turns that drill it.
- New scene + stance card per lesson, three registers compared side by side, and 24 fresh spoken clips
  (Haiku 3.5, Haruka voice); the 480 drill clips stay.

## 0.10.0 — 2026-12-11

Grammar now teaches the form before it drills it.

- **Every unit opens with a lesson.** `THE FORM` names the pattern, `WHY` explains it in one paragraph, and three annotated examples play their own audio. Then five build items ask you to assemble sentences from shuffled tiles before the turns begin.
- **Form first, then conversation.** Finishing the build drill hands over to the unit's twenty turns; the unit list now reads `form first`.
- **Content and audio.** 6 lessons, 30 build sentences, 18 example clips generated offline with the Windows Haruka voice — same pipeline as the turn audio.
- **Verified.** Content tests check unit coverage, 3 examples and 5 build items per unit, unique tokens, and that every clip exists; a widget test drives a lesson from tiles to the second item.

## 0.9.1 — 2026-12-11

Hotfix: the Grammar tab opened blank in 0.9.0.

- **Grammar opens again.** The unit list was a scrollable placed inside the page's own scroll view, which threw during layout and left the tab empty. It now owns its scrolling and shows an error with a `Try again` button if the turn data ever fails to load.
- **Narrow screens no longer overflow.** The reply card's `YOU, TO A …` label is now flexible instead of forcing its intrinsic width.
- **Tests cover both.** A widget test opens the Grammar tab and the practice screen at `360x640`, asserts the six units and the reveal/grade flow, and would have caught the blank tab.

## 0.9.0 — 2026-12-11

Rebuilds Grammar as spoken turn-taking practice: 120 audio-first turns across six everyday functions, each answered in the register you actually need.

- **Grammar is now a turn trainer.** Six units — React · Ask · Explain · Soften · Compress · Connect — twenty turns each. You hear a line, choose who you are talking to (friend / colleague / stranger), answer out loud, reveal, and grade yourself `Missed / Close / Nailed it`.
- **Register is part of the answer.** Every turn has three model replies with their own audio, so the same line is practised at the right distance for the listener instead of one neutral form.
- **FSRS-scheduled.** Turns are graded through the existing `card_state` image under the `grammar` deck, so due turns come back in Review and the unit list shows real progress (`seen / total`).
- **Bundled audio.** 480 offline MP3 clips (prompt + three replies per turn) generated locally with the Windows Haruka voice; no network, no TTS at runtime.
- **Failure is where the teaching happens.** A miss reveals a short note and a contrast ("instead of X, say Y"); a hit moves on.
- **Old 50-pattern builder kept as reference**, reachable from the bottom of the Grammar tab.

Newer-first changelog: one section per published release; the version here must match `pubspec.yaml` and the Git tag.

## 0.8.0 — 2026-12-10

Complete speaking-first redesign around a Teal Dark & Light palette, FSRS-5 Anki study, 50-pattern sentence construction, JLPT N5–N1 kanji tracking, Kana Lab, and an offline dictionary.

- **Teal Dark & Light theme + 5-tab navigation.** Adds `Deep Ocean Dark` (`#0B1316` / `#14B8A6`) and `Daylight Mist Light` (`#F2F8F8` / `#0D9488`) with a persisted 1-tap theme toggle. Replaces `Review` with `Grammar` (`Today · Speak · Grammar · Decks · Kanji`) and keeps `Kana Lab` and `Offline Dictionary` accessible anytime from `Today`.
- **Upgraded Anki study (`FSRS-5`).** Auto-plays card audio on reveal (with a persisted `🔊 Auto` mute toggle), adds `0.75×` slow replay and 1-tap voice shadowing, replaces binary grading with four FSRS-5 intervals (`Again` / `Hard` / `Good` / `Easy`) + 1-level `Undo`, adds tap-word kanji dictionary popups, and automatically marks kanji learned on `Easy`.
- **50-pattern Grammar Sentence Builder.** Interactive 3-step sentence construction across `Foundation (N5)`, `Conversational (N4–N3)`, and `Native Nuance (N2–N1)` — rule & formula, word-tile assembly + nuance/particle blank, and spoken output prompt.
- **Speak with furigana & Romaji.** Casual speaking prompts now render small furigana directly above every kanji (`FuriganaText`), add a persisted `Romaji ON/OFF` toggle, and fold `Fillers` and `60s Retell` cleanly into one tab.
- **Kana Lab (Draw, Quiz, Chart).** Guided freehand Hiragana/Katakana drawing pad with KanjiVG stroke guides, numbered stroke order, and animated stroke playback, plus a multiple-choice recall quiz.
- **JLPT N5–N1 Kanji Progress & Offline Dictionary.** Bundled Common Core offline SQLite pack (`22,680` words, `2,387` N5–N1 kanji with radicals, `15,062` Tatoeba example phrases, `92` KanjiVG kana stroke sets) powering romaji/English/kanji lookup and hybrid JLPT kanji tracking.
- **Database v6 migration.** Adds unified `card_state`, append-only `revlog`, `kanji_progress`, and `grammar_progress` while preserving existing `due_at` timestamps verbatim.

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
