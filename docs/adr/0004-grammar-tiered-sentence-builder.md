---
status: accepted
---

# Tiered Grammar Sentence Builder Replacing Passive Drills

Passively flipping grammar flashcards does not train Japanese SOV word order or particle selection needed for fluent speech. We replace the `Review` tab and passive grammar cards with a dedicated `Grammar` tab containing 50 curated spoken patterns spanning three tiers (`Foundation N5`, `Conversational N4–N3`, `Native Nuance N2–N1`), where each pattern runs a 3-step active flow: plain rule + formula, interactive word-tile assembly + particle/nuance blank, and self-initiated spoken sentence production.

## Considered Options

- Keep passive `GrammarDrillScreen` and `ReviewScreen` error ledger.
- Build a free-text Japanese parser/grader without structured tiles.
- Ship a 50-pattern 3-step active builder (Rule → Tiles & Blank → Speak).

## Consequences

- Learners practice native sentence construction and nuance connectors (`〜わけ`, `〜んじゃない`, `〜てしまう`, `〜はず`, etc.) without fighting IME input or brittle free-text grading.
- `ReviewScreen` and `VocabDrillScreen` are removed cleanly from navigation and codebase, keeping `Today` focused and unbloated.
