# Domain Docs

How the engineering skills should consume this repo's domain documentation when exploring the codebase.

## This repo's layout: single-context

This repo is **single-context**. The whole app (one Flutter project, one `lib/`) shares one vocabulary, so there is exactly one `GLOSSARY.md` at the repo root, and architecture decisions live in `docs/adr/`. There is no `GLOSSARY-MAP.md` and no per-subproject `GLOSSARY.md` file. This was confirmed with the user at setup time.

Neither `GLOSSARY.md` nor `docs/adr/` exists yet: this setup deliberately does not create them. The `/domain-modeling` skill creates them lazily, the first time a term or a decision is actually resolved.

## Before exploring, read these

- **`GLOSSARY.md`** at the repo root.
- **`docs/adr/`**: read ADRs that touch the area you're about to work in.

If any of these files don't exist, **proceed silently**. Don't flag their absence; don't suggest creating them upfront. The `/domain-modeling` skill (reached via `/grill-with-docs` and `/improve-codebase-architecture`) creates them lazily when terms or decisions actually get resolved.

## File structure

```
koe/
├── GLOSSARY.md          ← created lazily by /domain-modeling
├── docs/
│   ├── adr/             ← created lazily by /domain-modeling
│   │   └── 0001-<decision>.md
│   └── agents/          ← this setup's output
│       ├── issue-tracker.md
│       ├── triage-labels.md
│       ├── domain.md
│       └── workspace.yaml
└── lib/
```

If this repo ever grows a genuine second context, switch to multi-context by adding a root `GLOSSARY-MAP.md` pointing at per-context `GLOSSARY.md` files, and update this file.

## Use the glossary's vocabulary

When your output names a domain concept (in an issue title, a refactor proposal, a hypothesis, a test name), use the term as defined in `GLOSSARY.md`. Don't drift to synonyms the glossary explicitly avoids.

If the concept you need isn't in the glossary yet, that's a signal: either you're inventing language the project doesn't use (reconsider) or there's a real gap (note it for `/domain-modeling`).

## Flag ADR conflicts

If your output contradicts an existing ADR, surface it explicitly rather than silently overriding:

> _Contradicts ADR-0007 (event-sourced orders), but worth reopening because…_
