"""Build the offline grammar-pattern and vocabulary assets from OpenJLPT + Tatoeba."""
import bz2, json, re, sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
SRC = ROOT / "data"
OUT = ROOT / "assets" / "library"
OUT.mkdir(parents=True, exist_ok=True)
LEVELS = ["n5", "n4", "n3", "n2", "n1"]

def load_json(p):
    return json.loads(Path(p).read_text(encoding="utf-8"))

def read_tsv_bz2(p):
    with bz2.open(p, "rt", encoding="utf-8") as f:
        for line in f:
            yield line.rstrip("\n").split("\t")

# --- Tatoeba index -------------------------------------------------------
jpn = {}
for row in read_tsv_bz2(SRC / "tatoeba/jpn_sentences.tsv.bz2"):
    if len(row) >= 3 and row[2].strip():
        jpn[row[0]] = row[2].strip()

eng = {}
for row in read_tsv_bz2(SRC / "tatoeba/eng_sentences.tsv.bz2"):
    if len(row) >= 3 and row[2].strip():
        eng[row[0]] = row[2].strip()

jpn_eng = {}
for row in read_tsv_bz2(SRC / "tatoeba/jpn-eng_links.tsv.bz2"):
    if len(row) >= 2 and row[0] in jpn and row[1] in eng:
        jpn_eng.setdefault(row[0], row[1])

print(f"tatoeba: {len(jpn)} jpn, {len(eng)} eng, {len(jpn_eng)} pairs", file=sys.stderr)

def pattern_key(pattern: str) -> str:
    key = pattern.replace("〜", "").replace("～", "").replace("*", "").strip()
    key = re.sub(r"\(.*?\)|（.*?）", "", key).strip()
    return key

def pick_examples(key, limit=4, min_len=5, max_len=45):
    if not key:
        return []
    try:
        rx = re.compile(re.escape(key))
    except re.error:
        return []
    hits = []
    for sid, text in jpn.items():
        if not (min_len <= len(text) <= max_len):
            continue
        if rx.search(text):
            eid = jpn_eng.get(sid)
            hits.append({"ja": text, "en": eng.get(eid, "")})
            if len(hits) >= limit * 8:
                break
    return hits[:limit]

# --- Grammar ------------------------------------------------------------
patterns = []
for level in LEVELS:
    for g in load_json(SRC / f"ojlpt/grammar-{level}.json"):
        key = pattern_key(g["pattern"])
        extra = pick_examples(key)
        seen = {e["ja"] for e in g.get("examples", [])}
        examples = list(g.get("examples", []))
        for e in extra:
            if e["ja"] not in seen:
                examples.append({"ja": e["ja"], "en": e["en"]})
                seen.add(e["ja"])
        patterns.append({
            "id": g["id"],
            "level": g["level"],
            "pattern": g["pattern"],
            "romaji": g.get("romaji", ""),
            "meaning": g.get("meaning", ""),
            "formation": g.get("formation", ""),
            "notes": g.get("notes", ""),
            "tags": g.get("tags", []),
            "examples": [{"ja": e.get("ja", ""), "furigana": e.get("furigana", ""), "en": e.get("en", "")} for e in examples],
        })

# --- Vocab --------------------------------------------------------------
words = []
for level in LEVELS:
    for w in load_json(SRC / f"ojlpt/vocab-{level}.json"):
        words.append({
            "id": w["id"],
            "level": w["level"],
            "word": w["word"],
            "reading": w.get("reading", ""),
            "romaji": w.get("romaji", ""),
            "meanings": w.get("meanings", []),
            "pos": w.get("pos", []),
            "examples": [{"ja": e.get("ja", ""), "furigana": e.get("furigana", ""), "en": e.get("en", "")} for e in w.get("examples", [])],
        })

(OUT / "patterns.json").write_text(json.dumps(patterns, ensure_ascii=False, separators=(",", ":")), encoding="utf-8")
(OUT / "words.json").write_text(json.dumps(words, ensure_ascii=False, separators=(",", ":")), encoding="utf-8")

ex = sum(len(p["examples"]) for p in patterns)
print(f"patterns={len(patterns)} examples={ex} avg={ex/len(patterns):.1f}")
print(f"words={len(words)} word_examples={sum(len(w['examples']) for w in words)}")
for f in ("patterns.json", "words.json"):
    print(f, (OUT / f).stat().st_size // 1024, "KB")
