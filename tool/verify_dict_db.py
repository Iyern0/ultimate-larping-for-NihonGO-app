#!/usr/bin/env python3
"""Verify assets/koe_dict.db completeness and offline query correctness."""

from __future__ import annotations

import json
import sqlite3
import sys
from pathlib import Path

DB_PATH = Path(__file__).resolve().parent.parent / "assets" / "koe_dict.db"


def main() -> int:
    if not DB_PATH.exists():
        print(f"FAIL: missing {DB_PATH}")
        return 1

    size_mb = DB_PATH.stat().st_size / (1024 * 1024)
    conn = sqlite3.connect(DB_PATH)
    cur = conn.cursor()

    words_count = cur.execute("SELECT COUNT(*) FROM words").fetchone()[0]
    kanji_count = cur.execute("SELECT COUNT(*) FROM kanji").fetchone()[0]
    sent_count = cur.execute("SELECT COUNT(*) FROM sentences").fetchone()[0]
    kana_count = cur.execute("SELECT COUNT(*) FROM kana_strokes").fetchone()[0]
    pitch_count = cur.execute("SELECT COUNT(*) FROM pitch_accents").fetchone()[0]
    words_with_pitch = cur.execute(
        "SELECT COUNT(*) FROM words WHERE pitch IS NOT NULL"
    ).fetchone()[0]
    jlpt_dist = dict(
        cur.execute("SELECT jlpt, COUNT(*) FROM kanji GROUP BY jlpt ORDER BY jlpt DESC").fetchall()
    )

    assert words_count >= 15000, f"Expected >=15000 words, got {words_count}"
    assert kanji_count >= 2000, f"Expected >=2000 kanji, got {kanji_count}"
    assert sent_count >= 10000, f"Expected >=10000 sentences, got {sent_count}"
    assert kana_count == 92, f"Expected 92 kana stroke sets, got {kana_count}"
    assert pitch_count >= 50000, f"Expected >=50000 pitch entries, got {pitch_count}"
    assert words_with_pitch >= 10000, f"Expected >=10000 words with pitch, got {words_with_pitch}"
    for lvl in (5, 4, 3, 2, 1):
        assert jlpt_dist.get(lvl, 0) > 0, f"Missing JLPT N{lvl} kanji"

    # Pitch accent check: 食べる -> 2, 橋 -> 2, 箸 -> 1
    p_taberu = cur.execute(
        "SELECT reading, pattern FROM pitch_accents WHERE surface = '食べる' LIMIT 1"
    ).fetchone()
    assert p_taberu and p_taberu[1] == "2", f"Unexpected pitch for 食べる: {p_taberu}"
    p_hashi_bridge = cur.execute(
        "SELECT pattern FROM pitch_accents WHERE surface = '橋' AND reading = 'はし' LIMIT 1"
    ).fetchone()
    assert p_hashi_bridge and p_hashi_bridge[0] == "2", f"Unexpected pitch for 橋: {p_hashi_bridge}"
    p_hashi_chop = cur.execute(
        "SELECT pattern FROM pitch_accents WHERE surface = '箸' AND reading = 'はし' LIMIT 1"
    ).fetchone()
    assert p_hashi_chop and p_hashi_chop[0] == "1", f"Unexpected pitch for 箸: {p_hashi_chop}"

    # Romaji search: taberu -> 食べる
    taberu = cur.execute(
        "SELECT kanji, reading, gloss FROM words WHERE romaji LIKE 'taberu%' LIMIT 5"
    ).fetchall()
    assert any(r[0] == "食べる" for r in taberu), f"taberu lookup missing 食べる: {taberu}"

    # English search: eat -> 食べる
    eat = cur.execute(
        "SELECT kanji, reading, gloss FROM words WHERE LOWER(gloss) LIKE '%to eat%' LIMIT 10"
    ).fetchall()
    assert any(r[0] == "食べる" for r in eat), f"English 'to eat' missing 食べる: {eat}"

    # Kana strokes valid JSON arrays
    for glyph in ("あ", "ア", "ん", "ン"):
        row = cur.execute("SELECT paths_json FROM kana_strokes WHERE glyph = ?", (glyph,)).fetchone()
        assert row is not None, f"Missing strokes for {glyph}"
        paths = json.loads(row[0])
        assert len(paths) >= 1 and paths[0].startswith("M"), f"Bad path for {glyph}: {paths}"

    # Kanji example lookup
    ex = cur.execute(
        "SELECT s.jp, s.en FROM sentences s JOIN sentence_kanji sk ON sk.sentence_id = s.id WHERE sk.kanji = '食' LIMIT 3"
    ).fetchall()
    assert len(ex) >= 1, "No example sentences for 食"

    conn.close()
    print(
        f"PASS: {DB_PATH.name} ({size_mb:.2f} MB) | "
        f"words={words_count} (pitched={words_with_pitch}), kanji={kanji_count} (JLPT {jlpt_dist}), "
        f"sentences={sent_count}, kana_strokes={kana_count}, pitch_accents={pitch_count}"
    )
    return 0


if __name__ == "__main__":
    sys.exit(main())
