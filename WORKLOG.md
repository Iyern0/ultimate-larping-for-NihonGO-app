# WORKLOG — Koe

Running record of work on the app. Newest entry at the bottom. Never edit a past entry; add a `CORRECTION` instead.

### 2026-11-29 15:05 — FSRS scheduler design spec
**What happened:** Audited the shipped scheduler, then designed its replacement over four decisions and three design sections; wrote the approved spec.
**Found / changed:** The current scheduler is a fixed `[1, 3, 7, 14, 30]` ladder (`lib/data/database.dart:209-212`): a mature card caps at 30 days where Anki reaches ~250, and any miss resets `streak` to 0 so hard cards re-walk 1→3→7 forever. `lapses` is written (`:218`) but never read, so there is no leech rule. No `revlog` table exists, so retention, cards/minute and "did this help" are all uncomputable. Card type is a fixed 7-field shape (`lib/data/vocabulary.dart:19-52`), which blocks arbitrary Anki fields later.
Decisions: schedule quality first; four grades (Again/Hard/Good/Easy); due-queue-first with a 20-min hard cap, no rollover debt; FSRS-5 with published default weights, no optimizer in v1. Retention target drops 0.90 → 0.85 for ~39% fewer reviews (interval ×1.64) when wanted. One `card_state` table + append-only `revlog` replace the four near-identical legacy tables; migration preserves `due_at` verbatim and deletes nothing.
**Artefacts:** `docs/superpowers/specs/2026-11-29-fsrs-scheduler-design.md` (new).
**Status:** ⚠️ provisional — spec approved, not yet planned or implemented.

### 2026-11-29 14:41 — matt-pocock skill config in the `koe` repo
**What happened:** Ran `/setup-matt-pocock-skills` against this repo. Issue backend = GitHub Issues (`gh`), default triage labels, single-context domain docs.
**Found / changed:** Created `AGENTS.md` (`## Agent skills`), `docs/agents/issue-tracker.md`, `docs/agents/triage-labels.md`, `docs/agents/domain.md`. `docs/agents/workspace.yaml` already existed from the deck plugin (`backendId: github`, `source: user`) and gained `layout: single`. Nine labels created on GitHub (`needs-triage` fbca04, `needs-info` d4c5f9, `ready-for-agent` 0e8a16, `ready-for-human` 1d76db, `wayfinder:map` 5319e7, `wayfinder:research` 006b75, `wayfinder:prototype` c2e0c6, `wayfinder:grilling` b60205, `wayfinder:task` fef2c0). Verified via `deck_context` (`initialized: true`, `preflight.ok: true`) and `gh label list` (all 9 present).
**Artefacts:** `AGENTS.md`, `docs/agents/{issue-tracker,triage-labels,domain}.md`, `docs/agents/workspace.yaml`.
**Status:** ⚠️ provisional — files not yet committed.

### 2026-11-29 15:07 — Committed the matt-pocock setup
**What happened:** Committed the four config files created at 14:41, unchanged.
**Found / changed:** Nothing edited; they are now tracked. `docs/agents/workspace.yaml` ships with its `layout: single` line.
**Artefacts:** `AGENTS.md`, `docs/agents/issue-tracker.md`, `docs/agents/triage-labels.md`, `docs/agents/domain.md`, `docs/agents/workspace.yaml`.
**Status:** ✅ confirmed

### 2026-11-29 15:10 — Published v0.5.0 release on GitHub
**What happened:** Created GitHub release `v0.5.0` with the 30 Oct release APK attached, then pushed the two local commits so the spec that the release notes reference actually exists on the remote.
**Found / changed:** The repo had zero releases, and `.gitignore:33` excludes `/build/`, so the APK could never have been committed — a release is the only GitHub delivery path. Asset `koe-0.5.0.apk`, 50,419,896 B (48.1 MiB), sha256 `14376cc9d66f7bbcdec9bd9ef9e574b245794be5367f412d80bf35b869034aa6`, upload state `uploaded`, digest matches the local file. Tag `v0.5.0` points at `0690426`, the only commit on the remote at release time; none of the newer commits touch app source.
**Artefacts:** GitHub release `v0.5.0` (asset `koe-0.5.0.apk`); `build/koe-0.5.0.apk` and `build/RELEASE_NOTES_v0.5.0.md` (both gitignored).
**Status:** ✅ confirmed
