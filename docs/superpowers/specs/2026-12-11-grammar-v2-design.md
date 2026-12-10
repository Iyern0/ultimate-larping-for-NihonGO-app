# Grammar v2 — the turn trainer

Date: 2026-12-11 · Status: **approved** (owner chose Option 1, bundled audio, assistant drafts content)

Research and rationale: `docs/research/grammar-revamp.md`. This spec is the build contract.

## Problem

The 0.8.0 Grammar tab teaches 50 JLPT-ordered patterns in a single silent pass, marks them complete
forever, and never reschedules them. It builds declarative knowledge, not the ability to say
something casually in a conversation.

## Shape

The unit of study becomes a **turn**: one line you hear, one line you answer.

```
Turn
  id            react-01
  prompt        jp, en, audio
  replies       [{register: friend|colleague|stranger, jp, audio, note}]
  contrast      {jp, why}          — the near-miss and why it is off
  note          ≤2 sentences, shown only after a miss
```

Six units, ordered by conversational function (not JLPT):

| id | title | function | turns |
|---|---|---|---|
| react | React | keep the floor, back-channel | 20 |
| ask | Ask | get info casually | 20 |
| explain | Explain | んだ / んだけど / から / けど | 20 |
| soften | Soften | favors, permission, hedges | 20 |
| compress | Compress | contractions | 20 |
| connect | Connect | discourse markers, repair | 20 |

The 50 existing patterns stay reachable as a **reference library** (read-only), not the study path.

## Study loop (one turn, < 40 s)

1. Prompt audio plays automatically; Japanese text visible, English behind a toggle.
2. Learner **chooses the listener** (friend / colleague / stranger) *before* answering — the register
   choice is part of the task.
3. Learner says the reply aloud; taps **Reveal**.
4. Model reply for the chosen register appears, with audio; the other registers are one tap away.
5. Self-grade: **Missed** (Again) / **Close** (Hard) / **Nailed it** (Good) → existing FSRS.
6. On Missed/Close, show `note` and `contrast` (≤2 sentences, tied to that turn only).

No rule screen before the turn. "Why?" is available on the result panel.

## Scheduling

Grammar turns reuse the existing FSRS engine with `deck = 'grammar'` and `card_id = turn.id`
(`card_state` + `revlog`), so misses come back in hours and passes spread out. Unseen turns are
seeded as `state = 0` rows on first open. The Grammar tab shows **Review (N due)** plus the unit
list, and Today can surface the same queue later.

## Content and audio

- Content lives in `assets/grammar/turns.json` (single source of truth; easy to review and edit).
- Audio is generated offline from the same JSON with Windows SAPI (Haruka, ja-JP) → WAV → ffmpeg
  MP3, written to `assets/audio/grammar/`. No cloud, no runtime TTS, works offline.
- Regeneration: `tool/gen_grammar_audio.ps1` (idempotent; `-Force` to redo).

## Verification

- `flutter analyze` clean; `flutter test` passes.
- Unit test: JSON parses, 6 units × 20 turns, every turn has ≥2 replies and one friend reply, ids
  unique, every referenced audio file exists.
- Manual: install APK, open Grammar → a due turn → hear audio → reveal → grade → next.

## Out of scope (later)

Dialogue capstones with 4/3/2 timing, recording/pronunciation scoring, Today integration, deleting
the legacy pattern library.
