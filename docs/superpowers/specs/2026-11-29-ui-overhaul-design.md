# UI overhaul — design

**Status:** approved 2026-11-29 · batch 1 of 2 (Anki import is batch 2)
**Scope:** whole-app navigation clarity, one shared page shell, card face redesign. No new data, no scheduler change, no audio.

## Problem

Three complaints, one cause: nothing in the app's chrome is owned centrally.

| Symptom | Evidence |
|---|---|
| Navigation is unclear; two doors per room | 4 tabs at `lib/main.dart:53-77`, but `Speak` and `Review` are *also* drill screens pushed from Today at `lib/screens/today.dart:80-88`. Same destination, different chrome. |
| Seven different exits | Every drill builds its own `Scaffold` + `AppBar` + close-`X` — `lib/screens/vocab_drill.dart:97-120` and six siblings. |
| Card screen feels empty | `lib/screens/vocab_drill.dart:174-184` is `Spacer()` + 64 px word + `Spacer()`; above it only `"3 / 10"` and `"12 / 60 seen"`. No purpose, no explanation, nothing to read. |
| Beginner-hostile | No screen states what it is for; errors surface as `'Database error:\n$_error'` (`lib/screens/today.dart:129`). |

## Decisions (asked one at a time, every answer recorded)

| # | Question | Answer |
|---|---|---|
| Q1 | Navigation model | **Keep the 4 tabs**, clarify what each one means. Rejected collapsing to a hub or 2 tabs. |
| Q2a | What fills the card | First answered "show more on the front", **then corrected**: the front stays a guess. |
| Q2b | Where the voice comes from | **The imported deck's own recordings**, not synthesis. Consequence accepted: this batch ships **silent** cards; voice arrives with batch 2. |
| Q3 | Beginner-friendliness | **Each screen states its purpose in one sentence and offers exactly one primary action.** No first-run tour. |
| Q4 | Appearance | **Keep dark as default.** `themeMode: ThemeMode.dark` at `lib/main.dart:21` stays; the light theme remains unused. |
| Q5 | Execution | **Shell owns the chrome** — screens become content-only bodies. |
| Q6 | Furigana | Over every kanji, matching Anki's ruby. **Only after "Show answer"** — the front stays a pure guess at the meaning. |

## Architecture

### `lib/ui/tokens.dart` (new)

Single source for the numbers. Nothing else may hardcode them.

- `KoeSpace`: `4 / 8 / 12 / 16 / 24 / 32`
- `KoeRadius`: `card 20`, `field 14`, `chip 999`
- Type scale: display `56/1.15/w400`, title `22/1.3/w600`, body `15/1.5`, label `11/w700/+1.1 tracking/uppercase`, number `12/tabular`
- Surfaces: 1 px `KoeColor.line` borders, no shadows.

### `lib/ui/page.dart` (new)

```dart
KoePage(
  eyebrow: 'WORDS',                          // 11 px uppercase, muted
  purpose: 'Say it out loud, then check.',   // the Q3 sentence, always rendered
  progress: (3, 10),                         // nullable: no bar when null
  primary: 'Show answer',                    // exactly one
  onPrimary: reveal,
  onEnd: endSession,                         // the only exit
  scroll: false,                             // card screens pin; default true
  child: cardFace,
)
```

Shell guarantees, enforced centrally so they cannot regress per screen:

1. Exactly one primary action; no screen may render a second filled button.
2. Exactly one exit: top-right `End` text button and Android back share one path; a one-line confirm appears only when cards remain.
3. Eyebrow and purpose always render — no screen can silently become empty.
4. Safe area and keyboard insets handled once.
5. Scroll policy in one place.

Plus `pushKoeScreen(context, KoePage(...))` so no screen constructs `MaterialPageRoute` (`today.dart:107` is the only current offender).

### `lib/ui/card_face.dart` (new)

Front: the prompt only (word, kana glyph, grammar blank, etc.), 56 px, centred. Nothing else.

Back, fixed slot order for every card kind:

| Slot | Content | Field |
|---|---|---|
| 1 | reading | `VocabCard.kana` |
| 2 | meaning | `VocabCard.gloss` |
| 3 | example | `VocabCard.example` |
| 4 | translation | `VocabCard.exampleGloss` |
| 5 | chips: part of speech · deck · `voice with imported decks` (text, not a dead button) | new |

Bottom action after reveal is **binary** (`Didn't get it` / `Got it`), because `recordVocab(card.id, correct:)` in `lib/data/database.dart` is binary. The FSRS batch's four grades replace this widget and nothing else.

Per-kind mapping:

| Kind | Front | Back |
|---|---|---|
| Kana | `あ` | reading, Malay-vowel contrast note, stroke count |
| Words | word | slots 1-5 above |
| Grammar | sentence with target blanked | answer + one-line why |
| Naturalness | stiff sentence | natural sentence + what changed |
| Listening / retell | audio-first prompt | transcript + meaning |

## Furigana

Anki renders readings as ruby above each kanji; the card should look the same.

**Notation.** `{base|reading}`, wrapping only the kanji run, okurigana outside it:

```
{飲|の}む            →  の over 飲, then む
{面白|おもしろ}い     →  おもしろ over 面白, then い
{日本|にほん}の{ゲーム|げーむ}は{面白|おもしろ}いです。
```

**Where the data lives.** A new `lib/data/ruby.dart` holding one `const` map keyed by card id — `exampleRuby` — rather than a new field on `VocabCard`. One table to review, no change to the model, and the 60 cards stay untouched. (A `wordRuby` map is deliberately **not** created yet: it would be dead data until a screen shows a headword without a kana line beneath it.)

**Widget.** `lib/ui/furigana.dart`: `FuriganaText(text, style, rubyStyle)` parses the notation and emits a `WidgetSpan` per annotation containing a two-line `Column` (reading at 40 % of the base size, then the base), inline with normal text. **No annotation, no assumptions** — the string renders as plain `Text`, so a missing entry degrades to today's behaviour rather than showing a wrong reading.

**Placement.** Back only. The headword already carries its reading in the kana line (`lib/screens/vocab_drill.dart:191`), so ruby over the headword would print the same reading twice; the ruby belongs on the **example sentence**, which today shows kanji with no reading at all.

**Scope.** All 60 vocab example sentences now. Grammar, naturalness and retell sentences use the same widget later — they need the same one-time annotation pass.

**Risks.**

- Flutter has no native ruby, so each annotation is a `WidgetSpan` whose `Column` shifts the text baseline. Mitigation: fixed reading line height; final judgement needs the owner's eyes, because nothing renders here.
- A wrong reading is worse than no reading. I author all annotations; the owner spot-checks. Any string without an entry simply stays plain.

## Screens

Every screen file in `lib/screens/` loses its own `Scaffold`/`AppBar` and returns a `KoePage`.

| File | Change |
|---|---|
| `lib/screens/today.dart` | Purpose line, one `Continue` action; `Speaking` and `Review` blocks call `onOpenTab` instead of pushing duplicate screens; error text becomes a plain sentence + `Retry` |
| `lib/screens/review.dart` | Purpose line; body is three counters (new / learning / due) plus the queue |
| `lib/screens/progress.dart` | Purpose line; read-only, no primary action |
| `lib/screens/speaking_drill.dart` | Purpose line "Shadow a line out loud. Nothing here is graded." + `Start a line` |
| `lib/screens/{vocab_drill,kana_gate,grammar_drill,naturalness_drill,retell_screen}.dart` | Body only; card face from `card_face.dart`; ~40 lines of chrome removed each |
| `lib/main.dart` | Tabs and labels unchanged; `HomeShell` passes `onOpenTab` so Today can switch tabs |
| `lib/screens/speak.dart` | Inspect first — not read yet. If it renders its own chrome, convert it to a body like the rest; if it is only a widget, leave it |
| `lib/widgets.dart` | `SectionLabel` / `BlockCard` rebuilt on tokens |

## States

- **Loading:** the shell's spinner.
- **Error:** one plain sentence + `Retry`.
- **Empty:** why it is empty, then the next useful action — `"Queue empty — next card in 3 h"`, or `"Nothing due. 10 new cards ready"` + `Learn 10 new`.
- **Session finished:** cards done, accuracy, one `Back to Today`.

## Out of scope

- **Audio/voice** — needs batch 2's deck media. Cards ship silent; the chip is text only.
- **Four-grade review buttons** — belongs to the FSRS batch; the slot is designed to be swapped.
- **Anki `.apkg` import** — batch 2. Research parked at `docs/research/anki-apkg-format.md`.
- **Light theme** — stays unused (Q4).

## Verification

1. `C:\src\flutter\bin\flutter analyze` clean (Flutter SDK is not on `PATH`).
2. `flutter build apk --debug` succeeds — proves the 12 rewritten screens compile together.
3. `grep -l "Scaffold(" lib/screens/*.dart` returns nothing, and `grep -c "Scaffold(" lib/main.dart lib/ui/page.dart` returns exactly one each — the shell is genuinely central.
4. On-device visual check is deferred to the owner: there is no AVD configured and no device attached in this environment, so **this batch cannot be visually verified here**. Say so rather than claiming it looks right.

## Risks

- **Ten-file diff in one batch.** Mitigated by rewriting the shell first and converting screens one at a time, running `analyze` after each.
- **Binary buttons look like a regression** next to the FSRS spec's four grades. Accepted: shipping four grades without the scheduler would be a lie.
- **`onOpenTab` threads a callback through the widget tree.** Acceptable at this size; an `InheritedWidget` is justified only if a third caller appears.
