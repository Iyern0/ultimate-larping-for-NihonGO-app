---
status: accepted
---

# Bundled Offline Open-License Dictionary & Stroke Pack

Takoboto-style romaji/English lookup, example sentences, radical breakdown, and KanjiVG kana stroke animations must work completely offline without scraping proprietary apps like WaniKani. At build time, `tool/build_dict_db.py` compiles open-license datasets (`jmdict-simplified` common words, `kanjidic2` + 5-level JLPT N5–N1 list, `kradfile` radicals, Tatoeba JP–EN sentences, and `KanjiVG` SVG stroke paths for all 92 Hiragana/Katakana) into a compact read-only SQLite asset (`assets/koe_dict.db`) using standard B-tree indexed columns rather than FTS5 so every Android SQLite build and desktop FFI engine executes identical queries.

## Considered Options

- Download dictionary packs over the network on first launch.
- Include full 200k-entry JMdict + all KanjiVG SVGs (~30+ MB asset).
- Scrape proprietary services (WaniKani/Takoboto).
- Bundle a curated Common Core SQLite asset (~5–15 MB) from open-license sources.

## Consequences

- First launch works immediately offline on Android with zero setup, keeping APK size bounded.
- Rare or archaic JMdict entries are omitted in favor of common spoken vocabulary; expanding later only requires adjusting the build filter and regenerating `assets/koe_dict.db`.
