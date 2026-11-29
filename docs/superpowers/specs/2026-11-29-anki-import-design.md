# Anki `.apkg` import — design

**Status:** approved 2026-11-29 · batch 2 of 2 (the UI overhaul is batch 1)
**Scope:** import a downloaded `.apkg`, render its cards natively, study them. No scheduler change, no `.apkg` export, no Anki sync.

## Problem

The app teaches 60 hand-authored words. Anything the owner wants to study that is not one of those 60 has no home, and the material he already studies lives in Anki:

- The screenshot he sent (m00238) is AnkiDroid showing `107 new / 0 learn / 92 due` — Koe cannot produce those numbers, so the request is to *bring decks in*, not to imitate the counts.
- He wants the shape he saw: prompt first, answer behind a tap, and the deck's own voice for the line — `"it actually have a natural voice that is speaking the line which i think its coming from the anki decks itself"`.
- The cards must not become a second, foreign-looking screen: the same page shell and card face as Koe's own drills (batch 1).

## Decisions

Asked one at a time, every answer recorded.

| # | Question | Answer |
|---|---|---|
| Q1 | How deck HTML reaches the screen | **Native renderer** — parse templates into Koe widgets. No WebView. |
| Q2 | The deck's existing due dates, intervals, lapses | **Discard.** Every imported card enters as new. |
| Q3 | Where the library lives | **A fifth tab, "Decks"** — the 4-tab decision of batch 1 becomes 5. |
| Q4 | How the file arrives | **In-app Import button + `file_picker`.** No intent filter in v1, so "open with Koe" from a browser is not supported yet. |
| Q5 | When audio plays | **Never automatically.** Clips appear on the answer side; the owner taps to hear. |

Section 1 (data model, pipeline) and Section 2 (rendering, media, screens, study flow) were both approved in chat before this document was written.

## What the file is

A `.apkg` is a ZIP. Full notes are parked at `docs/research/anki-apkg-format.md`; the load-bearing facts:

- Entries: `meta` (protobuf version), `collection.anki21b` (schema 18, zstd), `collection.anki21` / `collection.anki2` (schema 11, plain SQLite), `media` (index → filename), numbered blobs holding media bytes.
- **Modern exports ship a dummy `collection.anki2`.** Parse order is `anki21b` → `anki21` → `anki2`, never the reverse.
- Schema 18: `notes.flds` joined by `\x1f`; `cards(nid, ord)` defines one card per template; notetype CSS and `q_format`/`a_format` live in protobuf `config` blobs.
- Schema 11 (legacy): the same information as JSON in `col.models` — `tmpls[].qfmt/afmt`, `css`.

Both paths must work: a deck downloaded today is modern, one downloaded in 2021 is not.

## Data model (schema v3 → v4)

Four new tables. Nothing existing is altered, so the 139 cards already in `koe.db` are untouched.

```sql
CREATE TABLE decks (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  name TEXT NOT NULL,             -- Anki deck name, else the .apkg filename
  source_file TEXT,               -- provenance, shown in the row subtitle
  imported_at INTEGER NOT NULL,
  card_count INTEGER NOT NULL DEFAULT 0
);

CREATE TABLE anki_notes (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  deck_id INTEGER NOT NULL REFERENCES decks(id) ON DELETE CASCADE,
  guid TEXT,                      -- Anki note guid, kept for future dedupe
  fields TEXT NOT NULL,           -- JSON array of raw field strings
  tags TEXT                       -- Anki's space-separated tags
);

CREATE TABLE anki_cards (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  note_id INTEGER NOT NULL REFERENCES anki_notes(id) ON DELETE CASCADE,
  deck_id INTEGER NOT NULL,
  ordinal INTEGER NOT NULL,       -- template ordinal that produced this card
  front TEXT NOT NULL,            -- Koe text markup
  back TEXT NOT NULL,             -- Koe text markup
  simplified INTEGER NOT NULL DEFAULT 0
);

CREATE TABLE anki_state (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  seen INTEGER NOT NULL DEFAULT 0,
  streak INTEGER NOT NULL DEFAULT 0,
  lapses INTEGER NOT NULL DEFAULT 0,
  due_at INTEGER NOT NULL DEFAULT 0,
  last_seen_at INTEGER
);
```

`anki_state` deliberately mirrors the six columns of `vocab_state`, so `_recordCard` at `lib/data/database.dart:192-229` records imported cards with no second scheduler existing. When the FSRS batch lands, `card_state` absorbs this table with the rest.

**Re-import policy (decided here, not asked):** importing a deck whose name matches an existing deck replaces it in one transaction — old media directory and rows deleted only after the new rows are inserted. An `.apkg` that contains several Anki decks becomes several Koe decks, each named from the deck it came from.

## Import pipeline

Runs on a background isolate (`compute`-style entry point) so the UI cannot freeze.

1. `FilePicker.platform.pickFiles(type: custom, extensions: ['apkg'])`, then copy into the cache directory — the picker's path may be a content URI that other code cannot re-read.
2. Open as ZIP (`archive` 4.7.1, streaming).
3. Read `meta`, pick the collection entry per the order above; if `.anki21b`, inflate with `ZstdDecoder` to a temp file.
4. `openDatabase(tempPath, readOnly: true)` — the collection is read as ordinary SQLite, never attached to `koe.db`.
5. Notetype layer: protobuf walker over `notetypes.config` / `templates.config` / `fields.config`, or `col.models` JSON when legacy.
6. Rows: `notes` (`flds` split on `\x1f`) and `cards` (`nid`, `ord`).
7. Media: read the index map, copy each blob verbatim to `<appDocs>/decks/<deckId>/media/<realname>`. Extension comes from the map, never from the bytes.
8. Render every card once and store `front` / `back` as Koe text.
9. Insert deck, notes, cards and `anki_state` rows in one transaction; close the collection; delete the temp file and picked copy.

Progress is reported per phase — *Reading file → Extracting media 118/312 → Building cards* — with Cancel honored between phases.

## Rendering

### Koe text

One internal format that importers produce and the widgets already understand:

| Marker | Meaning | Renderer |
|---|---|---|
| `{漢字\|かんじ}` | ruby over the kanji run | `FuriganaText` (`lib/ui/furigana.dart`) |
| `[sound:abc.mp3]` | audio clip | speaker button, answer side only |
| `[img:pic.jpg]` | image | `Image.file`, height capped at 40 % |
| `\n` | line break | `Text` |

Encoding a deck as Koe text at import time means the study screen needs no HTML engine at all, and a rendered card is a stored string — cheap to show, easy to test by comparing strings.

### Template subset v1

| Anki construct | Handling |
|---|---|
| `{{Field}}` | field HTML → Koe text |
| `{{#F}}…{{/F}}` / `{{^F}}…{{/F}}` | kept / dropped by field emptiness |
| `{{FrontSide}}` | the already-rendered front |
| `{{furigana:F}}`, `<ruby>漢<rt>かん</rt></ruby>` | `{漢\|かん}` |
| `{{text:F}}`, `<br>`, `<b>`, `<i>`, `<img>`, `[sound:]` | kept, other HTML stripped |
| `{{cloze:F}}` | front shows `[...]`, back reveals the deletion |
| `{{type:}}`, `{{tts:}}`, `{{hint:}}`, `{{kanji:}}`, `{{kana:}}`, LaTeX, `<style>`, in-card CSS | dropped |

⚠️ **A card that uses a dropped construct is stored with `simplified = 1`** and shows a quiet `simplified` chip in its chips row. Choosing native over WebView means some decks cannot be reproduced exactly; the label is how the app stays honest about it instead of silently rendering half a card.

## Media and audio

- Clips are file paths under the deck's media directory, played with the `audioplayers` dependency already in `pubspec.yaml`.
- Answer side only, one button per clip in document order, labelled `Play` / `Play 2`. No autoplay (Q5).
- Missing file: the button renders disabled with `audio missing` — a deleted media directory must not crash a session.
- Images render above the text, aspect preserved, height cap 40 % of the viewport.

## Decks tab

`lib/screens/decks.dart`, fifth tab, built on `KoePage` from batch 1.

| State | Content |
|---|---|
| Empty | purpose line, `Import deck`, one hint: `Decks come from ankiweb.net` |
| Populated | rows: name · `12 due · 44 new` · `imported 29 Nov · 156 cards` |
| Importing | modal with the three phases and Cancel |
| Imported | `Added 156 cards · 312 audio clips`; row appears at once |
| Failed | one plain sentence from the failure table below, plus `Try another file` |
| Deck long-press | Rename / Delete — delete cascades notes, cards and the media directory after confirming |

Tapping a row opens the deck's session.

## Study flow

Reuses the batch-1 card face: front is the prompt only; `Show answer` reveals fields, audio buttons and images; then `Didn't get it` / `Got it` records through `_recordCard` into `anki_state`. Due cards before new ones, 20-minute cap like Today, and a finish screen reading `14 cards done · 30 left`.

## Failure modes

| Condition | Message |
|---|---|
| Not a ZIP | `That file isn't an Anki deck (.apkg).` |
| No collection entry | `This .apkg has no collection inside.` |
| zstd decode fails | `This deck uses compression Koe can't read.` |
| Collection opens but has no notes | `That deck has no cards.` |
| No templates found | `This deck's card templates are missing.` |
| Some media blobs absent | import succeeds; `· 12 clips missing` appended to the success line |

Every path returns a sentence, never a stack trace, matching batch 1's error rule.

## Out of scope

- **Export / sync with Anki** — import only, one way.
- **Anki scheduling fidelity** — Q2 discards it; imported cards are new.
- **WebView rendering** — Q1 chose native, so full CSS, animations and arbitrary JS templates are not supported.
- **Cloze deletion quality** — rendered as text with one deletion, flagged `simplified`.
- **Intent filter ("open with Koe")** — Q4 v1 uses the picker only.
- **Re-import diffing by guid** — replace-by-name is the v1 rule; `guid` is stored so a smarter merge can come later.

## Verification

1. `tool/inspect_apkg.dart` — dev-only CLI over `sqlite3` FFI (dev dependency) that runs steps 2-8 against a real file and prints deck name, note count, template count, media count, three rendered cards. This is the only way to prove the parser on this machine, which has no device.
2. `test/fixtures/` gains one tiny synthetic `.apkg`; a Dart test asserts the exact `front` / `back` strings the importer produces for it.
3. `C:\src\flutter\bin\flutter analyze` clean.
4. `flutter build apk --debug` succeeds — asked before running, it takes ~10 min.
5. On-device: owner imports a real deck, checks one card's front, answer, audio. **No device or AVD exists in this environment, so nothing about the visual result can be claimed here.**

## Risks

- **Template language has no formal spec.** It is defined by `apply_filter()` in Anki's source. The subset above is what real published decks actually use; anything else degrades to `simplified` rather than failing the import.
- **Protobuf without a schema.** The walker reads the fields positionally. If Anki renumbers a message, parsing breaks — mitigated by the `col.models` fallback for legacy decks and by failing loudly per phase rather than importing garbage.
- **Schema 18 deck naming** is unverified until a real modern file is parsed; fallback is the filename.
- **Three new dependencies** (`archive`, `file_picker`, `path_provider`). APK grows; `path_provider` is also needed later by the FSRS backup story.
- **Media extraction is the slow part** (hundreds of MB possible). Cancel must leave no half-deck: the transaction is the last step, and a partial media directory is deleted on failure.

## Amendments (found while building)

1. **`anki_state.id` is `TEXT PRIMARY KEY`, not `INTEGER AUTOINCREMENT`.** `_recordCard` at `lib/data/database.dart:192-229` takes its key as a `String` and every due query joins on it, so the DDL above cannot work unchanged. The table therefore stores the card id as text and joins read `s.id = CAST(c.id AS TEXT)`. The FSRS batch still absorbs this table.
2. **The pipeline runs inline, not on a background isolate.** Steps 2-8 are `await`ed on the UI isolate with `ApkgProgress(phase, done, total)` callbacks driving a progress bar. A 300 MB deck can jank the frame; moving it behind `compute` is a known follow-up, not an unstated difference.
3. **`tool/inspect_apkg.dart` was not built; the fixture lives in tests instead.** `test/apkg_import_test.dart` writes a real `.apkg` (ZIP + SQLite built by the ffi engine) and reads it back through `readApkg`, covering the legacy `collection.anki2` path, the `collection.anki21b`-beats-dummy-`anki2` rule, media extraction and both failure messages; `test/anki_database_test.dart` covers `replaceDeck`/`deckSummaries`/`dueAnkiCard`s/`recordAnkiCard`/`deleteDeck`; `test/anki_template_test.dart` covers the renderer. Together: 16 tests. Still unproven on a real phone: the `file_picker` call, `path_provider` paths and the visual result.
