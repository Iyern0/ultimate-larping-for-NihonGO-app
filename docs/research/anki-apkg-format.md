# Anki `.apkg` format — research notes (for batch B import)

Researched 2026-11-29 against ankitects/anki sources, the Anki manual and pub.dev. Facts marked ⚠️ are unverified. This file exists so the findings survive independent of any chat session.

## 1. Container

A modern `.apkg` is a plain ZIP with fixed entry names:

| Entry | Content |
|---|---|
| `meta` | protobuf `PackageMetadata`, field `version` ∈ `UNKNOWN=0, LEGACY_1=1, LEGACY_2=2, LATEST=3`. **Never compressed.** |
| `collection.anki21b` | SQLite schema **18**, written for `LATEST` |
| `collection.anki21` | SQLite schema 11, `LEGACY_2` |
| `collection.anki2` | SQLite schema 11, `LEGACY_1` |
| `media` | index → filename map (`"0"` → `"cat.jpg"`) |
| `0`, `1`, … | media blobs, **no extensions**, stored verbatim |

Sources: <https://raw.githubusercontent.com/ankitects/anki/main/rslib/src/import_export/package/meta.rs>, <https://raw.githubusercontent.com/ankitects/anki/main/rslib/src/import_export/package/media.rs>, <https://raw.githubusercontent.com/ankitects/anki/main/proto/anki/import_export.proto>.

⚠️ **Trap:** modern exports also ship a *dummy* `collection.anki2` containing one "please update Anki" note. Probing that first yields an empty deck. Order must be `anki21b` → `anki21` → `anki2`, and `collection.anki2` should only be trusted when `meta` says `LEGACY_1` or is absent.

If `meta` is absent: `LEGACY_2` when `anki21` exists, else `LEGACY_1`. `version == UNKNOWN` is an import error.

## 2. Compression

- `LATEST` ⇒ everything (`.anki21b`, `media`, blobs) is a **zstd frame**; legacy ⇒ plain SQLite/JSON/raw bytes.
- Which one you get is the export checkbox **"Support older Anki versions (slower/larger files)"**. Modern has been the default since Anki **2.1.50 (Apr 2022)**, so a random download from a deck site is likely zstd.

## 3. Schema v18 rows that matter

- `notes`: `id, guid, mid, mod, usn, tags, flds, sfld, csum, flags, data`. **`flds` = all field values joined by `\x1f` (U+001F)**, ordered by `fields.ord`.
- `cards`: `id, nid, did, ord, mod, usn, type, queue, due, ivl, factor (permille), reps, lapses, left, odue, odid, flags, data`. `ord` = template ordinal (cloze: number−1).
- `notetypes`: `id, name, mtime_secs, usn, config` — `config` is a **protobuf `NotetypeConfig`** holding `kind`, `sort_field_idx`, and **`css`**.
- `templates`: `ntid, ord, name, mtime_secs, usn, config` — **protobuf `CardTemplateConfig`**: `q_format` (front), `a_format` (back).
- `fields`: `ntid, ord, name, config` — protobuf `FieldConfig` (`sticky, rtl, font_name, font_size, description, plain_text`).
- `col` keeps the five legacy TEXT columns but stores `''` in v18.

Sources: <https://vladvrabie.github.io/genanki2/reference/schema-v18/>, <https://raw.githubusercontent.com/ankitects/anki/main/proto/anki/notetypes.proto>.

## 4. Legacy notetypes are easier

With "Support older Anki versions", the notetype definition is **plain JSON in `col.models`**: `NotetypeSchema11 { id, name, type, sortf, tmpls, flds, css, latexPre, req }`, with `tmpls[].qfmt` / `tmpls[].afmt` and `flds[].name`. `jsonDecode` and you are done — no protobuf runtime.

Source: <https://raw.githubusercontent.com/ankitects/anki/main/rslib/src/notetype/schema11.rs>.

## 5. Template language

There is **no formal spec**; `apply_filter()` is the definition (<https://raw.githubusercontent.com/ankitects/anki/main/rslib/src/template_filters.rs>).

- `{{Field}}` substitution; `{{#Field}}…{{/Field}}` and `{{^Field}}…{{/Field}}` conditionals; `{{FrontSide}}` only on the back template.
- Filters: `text`, `furigana`, `kanji`, `kana`, `type`, `cloze`, `hint`, `tts <opts>`, with `cloze|nc|ci` modifiers. Unknown filters pass through.
- Field text is **HTML**, and `[sound:file.mp3]` is a literal marker the player interprets.
- Blank front side ⇒ no card generated.

Sources: <https://docs.ankiweb.net/manual/templates/fields.md>, <https://docs.ankiweb.net/manual/templates/generation.md>.

## 6. Media and the "natural voice"

- `media` maps index → filename; blobs are raw bytes, extension comes only from the map, so mp3/ogg play as-is.
- `_name.jpg` (leading underscore) = media referenced by a template, exported eagerly.
- Deck audio is whatever the author bundled — recorded clips **or** pre-generated TTS files. Anki's own runtime TTS is a *template* feature (`{{tts en_US:Field}}`, `[anki:tts]`), not a file. ⚠️ Which one a given deck uses is unverified and deck-dependent.
- Referencing fields inside template media paths is **not** supported.

## 7. Dart / Flutter ecosystem

- **`archive` 4.7.1** — ZIP **and** a built-in `ZstdDecoder`; streams a single entry to disk with bounded memory (`ZipDecoder().decodeStream(InputFileStream(p))` + `writeContent(OutputFileStream(...))`, since 4.4.0). This removes the need for a separate zstd package.
- Pure-Dart zstd alternatives if `archive` disappoints: `pure_zstd` 1.1.0 (~4× slower), `just_zstd` 0.3.0, `zcodec` 0.2.6.
- HTML rendering: **`flutter_widget_from_html` 0.17.4** honours inline `style` only and **ignores `<style>` blocks** — so the notetype CSS is lost. `flutter_html` 3.0.0 is ~20 months stale. **`flutter_inappwebview` 6.1.5** renders full HTML + CSS.

## 8. Prior art

- `yoroshikun/dart_anki` — reads `.apkg`, 6 stars, dead since 2021-04.
- `ganki` 2.0.0 — write-only; import still listed as planned.
- Lecheeel/Reme — a real Flutter importer (`archive` + `sqlite3`, probes anki21b → anki21 → anki2); private app, `.anki21b` protobuf reading listed as an open problem.
- No Dart project found that both imports `.apkg` **and** renders Anki templates.

## Bottom line

ZIP, zstd and SQLite are already solved in Dart. The hardest parts are (a) the three protobuf blobs in `notetypes.config`, `fields.config`, `templates.config` — a ~100-line varint/length-delimited walker, or bypass via the legacy `col.models` JSON path — and (b) rendering fidelity, where no Flutter HTML widget applies a notetype's `<style>` block, so full fidelity means a WebView.
