---
status: accepted
---

# Unified FSRS-5 Card State Replacing Legacy Fixed-Ladder Tables

Koe previously stored scheduling state across five near-identical fixed-ladder tables (`kana_state`, `vocab_state`, `naturalness_state`, `grammar_state`, `anki_state`) with binary pass/fail grading and a 30-day ceiling. We replace this with a single unified `card_state` table keyed by `(deck, card_id)` and an append-only `revlog` table driven by the FSRS-5 algorithm with four grades (`Again`, `Hard`, `Good`, `Easy`), migrating existing rows in DB v6 while keeping legacy tables read-only for safety.

## Considered Options

- Keep the 30-day fixed ladder per table and only swap UI labels.
- Implement SM-2 ease factors without a forgetting curve or retention target.
- Adopt FSRS-5 with unified `card_state` + append-only `revlog`.

## Consequences

- All Anki and Kana intervals grow naturally up to 1,825 days with configurable retention targets and 1-level in-session undo.
- Legacy tables remain intact during v0.8.0 so `due_at` timestamps are preserved verbatim and downgrades/audits lose no history.
