#!/usr/bin/env python3
"""Build assets/koe_dict.db from open-license Japanese datasets.

Sources (cached in .cache/dict_src/):
  - scriptin/jmdict-simplified (JMdict common, JMdict examples, KANJIDIC2, KRADFILE)
  - davidluzgouveia/kanji-data (5-level JLPT N5-N1 mapping)
  - KanjiVG (SVG stroke paths for all 92 Hiragana + Katakana)
"""

from __future__ import annotations

import gzip
import json
import os
import re
import sqlite3
import urllib.request
import xml.etree.ElementTree as ET
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
CACHE_DIR = ROOT / ".cache" / "dict_src"
OUT_DB = ROOT / "assets" / "koe_dict.db"

HIRAGANA_46 = list(
    "あいうえおかきくけこさしすせそたちつてとなにぬねのはひふへほまみむめもやゆよらりるれろわをん"
)
KATAKANA_46 = list(
    "アイウエオカキクケコサシスセソタチツテトナニヌネノハヒフヘホマミムメモヤユヨラリルレロワヲン"
)

# Hepburn kana -> romaji table (hiragana base; katakana is normalized first).
DIGRAPHS = {
    "きゃ": "kya", "きゅ": "kyu", "きょ": "kyo",
    "しゃ": "sha", "しゅ": "shu", "しょ": "sho",
    "ちゃ": "cha", "ちゅ": "chu", "ちょ": "cho",
    "にゃ": "nya", "にゅ": "nyu", "にょ": "nyo",
    "ひゃ": "hya", "ひゅ": "hyu", "ひょ": "hyo",
    "みゃ": "mya", "みゅ": "myu", "みょ": "myo",
    "りゃ": "rya", "りゅ": "ryu", "りょ": "ryo",
    "ぎゃ": "gya", "ぎゅ": "gyu", "ぎょ": "gyo",
    "じゃ": "ja", "じゅ": "ju", "じょ": "jo",
    "ぢゃ": "ja", "ぢゅ": "ju", "ぢょ": "jo",
    "びゃ": "bya", "びゅ": "byu", "びょ": "byo",
    "ぴゃ": "pya", "ぴゅ": "pyu", "ぴょ": "pyo",
    "ふぁ": "fa", "ふぃ": "fi", "ふぇ": "fe", "ふぉ": "fo",
    "うぃ": "wi", "うぇ": "we", "うぉ": "wo",
    "てぃ": "ti", "でぃ": "di", "とぅ": "tu", "どぅ": "du",
    "ちぇ": "che", "しぇ": "she", "じぇ": "je",
    "ヴぁ": "va", "ヴぃ": "vi", "ヴぇ": "ve", "ヴぉ": "vo",
}

MONOGRAPHS = {
    "あ": "a", "い": "i", "う": "u", "え": "e", "お": "o",
    "か": "ka", "き": "ki", "く": "ku", "け": "ke", "こ": "ko",
    "さ": "sa", "し": "shi", "す": "su", "せ": "se", "そ": "so",
    "た": "ta", "ち": "chi", "つ": "tsu", "て": "te", "と": "to",
    "な": "na", "に": "ni", "ぬ": "nu", "ね": "ne", "の": "no",
    "は": "ha", "ひ": "hi", "ふ": "fu", "へ": "he", "ほ": "ho",
    "ま": "ma", "み": "mi", "む": "mu", "め": "me", "も": "mo",
    "や": "ya", "ゆ": "yu", "よ": "yo",
    "ら": "ra", "り": "ri", "る": "ru", "れ": "re", "ろ": "ro",
    "わ": "wa", "を": "wo", "ん": "n",
    "が": "ga", "ぎ": "gi", "ぐ": "gu", "げ": "ge", "ご": "go",
    "ざ": "za", "じ": "ji", "ず": "zu", "ぜ": "ze", "ぞ": "zo",
    "だ": "da", "ぢ": "ji", "づ": "zu", "で": "de", "ど": "do",
    "ば": "ba", "び": "bi", "ぶ": "bu", "べ": "be", "ぼ": "bo",
    "ぱ": "pa", "ぴ": "pi", "ぷ": "pu", "ぺ": "pe", "ぽ": "po",
    "ぁ": "a", "ぃ": "i", "ぅ": "u", "ぇ": "e", "ぉ": "o",
    "ゃ": "ya", "ゅ": "yu", "ょ": "yo", "ゎ": "wa",
    "ヴ": "vu",
}


def to_hiragana(text: str) -> str:
    out = []
    for ch in text:
        code = ord(ch)
        # Katakana U+30A1..U+30F6 -> Hiragana U+3041..U+3096
        if 0x30A1 <= code <= 0x30F6:
            out.append(chr(code - 0x60))
        else:
            out.append(ch)
    return "".join(out)


def kana_to_romaji(kana: str) -> str:
    h = to_hiragana(kana)
    out = []
    i = 0
    n = len(h)
    while i < n:
        ch = h[i]
        if ch == "っ":
            if i + 1 < n:
                nxt = h[i + 1 : i + 3]
                r = DIGRAPHS.get(nxt) or MONOGRAPHS.get(h[i + 1], "")
                if r:
                    out.append("t" if r.startswith("ch") else r[0])
            i += 1
            continue
        if ch == "ー":
            if out and out[-1] and out[-1][-1] in "aeiou":
                out.append(out[-1][-1])
            i += 1
            continue
        if i + 1 < n and h[i : i + 2] in DIGRAPHS:
            out.append(DIGRAPHS[h[i : i + 2]])
            i += 2
            continue
        if ch in MONOGRAPHS:
            out.append(MONOGRAPHS[ch])
        i += 1
    return "".join(out).lower()


def extract_kanji(text: str) -> list[str]:
    seen: set[str] = set()
    res: list[str] = []
    for ch in text:
        if 0x4E00 <= ord(ch) <= 0x9FFF and ch not in seen:
            seen.add(ch)
            res.append(ch)
    return res


def ensure_downloads() -> None:
    CACHE_DIR.mkdir(parents=True, exist_ok=True)

    def fetch_json(url: str) -> dict:
        req = urllib.request.Request(url, headers={"User-Agent": "koe-dict-builder"})
        with urllib.request.urlopen(req, timeout=30) as resp:
            return json.loads(resp.read().decode("utf-8"))

    def download(url: str, target: Path) -> None:
        if target.exists() and target.stat().st_size > 0:
            return
        print(f"Downloading {target.name}...")
        req = urllib.request.Request(url, headers={"User-Agent": "koe-dict-builder"})
        with urllib.request.urlopen(req, timeout=120) as resp, open(target, "wb") as f:
            f.write(resp.read())

    need_jm = any(
        not (CACHE_DIR / f"{k}.zip").exists()
        for k in ("eng-common", "examples-eng", "kanjidic2-en", "kradfile")
    )
    if need_jm:
        rel = fetch_json("https://api.github.com/repos/scriptin/jmdict-simplified/releases/latest")
        for asset in rel["assets"]:
            name = asset["name"]
            if not name.endswith(".zip"):
                continue
            for key in ("eng-common", "examples-eng", "kanjidic2-en", "kradfile"):
                if key in name:
                    download(asset["browser_download_url"], CACHE_DIR / f"{key}.zip")

    if not (CACHE_DIR / "kanjivg.xml.gz").exists():
        rel_kvg = fetch_json("https://api.github.com/repos/KanjiVG/kanjivg/releases/latest")
        for asset in rel_kvg["assets"]:
            if asset["name"].endswith(".xml.gz"):
                download(asset["browser_download_url"], CACHE_DIR / "kanjivg.xml.gz")

    download(
        "https://raw.githubusercontent.com/davidluzgouveia/kanji-data/master/kanji-jouyou.json",
        CACHE_DIR / "kanji-jouyou.json",
    )
    download(
        "https://raw.githubusercontent.com/mifunetoshiro/kanjium/master/data/source_files/raw/accents.txt",
        CACHE_DIR / "kanjium_accents.txt",
    )


def load_zip_json(path: Path) -> dict:
    with zipfile.ZipFile(path) as zf:
        inner = zf.namelist()[0]
        return json.loads(zf.read(inner).decode("utf-8"))


def build() -> None:
    ensure_downloads()
    OUT_DB.parent.mkdir(parents=True, exist_ok=True)
    if OUT_DB.exists():
        OUT_DB.unlink()

    print("Loading datasets...")
    common_words = load_zip_json(CACHE_DIR / "eng-common.zip")["words"]
    examples_words = load_zip_json(CACHE_DIR / "examples-eng.zip")["words"]
    kanjidic = load_zip_json(CACHE_DIR / "kanjidic2-en.zip")["characters"]
    kradfile = load_zip_json(CACHE_DIR / "kradfile.zip")["kanji"]
    with open(CACHE_DIR / "kanji-jouyou.json", encoding="utf-8") as f:
        jouyou = json.load(f)

    # Load Kanjium pitch accents: (surface, reading) -> pattern, plus table rows.
    pitch_by_pair: dict[tuple[str, str], str] = {}
    pitch_by_reading: dict[str, str] = {}
    pitch_rows: list[tuple[str, str, str]] = []
    with open(CACHE_DIR / "kanjium_accents.txt", encoding="utf-8") as f:
        for line in f:
            parts = line.rstrip("\r\n").split("\t")
            if len(parts) < 3:
                continue
            surface, reading, raw_pat = parts[0].strip(), parts[1].strip(), parts[2].strip()
            m = re.search(r"\d+", raw_pat)
            if not m or not surface or not reading:
                continue
            pat = m.group(0)
            pitch_rows.append((surface, reading, pat))
            pitch_by_pair.setdefault((surface, reading), pat)
            pitch_by_reading.setdefault(reading, pat)

    # Index examples by JMdict word id.
    examples_by_word: dict[str, list[tuple[str, str, str]]] = {}
    for w in examples_words:
        wid = str(w["id"])
        pairs: list[tuple[str, str, str]] = []
        for s in w.get("sense", []):
            for ex in s.get("examples", []):
                sents = ex.get("sentences", [])
                jp = next((x["text"] for x in sents if x.get("lang") == "jpn"), "")
                en = next((x["text"] for x in sents if x.get("lang") == "eng"), "")
                src_id = str(ex.get("source", {}).get("value", ""))
                if jp and en and len(jp) <= 65 and len(en) <= 130:
                    pairs.append((src_id, jp, en))
        if pairs:
            examples_by_word[wid] = pairs

    conn = sqlite3.connect(OUT_DB)
    cur = conn.cursor()
    cur.executescript(
        """
        PRAGMA journal_mode = OFF;
        PRAGMA synchronous = OFF;

        CREATE TABLE words (
          id INTEGER PRIMARY KEY,
          kanji TEXT,
          reading TEXT NOT NULL,
          romaji TEXT NOT NULL,
          gloss TEXT NOT NULL,
          common INTEGER NOT NULL DEFAULT 1,
          jlpt INTEGER,
          pitch TEXT
        );

        CREATE TABLE pitch_accents (
          surface TEXT NOT NULL,
          reading TEXT NOT NULL,
          pattern TEXT NOT NULL
        );

        CREATE TABLE kanji (
          char TEXT PRIMARY KEY,
          jlpt INTEGER NOT NULL,
          onyomi TEXT,
          kunyomi TEXT,
          meanings TEXT NOT NULL,
          strokes INTEGER NOT NULL DEFAULT 0,
          radicals TEXT
        );

        CREATE TABLE sentences (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          jp TEXT NOT NULL UNIQUE,
          en TEXT NOT NULL
        );

        CREATE TABLE word_sentence (
          word_id INTEGER NOT NULL,
          sentence_id INTEGER NOT NULL,
          PRIMARY KEY (word_id, sentence_id)
        );

        CREATE TABLE sentence_kanji (
          kanji TEXT NOT NULL,
          sentence_id INTEGER NOT NULL,
          PRIMARY KEY (kanji, sentence_id)
        );

        CREATE TABLE kana_strokes (
          glyph TEXT PRIMARY KEY,
          script TEXT NOT NULL,
          paths_json TEXT NOT NULL
        );
        """
    )

    # 1. Kanji (all 2,136 Jouyou + any JLPT kanji in KANJIDIC2).
    kanji_jlpt_map: dict[str, int] = {}
    kanji_rows = []
    seen_kanji: set[str] = set()

    for ch_entry in kanjidic:
        ch = ch_entry["literal"]
        j_info = jouyou.get(ch)
        misc = ch_entry.get("misc", {})
        old_jlpt = misc.get("jlptLevel")
        grade = misc.get("grade")

        jlpt: int | None = None
        if j_info and j_info.get("jlpt_new") in (1, 2, 3, 4, 5):
            jlpt = int(j_info["jlpt_new"])
        elif old_jlpt in (1, 2, 3, 4):
            if old_jlpt == 4:
                jlpt = 5 if grade == 1 else 4
            elif old_jlpt == 3:
                jlpt = 3 if (grade or 9) > 3 else 4
            elif old_jlpt == 2:
                jlpt = 2
            else:
                jlpt = 1
        elif j_info is not None:
            jlpt = 1  # Non-exam Jouyou -> treat under N1 bucket

        if jlpt is None:
            continue

        seen_kanji.add(ch)
        kanji_jlpt_map[ch] = jlpt

        groups = (ch_entry.get("readingMeaning") or {}).get("groups") or []
        on_list: list[str] = []
        kun_list: list[str] = []
        meanings: list[str] = []
        for g in groups:
            for r in g.get("readings", []):
                if r.get("type") == "ja_on":
                    on_list.append(r["value"])
                elif r.get("type") == "ja_kun":
                    kun_list.append(r["value"])
            for m in g.get("meanings", []):
                if m.get("lang") == "en":
                    meanings.append(m["value"])
        if not meanings and j_info:
            meanings = j_info.get("meanings", [])
        strokes = (misc.get("strokeCounts") or [0])[0] or 0
        rads = kradfile.get(ch, [])

        kanji_rows.append(
            (
                ch,
                jlpt,
                " / ".join(on_list[:4]),
                " / ".join(kun_list[:4]),
                ", ".join(meanings[:5]),
                strokes,
                " ".join(rads),
            )
        )

    cur.executemany(
        "INSERT OR REPLACE INTO kanji (char, jlpt, onyomi, kunyomi, meanings, strokes, radicals) VALUES (?, ?, ?, ?, ?, ?, ?)",
        kanji_rows,
    )

    # 2. Words (common JMdict entries) + Tatoeba sentences.
    sentence_id_by_jp: dict[str, int] = {}
    word_rows = []
    ws_links: list[tuple[int, int]] = []
    sk_links: set[tuple[str, int]] = set()
    max_sentences = 25000

    for w in common_words:
        wid = int(w["id"])
        k_forms = w.get("kanji", [])
        r_forms = w.get("kana", [])
        if not r_forms:
            continue

        primary_k = next((k["text"] for k in k_forms if k.get("common")), k_forms[0]["text"] if k_forms else None)
        primary_r = next((r["text"] for r in r_forms if r.get("common")), r_forms[0]["text"])
        romaji = kana_to_romaji(primary_r)

        gloss_parts: list[str] = []
        for s in w.get("sense", [])[:4]:
            gs = [g["text"] for g in s.get("gloss", []) if g.get("lang", "eng") == "eng"]
            if gs:
                gloss_parts.append(", ".join(gs[:3]))
        gloss = " ; ".join(gloss_parts)
        if not gloss:
            continue

        chars = extract_kanji(primary_k or "")
        jlpt_levels = [kanji_jlpt_map[c] for c in chars if c in kanji_jlpt_map]
        word_jlpt = min(jlpt_levels) if jlpt_levels else None
        pitch_pat = (
            pitch_by_pair.get((primary_k or primary_r, primary_r))
            or pitch_by_pair.get((primary_k or "", to_hiragana(primary_r)))
            or pitch_by_reading.get(primary_r)
            or pitch_by_reading.get(to_hiragana(primary_r))
        )

        word_rows.append((wid, primary_k, primary_r, romaji, gloss, 1, word_jlpt, pitch_pat))

        # Attach up to 2 clean example sentences per common word, capped globally.
        ex_list = examples_by_word.get(str(wid), [])
        for _, jp, en in ex_list[:2]:
            sid = sentence_id_by_jp.get(jp)
            if sid is None:
                if len(sentence_id_by_jp) >= max_sentences:
                    continue
                cur.execute("INSERT INTO sentences (jp, en) VALUES (?, ?)", (jp, en))
                sid = cur.lastrowid
                assert sid is not None
                sentence_id_by_jp[jp] = sid
                for kc in extract_kanji(jp):
                    if kc in seen_kanji:
                        sk_links.add((kc, sid))
            ws_links.append((wid, sid))

    cur.executemany(
        "INSERT OR REPLACE INTO words (id, kanji, reading, romaji, gloss, common, jlpt, pitch) VALUES (?, ?, ?, ?, ?, ?, ?, ?)",
        word_rows,
    )
    cur.executemany(
        "INSERT INTO pitch_accents (surface, reading, pattern) VALUES (?, ?, ?)",
        pitch_rows,
    )
    cur.executemany(
        "INSERT OR IGNORE INTO word_sentence (word_id, sentence_id) VALUES (?, ?)",
        ws_links,
    )
    cur.executemany(
        "INSERT OR IGNORE INTO sentence_kanji (kanji, sentence_id) VALUES (?, ?)",
        list(sk_links),
    )

    # 3. KanjiVG stroke paths for all 92 Hiragana + Katakana.
    target_kana: dict[str, tuple[str, str]] = {}
    for ch in HIRAGANA_46:
        target_kana[f"kvg:kanji_{ord(ch):05x}"] = (ch, "hiragana")
    for ch in KATAKANA_46:
        target_kana[f"kvg:kanji_{ord(ch):05x}"] = (ch, "katakana")

    kana_rows = []
    with gzip.open(CACHE_DIR / "kanjivg.xml.gz", "rb") as f:
        tree = ET.parse(f)
        for node in tree.getroot():
            kid = node.attrib.get("id")
            if kid in target_kana:
                glyph, script = target_kana[kid]
                paths = [
                    el.attrib["d"]
                    for el in node.iter()
                    if el.tag.endswith("path") and el.attrib.get("d")
                ]
                kana_rows.append((glyph, script, json.dumps(paths)))

    cur.executemany(
        "INSERT OR REPLACE INTO kana_strokes (glyph, script, paths_json) VALUES (?, ?, ?)",
        kana_rows,
    )

    # Indexes for fast offline search without FTS5 dependency.
    cur.executescript(
        """
        CREATE INDEX idx_words_romaji ON words (romaji);
        CREATE INDEX idx_words_reading ON words (reading);
        CREATE INDEX idx_words_kanji ON words (kanji);
        CREATE INDEX idx_pitch_surface ON pitch_accents (surface);
        CREATE INDEX idx_pitch_reading ON pitch_accents (reading);
        CREATE INDEX idx_kanji_jlpt ON kanji (jlpt);
        CREATE INDEX idx_sk_kanji ON sentence_kanji (kanji);
        CREATE INDEX idx_ws_word ON word_sentence (word_id);
        """
    )

    conn.commit()
    conn.execute("VACUUM")
    conn.close()

    size_mb = OUT_DB.stat().st_size / (1024 * 1024)
    print(
        f"Built {OUT_DB} ({size_mb:.2f} MB): "
        f"{len(word_rows)} words, {len(kanji_rows)} kanji, "
        f"{len(sentence_id_by_jp)} sentences, {len(kana_rows)} kana stroke sets, "
        f"{len(pitch_rows)} pitch accents"
    )


if __name__ == "__main__":
    build()
