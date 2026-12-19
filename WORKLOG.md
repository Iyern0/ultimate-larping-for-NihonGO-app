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

### 2026-11-29 15:26 — UI overhaul spec, and Anki `.apkg` research parked
**What happened:** The owner pivoted from the FSRS work: he wants Anki deck support (import decks from online, playing the deck's **own** audio) and a UI that is not "messy". Two design conversations ran, one per subsystem, and the UI one produced an approved spec.
**Found / changed:** Root cause of "messy" is that no chrome is owned centrally — four tabs (`lib/main.dart:53-77`) while `Speak` and `Review` are also pushed as drills from Today (`lib/screens/today.dart:80-88`), seven drill screens each building their own `Scaffold`+`AppBar`+close-`X`, and the empty card at `lib/screens/vocab_drill.dart:174-184` (`Spacer()` + 64 px word + `Spacer()`).
Decisions: keep the 4 tabs and clarify labels; front is a guess and the explanation lives behind "Show answer"; voice comes from imported decks, **not** TTS, so this batch ships silent cards; every screen states its purpose in one sentence with exactly one primary action; dark stays default (`lib/main.dart:21`); execution = shell owns the chrome, screens become bodies.
Anki format facts that shape batch 2: modern exports are zstd-compressed `collection.anki21b` (default since 2.1.50) and ship a **dummy** `collection.anki2` that must not be parsed first; `archive` 4.7.1 already has a zstd decoder and streams entries; the hard part is the three protobuf blobs (`notetypes.config`, `fields.config`, `templates.config`); no Flutter HTML widget applies a notetype's `<style>` block, so fidelity means a WebView.
**Artefacts:** `docs/superpowers/specs/2026-11-29-ui-overhaul-design.md` (new), `docs/research/anki-apkg-format.md` (new).
**Status:** ⚠️ provisional — UI spec approved, not planned or implemented; Anki import is batch 2 and unwritten.

### 2026-11-29 15:37 — Furigana on vocab examples (first slice of the UI spec)
**What happened:** Owner asked for furigana over every kanji, then answered "after Show answer only". Implemented that slice before starting Anki import.
**Found / changed:** Flutter has no native ruby, so `lib/ui/furigana.dart` renders each `{base|reading}` annotation as a `WidgetSpan` holding a two-line column (reading at 44 % of the base size, 70 % opacity). Notation wraps only the kanji run — `{食|た}べた` — so okurigana stays at full size. Readings live in one table, `lib/data/ruby.dart`, keyed by card id; a card with no entry renders plain, because a wrong reading is worse than none.
Coverage: **46 of 46** examples that contain kanji are annotated (60 cards total, 14 examples have no kanji). Verified by script, not by eye: stripped annotations equal the original `example` string for all 46, zero mismatches. One gap was caught this way — `v-chotto` and `v-matsu` share the example `ちょっと待って。`, and only one had an entry.
Wired into the reveal block at `lib/screens/vocab_drill.dart` (replaces the plain `Text(card.example)`).
**Artefacts:** `lib/ui/furigana.dart` (new), `lib/data/ruby.dart` (new), `lib/screens/vocab_drill.dart` (import + one widget swap).
**Status:** ⚠️ provisional — `flutter analyze` clean; **visual result unverified**, no device or AVD in this environment, so ruby baseline alignment is unproven until seen on the phone.

### 2026-11-29 17:20 — Anki `.apkg` import spec approved
**What happened:** Second and last design conversation before implementation: how Koe imports a downloaded Anki deck, renders it natively and studies it. Two sections approved in chat, then written up as a spec.
**Found / changed:** Decisions, asked one at a time: native renderer (no WebView); every imported card resets to **new** (the deck's due dates and intervals are discarded); a **fifth tab "Decks"**; import via in-app button + `file_picker` (no intent filter in v1); audio never autoplays, clips appear on the answer side.
Schema v3 → v4 adds four tables — `decks`, `anki_notes`, `anki_cards`, `anki_state` — with `anki_state` mirroring the six columns of `vocab_state` so `_recordCard` (`lib/data/database.dart:192-229`) records imported cards without a second scheduler. Existing 139 cards untouched.
Cards are rendered **once at import** into an internal "Koe text" markup (`{漢字|かんじ}` ruby, `[sound:]`, `[img:]`, `\n`) that the existing `FuriganaText` and `audioplayers` already handle, so the study screen needs no HTML engine. Constructs outside the supported template subset (`{{type:}}`, `{{tts:}}`, LaTeX, `<style>`, …) set `simplified = 1` and the card shows a chip instead of silently rendering half a card.
Re-import policy (decided, not asked): a deck whose name matches an existing one is replaced in one transaction, old media directory deleted only after the new rows land.
Verification path for a machine with no device: `tool/inspect_apkg.dart` CLI over `sqlite3` FFI parses a real `.apkg`, plus one fixture `.apkg` with exact expected front/back strings.
**Artefacts:** `docs/superpowers/specs/2026-11-29-anki-import-design.md` (new).
**Status:** ✅ confirmed — spec written and committed; no code written yet.

### 2026-11-29 17:45 — UI shell, tokens and card face (spec batch 1, first half)
**What happened:** Built the two files every later screen depends on, then converted the tab screens onto them and rebuilt the word card.
**Found / changed:** `lib/ui/tokens.dart` (spacing 4-32, radii 20/14/999, five type roles, `koeSurface`) and `lib/ui/page.dart` — `KoePage` owns the chrome: eyebrow, purpose sentence, optional `(done, total)` bar, one primary action (or a `footer` slot for the binary pair), one exit (`End` + Android back through one path, warning when cards remain), safe area and keyboard insets once. `pushKoeScreen` replaces hand-built routes.
`lib/ui/card_face.dart` — fixed slots (reading → meaning → example → translation → chips), ruby through the existing `FuriganaText`, plus `BinaryAnswerRow` as the one widget the FSRS batch will swap.
Converted: `lib/screens/today.dart` (Speaking/Review blocks now call `onOpenTab` instead of pushing duplicate screens), `lib/screens/review.dart` (FAB replaced by the single primary `Log a correction`), `lib/screens/progress.dart` (read-only, no primary), `lib/screens/vocab_drill.dart` (318 → 219 lines, its `Scaffold`+`AppBar` gone).
`lib/main.dart` passes `onOpenTab` and drops the outer `SafeArea`; `Scaffold` now appears exactly twice in the app — `lib/main.dart` and `lib/ui/page.dart`.
**Artefacts:** `lib/ui/tokens.dart`, `lib/ui/page.dart`, `lib/ui/card_face.dart`, `lib/main.dart`, `lib/screens/{today,review,progress,vocab_drill}.dart`, `docs/superpowers/plans/2026-11-29-ui-shell-and-anki-import.md`. Commit `0d9607f` plus a follow-up for the card face.
**Status:** ⚠️ provisional — `flutter analyze` clean, **nothing visually verified** (no device, no AVD); five drill screens still carry their own chrome.

### 2026-11-29 18:05 — Remaining five drill screens converted (batch 1 complete)
**What happened:** Finished the chrome unification: the last five screens that still built their own `Scaffold`+`AppBar`+close-X now return `KoePage` bodies.
**Found / changed:** `lib/screens/kana_gate.dart` (glyph as the card face, romaji in the reading slot, `Show answer` → binary pair), `lib/screens/grammar_drill.dart` (pattern block + numbered prompts, binary pair pinned in the footer), `lib/screens/naturalness_drill.dart` (target stays visible, kind chip, binary pair), `lib/screens/retell_screen.dart` (timer ring, `Start talking`/`Finish` as the single primary, `Reset timer` demoted to the footer), `lib/screens/speaking_drill.dart` (record/stop/next as the primary, `Hear it` in the footer, metrics block rebuilt on the type scale).
Every screen now states its purpose in one sentence and carries exactly one primary action; exits go through `End`/back with a confirm when work remains.
Verification: `flutter analyze` → "No issues found!"; `Scaffold(` appears only in `lib/main.dart` and `lib/ui/page.dart` (grep), down from 8 screen files.
**Artefacts:** `lib/screens/{kana_gate,grammar_drill,naturalness_drill,retell_screen,speaking_drill}.dart`.
**Status:** ⚠️ provisional — compiles and analyses clean; **still not seen on a screen** (no device, no AVD).

### 2026-11-29 17:50 — Anki import lands: schema v4, .apkg reader, Decks tab
**What happened:** Built the Anki half of the batch — database schema 4, an `.apkg` reader (ZIP + zstd + SQLite), the template renderer, the importer, a fifth `Decks` tab and the deck study screen. `flutter analyze` clean; `flutter test` 10/10.
**Found / changed:**
- Schema v4 adds `decks`, `anki_notes`, `anki_cards`, `anki_state`; the state table keys on TEXT because `_recordCard` writes a string id (deviation recorded in the spec's Amendments).
- `lib/data/anki/template.dart` renders `{{Field}}`, `{{#F}}`/`{{^F}}`, `{{FrontSide}}`, `furigana/kanji/kana/cloze/text`; anything else degrades to a `simplified` chip instead of a half-rendered card.
- First test run failed 6/10 and the failure was in the **test helper** (it reused a fixed note type instead of the templates it was given), not in the renderer. Re-running after fixing the helper is what actually proves the renderer.
- Unproven: the ZIP/SQLite path cannot execute on this host (`sqflite` needs a device) and there is no device or AVD, so import on a real `.apkg` is untested end to end.
**Artefacts:** `lib/data/anki/{models,template,apkg,importer}.dart`, `lib/screens/{decks,anki_study}.dart`, `lib/data/database.dart`, `lib/main.dart`, `pubspec.yaml`, `test/anki_template_test.dart`, spec Amendments.
**Status:** ⚠️ provisional — code complete, `analyze` + unit tests green, no runtime evidence.

### 2026-11-29 18:25 — Anki import verified on a real SQLite engine; debug APK built
**What happened:** Replaced "no runtime evidence" with three test files that run the production import code on the desktop SQLite engine, and built a debug APK to prove the app compiles.
**Found / changed:**
- `test/apkg_import_test.dart` builds a real `.apkg` on disk (ZIP via `archive`, SQLite via `sqflite_common_ffi`) and asserts deck name `Core` from `Japanese::Core`, the rendered front/back, the extracted `a.mp3`, that `collection.anki21b` wins over the dummy `collection.anki2`, and both failure messages.
- `test/anki_database_test.dart` drives `replaceDeck` → `deckSummaries` → `dueAnkiCards` → `recordAnkiCard` → re-import → `deleteDeck`. First assertion written ("an int parameter does not match a TEXT key") was **wrong**: SQLite applies the column's TEXT affinity, so 7 matches '7'. Production still passes strings.
- `_deleteDeck`/`replaceDeck` now pass `id` as strings into the `anki_state` delete (was ints; no behaviour change on SQLite, but it is what the schema says).
- `flutter test` 16/16. `flutter build apk --debug` → `buildpp\outputslutter-apkpp-debug.apk`, 181.5 s, exit 0.
- Still unverified: the `file_picker` call, `path_provider` locations and every pixel — no device and no AVD exists here.
**Artefacts:** `test/{apkg_import_test,anki_database_test,anki_template_test}.dart`, `lib/data/database.dart`, spec Amendments §3, `pubspec.yaml` (dev: `sqflite_common_ffi`, `sqlite3`).
**Status:** ⚠️ provisional — logic proven on desktop SQLite, phone-only pieces untested.

### 2026-11-29 18:35 — 0.6.0 released; the real defect was version discipline
**What happened:** The owner reported the release page still showed the old build. He was right: `pubspec.yaml` had stayed at `0.5.0+5`, so every APK built after the Anki work carried versionName `0.5.0` / versionCode `5` — the same version as the October APK, and no release had been published since.
**Found / changed:**
- Root cause: three separate gaps, not one. (a) no version bump, so the artifact was indistinguishable from the shipped one — `aapt dump badging` on the old build would have shown `0.5.0`; (b) no release step encoded anywhere, so v0.5.0 was a one-off and later batches stopped at `build/`; (c) verification stopped at "build exit 0" and never looked at the releases page.
- Fixed: `version: 0.6.0+6`; `CHANGELOG.md` created with 0.6.0 and 0.5.0; `docs/release.md` checklist (bump → analyze/test → build → hash → tag → `gh release create` → verify asset state); tag `v0.6.0` at `cff1d16`; release published with `koe-0.6.0.apk`, 51,880,033 B, sha256 `40c068bd8ccab60f6cf6e88f2c6bcd9ae8acce5c3739d1e00e4fedb73a441da5`.
- Verified after publishing, not before: `aapt` shows `versionName='0.6.0' versionCode='6'`; `/releases/latest` is `v0.6.0`; downloaded asset hash equals the local hash; asset state `uploaded`.
- v0.5.0 left intact; both releases now list two distinct APKs.
**Artefacts:** `pubspec.yaml`, `CHANGELOG.md`, `docs/release.md`, `.gitignore`, GitHub release v0.6.0.
**Status:** ✅ confirmed


### 2026-11-29 19:01 — Full bug & UI audit, Anki rendering fix, and UI polish
**What happened:** Ran a full code and UI audit across all screens, database queries, and the Anki `.apkg` pipeline; fixed the Anki deck formatting/layout failures, resolved P0/P1/P2 bugs across the app, polished the shared UI shell and screens, and verified with `flutter analyze` + 28 unit, DB, and headless widget tests (Issue #1).
**Found / changed:**
- Anki rendering & `.apkg` import (`lib/data/anki/template.dart`, `lib/data/anki/apkg.dart`, `lib/data/anki/importer.dart`): `cleanAnkiHtml()` now sanitizes both fields and rendered templates (stripping `<style>`, `<script>`, `<!-- -->`, `<rp>`, `<rb>`, turning `<hr>` into `---`), preserves `[sound:]`/`[img:]` inside bracket filters, implements `kanji`/`kana`/chained filters/cloze masking/built-in fields, decodes schema 18 protobuf `templates.config`/`notetypes.config`/`MediaEntries` and zstd-compressed media blobs, orders `fields` by `ord`, supports cloze `ord >= 1`, skips blank fronts, and cleans up replaced/deleted deck media directories.
- Database v4 → v5 (`lib/data/database.dart`): Added `_cleanExistingAnkiCards` migration on upgrade, replaced `id IN (?,?,...)` with a subquery (fixing >999-card crashes), fixed due-before-unseen ordering across `dueKana`/`dueVocab`/`dueDrill`/`dueAnkiCards`, fixed UTC `dayIndex()` and completed-only `totalSessions()`, and added `totalAnkiProgress()`.
- UI shell & screens (`lib/ui/*`, `lib/theme.dart`, `lib/main.dart`, `lib/widgets.dart`, `lib/screens/*`): Fixed `AnkiStudyScreen` `Spacer()` crash inside `KoePage`'s `SingleChildScrollView` and added structured front/answer cards, `<hr>` divider, typographic hierarchy, lazy `AudioPlayer`, `onEnd`, and batch finish screen; added `SafeArea(bottom: true)` and `secondary` action slot to `KoePage` (fixing swallowed primary buttons in `RetellScreen` and `SpeakingDrillScreen`); fixed `SpeakingDrillScreen` tab-root pop crash; aligned `FuriganaText` to `PlaceholderAlignment.bottom`; framed `CardFace` with overflow-safe scrolling and double-tap guards; upgraded `DecksScreen`, `ReviewScreen`, `ProgressScreen`, and remaining drills; deleted unused `lib/screens/speak.dart`.
- Verified: `flutter analyze` → `No issues found!`; `flutter test` → 28/28 passed (unit, FFI SQLite, and headless widget tests at `390×844` and `360×640` @ `1.3×` text scale); `Scaffold(` appears only in `lib/main.dart` and `lib/ui/page.dart`. Still needs a real Android device for `file_picker`, audio playback, and visual inspection.
**Artefacts:** `lib/data/anki/{template,apkg,importer}.dart`, `lib/data/database.dart`, `lib/{main,theme,widgets}.dart`, `lib/ui/{page,card_face,furigana}.dart`, `lib/screens/{anki_study,decks,retell_screen,speaking_drill,review,progress,vocab_drill,kana_gate,grammar_drill,naturalness_drill}.dart`, `test/{anki_template_test,apkg_import_test,anki_database_test,ui_screens_test}.dart`, deleted `lib/screens/speak.dart`, GitHub Issue #1 (closed).
**Status:** ⚠️ provisional — analyzer + 28 automated tests green; visual/device check pending APK build & phone install.


### 2026-11-29 19:20 — 0.7.0 released
**What happened:** Bumped Koe to `0.7.0+7`, verified analyzer/tests and release APK build, tagged `v0.7.0`, and published the APK on GitHub Releases (and updated the user-level `impeccable` skill to `v4.12.0` — recorded in `~/.dsh/CHANGELOG.md`).
**Found / changed:**
- `flutter analyze` → `No issues found!`; `flutter test` → `28/28` passed; `flutter build apk --release` → `build/app/outputs/flutter-apk/app-release.apk` (`49.9MB` printed, `52,355,825` B exact).
- `aapt` dump badging on `koe-0.7.0.apk`: `versionCode='7' versionName='0.7.0'`, sha256 `a81f5789b6bcc9ff1037184cee507d9731169703bce5eb7337e44361de4ebcd9`.
- Commit `d1ab8b7`, tag `v0.7.0`, release `https://github.com/Iyern0/ultimate-larping-for-NihonGO-app/releases/tag/v0.7.0`, asset `koe-0.7.0.apk` (`52,355,825` B, sha256 matches local file, state `uploaded`).
- Still pending phone verification: installing `koe-0.7.0.apk` over `0.6.0`, opening an Anki deck, re-importing `.apkg` for modern zstd audio/images, and checking rendering by eye.
**Artefacts:** `pubspec.yaml`, `CHANGELOG.md`, `WORKLOG.md`, `koe-0.7.0.apk` (gitignored), GitHub release `v0.7.0`.
**Status:** ✅ confirmed — release live and asset verified; on-device visual check pending user install.

### 2026-12-10 23:45 — 0.8.0 full redesign & release
**What happened:** Executed the full `/grill-with-docs` redesign across the theme, navigation, FSRS-5 Anki study, 50-pattern Grammar Sentence Builder, Speak with furigana/Romaji, Kana Lab (KanjiVG draw + quiz), JLPT N5–N1 hybrid kanji tracker, and offline Common Core dictionary; verified all checks and published `v0.8.0` (Issue #2).
**Found / changed:**
- Domain docs: created `GLOSSARY.md` and `docs/adr/0001..0004` (`fsrs5-unified-card-state`, `hybrid-jlpt-kanji-tracking`, `offline-open-dictionary-pack`, `grammar-tiered-sentence-builder`).
- Offline dictionary & strokes (`tool/build_dict_db.py`, `tool/verify_dict_db.py`, `assets/koe_dict.db`, `lib/data/dictionary_db.dart`): compiled `9.79 MB` SQLite asset from `jmdict-simplified`, `kanjidic2`, `kradfile`, `Tatoeba` (`jmdict-examples-eng`), `kanji-jouyou.json`, and `KanjiVG` (`22,680` words, `2,387` N5–N1 kanji, `15,062` sentences, `92` kana stroke sets).
- FSRS-5 & DB v6 (`lib/services/fsrs.dart`, `lib/data/scheduler.dart`, `lib/data/database.dart`): unified `card_state` + append-only `revlog`, idempotent v5 → v6 migration preserving `due_at` verbatim, 1-level undo, `kanji_progress` (`manual` + `anki_easy` auto-mark), and `grammar_progress`.
- Teal Dark/Light UI & 5 tabs (`lib/theme.dart`, `lib/main.dart`, `lib/ui/{page,card_face,kana_draw_pad,word_detail_sheet}.dart`, `lib/screens/{today,speaking_drill,grammar_hub,grammar_builder,anki_study,decks,kana_lab,kanji_progress,dictionary_screen}.dart`): Deep Ocean Dark (`#0B1316`/`#14B8A6`) & Daylight Mist Light (`#F2F8F8`/`#0D9488`) toggle, `Today · Speak · Grammar · Decks · Kanji` tabs (`Review` and `VocabDrill` removed), Anki auto-play on reveal + `0.75×` + `Shadow` + FSRS-5 + kanji popup, 50 tiered spoken grammar patterns, and KanjiVG guided drawing pad + quiz.
- Verified: `python tool/verify_dict_db.py` → `PASS`; `C:\src\flutter\bin\flutter.bat analyze` → `No issues found!`; `C:\src\flutter\bin\flutter.bat test` → `38/38` passed (unit, FFI SQLite, dictionary asset, and headless widget tests at `390×844` and `360×640 @ 1.3×` in Dark & Light); `Scaffold(` only in `lib/main.dart` and `lib/ui/page.dart`.
- Release artifact: `pubspec.yaml` `0.8.0+8`, `koe-0.8.0.apk` (`58,413,247` B, `aapt` `versionCode='8'` `versionName='0.8.0'`, sha256 `aa94268f24f4a2ed429e68d52b9aacc2362d232ce1c4f4faf5fa6b019be4ffe1`). Still pending physical Android device check (no device or AVD in this environment).
**Artefacts:** `GLOSSARY.md`, `docs/adr/0001..0004`, `tool/{build_dict_db,verify_dict_db}.py`, `assets/koe_dict.db`, `lib/**`, `test/**`, `pubspec.yaml`, `CHANGELOG.md`, `WORKLOG.md`, `koe-0.8.0.apk` (gitignored), GitHub Issue #2, GitHub release `v0.8.0`.
**Status:** ✅ confirmed — automated checks, APK build, and release verified; on-device check pending user install.

### 2026-12-11 00:06 — Grammar revamp research + recommendation
**What happened:** Three background research passes (casual Japanese linguistics, speaking pedagogy, market scan of grammar products) synthesised into one proposal doc; no code changed.
**Found / changed:** Current section teaches 50 JLPT-ordered patterns in one silent pass and never reschedules them (`grammar_progress.completed_at`). Evidence says that builds declarative knowledge only: free production gains from explicit instruction are mixed, retrieval-on-production beats recognition (d ≈ 0.62–0.85), and 52% of natural utterances contain a contraction. CEJC particle frequency: ね 6426 > よ 5063 > か 2558 > よね 2343 > の 1930. Recommendation: unit becomes a *turn* with audio, a register toggle, FSRS scheduling via existing `card_state`, explanation only after failure; 6 functional units × 20 turns; old 50 patterns kept as reference.
**Artefacts:** `docs/research/grammar-revamp.md` (new), `WORKLOG.md`.
**Status:** ⚠️ provisional — proposal awaiting owner's choice (3 options, 4 decisions).

### 2026-12-11 00:35 — Grammar v2: turn trainer shipped
**What happened:** Replaced the 50-pattern, one-pass grammar builder with 120 audio-first conversation turns across six units, FSRS-scheduled and wired into the Grammar tab; content drafted by the assistant, awaiting the owner's review.
**Found / changed:**
- Content: `assets/grammar/turns.json` — 6 units × 20 turns (`react`, `ask`, `explain`, `soften`, `compress`, `connect`); each turn has a heard prompt (jp/romaji/en), three register replies (friend/colleague/stranger, jp/romaji + optional note), a contrast and a one-line note.
- Audio: `tool/gen_grammar_audio.ps1` (Windows SAPI `Microsoft Haruka Desktop`, rate -1; ffmpeg `libmp3lame 64k 44.1k mono`) → `assets/audio/grammar/`, **480 clips, 12 MB**, 0 missing against the JSON.
- Model: `lib/data/grammar_turns.dart` (`Audience`, `TurnReply`, `GrammarTurn`, `GrammarUnit`, `GrammarLibrary.parse/load`).
- DB: `AppDatabase.seedGrammarTurns(ids)` + `grammarTurnStates()` seed/read `card_state` rows for deck `grammar`; grading goes through `Scheduler.grade('grammar', id, grade)`.
- UI: `lib/screens/grammar_units.dart` (unit list, per-unit seen/total, `Review N due`) and `lib/screens/grammar_turn_practice.dart` (listener chips, play/again, English toggle, reveal plays the reply, 3-grade footer, note+contrast on a miss); Grammar tab in `lib/main.dart` now points at the units screen and the old builder sits behind "Classic pattern reference"; `pubspec.yaml` registers `assets/grammar/` and `assets/audio/grammar/`.
- Verification: `flutter analyze` → `No issues found!` (7.0 s); `flutter test` → **42/42** passed, including new `test/grammar_turns_test.dart` (6×20, unique ids, all registers, every audio file present, broken-JSON rejection). No device or AVD: on-device audio and layout still unverified.
- Fixed during the run: `Listener` collided with Flutter's `Listener` widget → renamed to `Audience`; `pushKoeScreen` takes a `KoePage`, so stateful screens push their own `MaterialPageRoute`.
**Artefacts:** `assets/grammar/turns.json`, `assets/audio/grammar/*.mp3` (480), `tool/gen_grammar_audio.ps1`, `lib/data/{grammar_turns,database}.dart`, `lib/screens/{grammar_units,grammar_turn_practice}.dart`, `lib/main.dart`, `pubspec.yaml`, `test/grammar_turns_test.dart`, `docs/superpowers/specs/2026-12-11-grammar-v2-design.md`, `docs/research/grammar-revamp.md`, `CHANGELOG.md`.
**Status:** ⚠️ provisional — analyzer, tests and content checks pass; content needs the owner's review and a device check before release.

### 2026-12-11 00:38 — 0.9.0 built and published
**What happened:** Committed the grammar revamp (`f106dcd`), bumped `0.9.0+9`, built and published GitHub release `v0.9.0` with the APK attached.
**Found / changed:** `flutter build apk --release` → `app-release.apk` 66.7 MB (12 MB is the new audio); `aapt` reports `versionName='0.9.0' versionCode='9'`; artifact `koe-0.9.0.apk`, 69,963,736 B, sha256 `412f75afce3b4267bc145b8c9d6091c66ba1d3aaaa22a0dfb300c0e42e480605`; release https://github.com/Iyern0/ultimate-larping-for-NihonGO-app/releases/tag/v0.9.0.
**Artefacts:** `koe-0.9.0.apk` (gitignored), GitHub release `v0.9.0`, `pubspec.yaml`, `CHANGELOG.md`, `WORKLOG.md`.
**Status:** ✅ confirmed — release live and asset uploaded; on-device check and content review still pending.


### 2026-12-11 01:20 — 0.9.1 hotfix: blank Grammar tab
**What happened:** 0.9.0 shipped the Grammar tab blank; root cause found, fixed, verified by widget tests and published as 0.9.1.
**Found / changed:**
- Symptom: the Grammar tab rendered empty on the owner's phone while the rest of the app worked.
- Cause: `GrammarUnitsScreen` put a `ListView` inside `KoePage`, which wraps its child in `SingleChildScrollView` when `scroll` is true — "Vertical viewport was given unbounded height", so the tab body failed to lay out.
- Fix: `scroll: false` plus a centered error state with the exception text and `Try again`; independently, the reply card's `YOU, TO A …` Row overflowed narrow screens by 42 px and now uses `Expanded`.
- Tests: new widget test in `test/ui_screens_test.dart` opens the tab at 360x640, drags to the sixth unit, and drives the practice screen through Reveal and `Nailed it`. Audio's per-player UUID event channels cannot be mocked, so the test drains those platform warnings with `tester.takeException()`. Temp-dir teardown now retries on Windows file locks.
- Verification: `flutter analyze` → `No issues found!`; `flutter test` → **44/44** passed.
- Release: `flutter build apk --release` → 66.8 MB; `aapt` reports `versionName='0.9.1' versionCode='10'`; sha256 `f350734f74344ae9092740dc3c0d7c96acd27fe4ef54909e484312c341099ec4`; commit `6553bb3`; release https://github.com/Iyern0/ultimate-larping-for-NihonGO-app/releases/tag/v0.9.1.
**Artefacts:** `lib/screens/grammar_units.dart`, `lib/screens/grammar_turn_practice.dart`, `test/ui_screens_test.dart`, `pubspec.yaml`, `CHANGELOG.md`, `koe-0.9.1.apk`, GitHub release `v0.9.1`.
**Status:** ✅ confirmed by tests and build — on-device check still needed.

### 2026-12-11 02:20 — Grammar 0.10.0: form-first lessons
**What happened:** After the 0.9.1 hotfix, added the "teach the form, then use it" layer the owner chose (option B): every unit opens with a lesson before its turns, and shipped it as 0.10.0.
**Found / changed:**
- Lesson shape: `THE FORM` (pattern), `WHY` (one paragraph), three annotated examples with audio, then five build items assembled from shuffled tiles; finishing the drill opens that unit's twenty turns. Unit rows read `seen / total turns · form first` and open the lesson; `Review N due` still goes straight to turns.
- Content: `assets/grammar/lessons.json` — 6 lessons; per unit `react` 来月日本に行くんだ / `ask` ここに座ってもいい？ / `explain` 寒いから家にいる / `soften` 遠いけど行く？ / `compress` 昼ごはん食べた？ / `connect` 安いしおいしいし.
- Audio: `tool/gen_grammar_lesson_audio.ps1` → **18 example clips**, total dir 498 mp3.
- Code: `lib/data/grammar_lessons.dart` (strict parse: unit/form/why required, 3 examples with audio, ≥1 build item with ≥2 unique tokens), `lib/screens/grammar_lesson.dart`, `grammar_units.dart` loads lessons and routes unit taps through them.
- Tests: `test/grammar_lessons_test.dart` (6 tests: unit coverage, 3+5 shape, audio exists, unique tokens, two malformed JSON rejections) plus a widget test driving tiles → Check → item 2. Full suite **51/51**, analyze clean.
- Suite hang found and removed: the lesson widget test loaded real assets via `runAsync` after the practice test and deadlocked the suite; rewritten asset-free (parsing is covered by the content tests).
- Release: `0.10.0+11`, APK 67.3 MB, sha256 `0e007fed6b510c2a69a24562c3ccdceefbaca520786d66e05d16be19ce7ea0a3`, commit `f33c6c4`, release https://github.com/Iyern0/ultimate-larping-for-NihonGO-app/releases/tag/v0.10.0; APK zip verified to contain `lessons.json` + 18 lesson clips.
**Artefacts:** `assets/grammar/lessons.json`, `assets/audio/grammar/lesson-*.mp3`, `lib/data/grammar_lessons.dart`, `lib/screens/grammar_lesson.dart`, `lib/screens/grammar_units.dart`, `tool/gen_grammar_lesson_audio.ps1`, `test/grammar_lessons_test.dart`, `test/ui_screens_test.dart`, `pubspec.yaml`, `CHANGELOG.md`, `koe-0.10.0.apk`.
**Status:** ✅ confirmed by tests, analyze and build — on-device check still needed, and the Japanese content is the assistant's draft awaiting the owner's review.

### 2026-12-11 03:20 — Grammar UX teardown of 12 competitor products
**What happened:** Researched how 12 Japanese-learning products loop grammar (Bunpro, Renshuu, Migaku, Satori Reader, LingoDeer, Japanese From Zero, Tae Kim, Cure Dolly, Refold/AJATT, Anki cloze, NativShark, MaruMori + AI talk apps) and turned it into six design recommendations for the grammar section.
**Found / changed:**
- Every praised loop ends in the learner producing a whole sentence; no isolated-drill product has evidence it changes spontaneous speech. Norris & Ortega: effect sizes 1.46 / 1.20 on constrained measures but less than half on free constructed response (only 8 of 49 studies measured it); Ellis: 6 of 11 free-oral studies significant.
- Scripted dialogues fail for a measurable reason (Jones & Ono 2001): they are info-exchange Q–A pairs, overload each turn, and lack aizuchi, contractions, repair, postposing, final particles and fillers — a direct hit on Koe's 20 scripted turns.
- Oral corrective feedback has its largest effects on oral production tasks (2026 meta-analysis, 55 studies, N = 3,352); n-gram proportion correlates negatively with mid-clause pauses (Tavakoli & Uchihara 2019).
- Tooling: SearXNG was rate-limited and built-in `web_search` returned HTTP 402 (DeepSeek balance); Exa semantic search carried the whole run.
**Artefacts:** `docs/research/grammar-product-teardown.md` (per-product table, rules/sentences/dialogue synthesis, 6 recommendations, 29 sources).
**Status:** ⚠️ provisional — desk research, no user testing; recommendations are hypotheses for the grammar v2 spec.

### 2026-12-11 20:30 — Vocabulary and grammar libraries shipped (0.12.0)
**What happened:** Built the browsing libraries the owner asked for: 7,811 JLPT words and 526 grammar patterns with construction examples, plus a Words tab and a Pattern library.
**Found / changed:** Data from OpenJLPT (CC) + Tatoeba (232,844 jp/en pairs). `tool/build_library.py` -> `assets/library/patterns.json` (526 patterns, 2,959 examples, avg 5.6) and `words.json` (7,811 words, 13,718 examples, 3.75 MB). New `Library.load()`, `WordsScreen` (level chips, search, word sheet, FSRS study queue), `GrammarPatternScreen` (formation steps + constructions), `AppDatabase.recordWord/seenWordIds/wordsDue`, Words tab at index 3. `flutter analyze` clean; full suite 53/53 (added library parse test). Raw data is gitignored; asset JSON committed.
**Artefacts:** lib/data/library.dart, lib/screens/words.dart, lib/screens/grammar_library.dart, lib/data/database.dart, lib/main.dart, lib/screens/grammar_units.dart, tool/build_library.py, assets/library/*.json, test/library_test.dart, pubspec.yaml 0.12.0+12.
**Status:** ✅ confirmed (APK 72,820,074 B, versionCode 12, sha256 ce7ca32b…, assets/library packaged; release v0.12.0 published)

### 2026-12-11 03:52 — 0.11.0: grammar rebuilt as six stance lessons
**What happened:** Replaced the grammar list with six stance lessons (React, Ask, Explain, Soften, Compress, Connect), each a 6-stage walk — model line, pick the register, contract it into the spoken form, answer a friend, shadow the chunks — then into the 20 turns.
**Found / changed:** 24 fresh Haruka clips + 480 drill clips (504 audio files), lessons.json with scene/stance/registers/contracts/replies. The widget test caught four real bugs: `onSecondary: _secondaryAction` passed the tear-off instead of calling it; reveal left Next unavailable; reply/checkbox taps were off-screen; the done stage had no CTA. 52 tests green, analyze clean, APK 0.11.0 (71,011,369 B, sha256 0d804522…) published.
**Artefacts:** lib/screens/grammar_lesson.dart, lib/data/grammar_lessons.dart, assets/grammar/lessons.json, tool/gen_stance_audio.ps1, test/grammar_lessons_test.dart, test/ui_screens_test.dart.
**Status:** ✅ release verified by aapt + asset inspection · ⚠️ on-device visuals unverified (no emulator).

### 2026-12-18 21:49 — Handoff written (0.12.0 vocab + grammar libraries)
**What happened:** Wrote the session handoff for the next agent before pausing.
**Found / changed:** No code changes; repo clean at `9ce1717`, v0.12.0 live, 53/53 tests. Handoff captures env/tooling quirks (invoke `flutter` via `bash /c/src/flutter/bin/flutter`, redirect output), the 0.12.0 file map, and the owner's still-open request for thousands of generated grammar lessons.
**Artefacts:** `.scratch/handoff/20261218-214940-132-koe-0.12-libraries.md`
**Status:** ✅ confirmed (file written; workspace clean)

### 2026-12-19 14:16 — 0.13.0: Easy Kanji Picker, Pitch Accent, Heatmap, i+1 Browser & Speaking Vocab
**What happened:** Closed Issue `#3` by replacing blind multi-kanji Easy grading with an explicit per-kanji picker and shipping Anki plugins (P1–P5) plus speaking-first vocabulary upgrades (V1–V5), bumped to `0.13.0+13` (strictly above prior `0.12.0+12` at `9ce1717`).
**Found / changed:** Rebuilt `assets/koe_dict.db` (`17.42 MB`, `22,680` words, `17,448` pitched, `108,021` Kanjium pitch accents); added selective `Easy` kanji bottom sheet, `PitchAccentBadge` + `DictionaryDb.lookupPitch`, `5s`/`7s` Speed Focus mode, 12-week `ReviewHeatmapCard`, toggleable `i+1` smart card ordering, `DeckBrowserScreen`, `Listen`/`Speak` study modes, Tatoeba `SPOKEN CHUNKS`, 1-tap `+ Save to My Deck`, and 3-word `MINI-STORY CHALLENGE`. Verification: `python tool/verify_dict_db.py` (`PASS`), `Scaffold(` check (`main.dart:78`, `page.dart:113` only), `flutter analyze` (`No issues found!`), `flutter test` (`57/57` passed), `koe-0.13.0.apk` (`76,697,674` B, SHA-256 `8CFC1B20E129044E85B651D6EC0FC4DFF0FEB9BAC6476C2695BE9DC2EC76678D`, `aapt dump badging`: `package: name='dev.kiifu.koe' versionCode='13' versionName='0.13.0'`, `sdkVersion:'24'`, `targetSdkVersion:'36'`).
**Artefacts:** `pubspec.yaml`, `CHANGELOG.md`, `GLOSSARY.md`, `docs/adr/0002-hybrid-jlpt-kanji-tracking.md`, `assets/koe_dict.db`, `tool/build_dict_db.py`, `tool/verify_dict_db.py`, `lib/data/database.dart`, `lib/data/dictionary_db.dart`, `lib/data/scheduler.dart`, `lib/ui/pitch_accent.dart`, `lib/ui/review_heatmap.dart`, `lib/ui/word_detail_sheet.dart`, `lib/screens/anki_study.dart`, `lib/screens/deck_browser.dart`, `lib/screens/decks.dart`, `lib/screens/dictionary_screen.dart`, `lib/screens/grammar_builder.dart`, `lib/screens/today.dart`, `test/anki_database_test.dart`, `test/dictionary_test.dart`, `test/pitch_accent_test.dart`, `test/scheduler_test.dart`, `test/ui_screens_test.dart`.
**Status:** ✅ release verified by analyze + 57 tests + aapt + asset inspection · ⚠️ on-device visuals/audio unverified (no Android device/emulator).

### 2026-12-19 14:46 — 0.14.0: Koe Studio UI Overhaul
**What happened:** Closed Issue `#4` by elevating Koe from a flat wireframe stack into a warm, tactile Japanese speaking studio while keeping 100% of offline features, dark/light modes, and invariants intact (`0.14.0+14`).
**Found / changed:** Bundled self-hosted `Fraunces` (600/700) and `PlusJakartaSans` (400/500/600/700) in `assets/fonts/`; refined Deep Ocean Dark / Washi Mist Light with `vermilion` and `gold` counterpoint accents plus soft directional elevation (`koeElevatedSurface`, `koeHeroSurface`); built `lib/ui/koe_craft.dart` (`KoeAmbientBackdrop`, `KoeHankoStamp`, idle-safe `KoeVoiceWave`, `KoeRetellDial`, `KoeProgressBar`, `KoePressable`, `KoeStackedCard`); replaced stock `NavigationBar` with custom compact pill `_KoeBottomBar` + fade `AnimatedSwitcher`; upgraded `KoePage`, fixed `TodayScreen` quick-tab indices (`4` Decks, `5` Kanji), elevated `SpeakingDrillScreen`, `GrammarUnitsScreen`, `GrammarLessonScreen`, `WordsScreen`, `DecksScreen`, `AnkiStudyScreen`, `CardFace`, `ReviewHeatmapCard`, and rebuilt `KanjiProgressScreen` with a compact horizontal N5–N1 ribbon above the fold; added in-memory caching for `loadGrammarLessons()` and `Library.load()`. Verification: `Scaffold(` check (`main.dart:80`, `page.dart:147` only), `flutter analyze` (`No issues found!`), `flutter test` (`58/58` passed with zero `360x640 @ 1.3x` Dark/Light overflows across all screens & `HomeShell`), `koe-0.14.0.apk` (`77,103,099` B, SHA-256 `DE816C17CCEE59C2486E93D26B412EF097759748B2D43067427AB9179ACDF12E`, `aapt dump badging`: `package: name='dev.kiifu.koe' versionCode='14' versionName='0.14.0'`, `sdkVersion:'24'`, `targetSdkVersion:'36'`).
**Artefacts:** `pubspec.yaml`, `CHANGELOG.md`, `WORKLOG.md`, `assets/fonts/*`, `lib/ui/tokens.dart`, `lib/theme.dart`, `lib/ui/koe_craft.dart`, `lib/ui/page.dart`, `lib/main.dart`, `lib/screens/today.dart`, `lib/ui/review_heatmap.dart`, `lib/screens/speaking_drill.dart`, `lib/screens/grammar_units.dart`, `lib/screens/grammar_lesson.dart`, `lib/screens/words.dart`, `lib/screens/decks.dart`, `lib/ui/card_face.dart`, `lib/screens/anki_study.dart`, `lib/screens/kanji_progress.dart`, `lib/data/grammar_lessons.dart`, `lib/data/library.dart`, `test/ui_screens_test.dart`.
**Status:** ✅ release verified by analyze + 58 tests + aapt + asset inspection · ⚠️ on-device visuals/audio unverified (no Android device/emulator).

### 2026-12-19 15:05 — Windows desktop runner enabled (412×892 phone preview + SQLite FFI)
**What happened:** Added the `windows/` desktop target so Koe can be tested and hot-reloaded natively on Windows without the Android SDK or emulator.
**Found / changed:** Generated `windows/`, deleted unwanted starter `test/widget_test.dart`, configured default `412 × 892` window (`TITLE=Koe`) in `windows/runner/main.cpp`, promoted `sqflite_common_ffi` (`2.4.8`) and `sqlite3` (`3.9.3`) to `dependencies` in `pubspec.yaml`, initialized `sqfliteFfiInit()` + `databaseFactory = databaseFactoryFfi` on desktop in `lib/main.dart`. Resolved legacy `nuget.exe` `UnauthorizedAccessException` on `%LOCALAPPDATA%\NuGet\Migrations` by wiring a repo-local NuGet fetcher (`windows/tool/nuget_fetch.cmd` + `windows/tool/nuget_fetch.ps1`) via CMake's `NUGET` variable in `windows/CMakeLists.txt`. Verification: `flutter analyze` (`No issues found!`), `flutter test` (`58/58` passed), `flutter build windows --release` built `build\windows\x64\runner\Release\koe.exe` (`91,648` B in `221.0s`), live launch stayed running (`PID=18820`, `ALIVE=True`, `TITLE=Koe`).
**Artefacts:** `windows/`, `pubspec.yaml`, `pubspec.lock`, `analysis_options.yaml`, `.metadata`, `lib/main.dart`.
**Status:** ✅ confirmed (Windows release built & verified running live) · ⚠️ Android device visuals still depend on on-device install.

### 2026-12-19 15:38 — 0.15.0: Crash/Hang Audit, Soft Calm 4-Tab UI & Chat/Interleaved Grammar
**What happened:** Closed Issue `#5` after auditing and fixing 6 crash/hang vectors (including Windows Event Log `Application Hang` on `koe.exe` `0.14.0.14`), softening the UI into **Soft Calm Daylight / Midnight Mist** with 4 bottom tabs (`Home · Grammar · Vocab · Progress`), and rebuilding Grammar around SLA research (`docs/research/grammar-pedagogy.md`), bumping to `0.15.0+15`.
**Found / changed:** (1) Fixed `Expanded`-in-`SingleChildScrollView` crash + chip overflow on `GrammarLibraryScreen`; (2) replaced synchronous N1 `1,401`-kanji `shrinkWrap` `GridView` with lazy `CustomScrollView` + `SliverGrid` in `KanjiProgressScreen`; (3) offloaded `835 KB` `patterns.json` + `3.84 MB` `words.json` `jsonDecode` to `Isolate.run` in `lib/data/library.dart`; (4) added `_opening` mutex locks + atomic `.tmp` dict DB copy (`assets/koe_dict.db`) + guarded desktop `getApplicationSupportDirectory()` with `getDatabasesPath()` fallback in `AppDatabase` and `DictionaryDatabase`; (5) removed `PlayerMode.lowLatency`, guarded `stop()`/`dispose()` cleanup, and moved `hasPermission()` lazily to `_startRec()` in `SpeakingDrillScreen`; (6) hardened `WordsScreen`, `KanaLabScreen`, and `GrammarBuilderScreen` edge cases. Bundled static `Nunito` display fonts (`assets/fonts/Nunito-*.ttf`), softened `tokens.dart` / `theme.dart` / `koe_craft.dart` (`22px` corners, borderless `koeElevatedSurface`, `KoeSoftTabs`), added `VocabHubScreen` & `ProgressHubScreen`, and redesigned `GrammarUnitsScreen` (top Featured `Mixed Conversation` 12-turn interleaved session per Suzuki & Sunada 2020), `GrammarLessonScreen` (2-sided chat bubbles, 1-tap contraction chips, `Material`-backed checklists), `GrammarTurnPractice` (stance contrast cards + pill switcher), and `GrammarHubScreen`. Verification: `Scaffold(` grep (`main.dart:83`, `page.dart:151` only), `flutter analyze` (`No issues found!`), `flutter test` (`58/58` passed with zero `360x640 @ 1.3x` Dark/Light overflows), Windows `flutter build windows --release` -> `build\windows\x64\runner\Release\koe.exe` (`91,648` B, live `PID=24500`, `EXITED=False`, `RESPONDING=True`, `TITLE=Koe`), cleared stale Gradle cache `build\record_android` -> `flutter build apk --release` -> `koe-0.15.0.apk` (`82,656,384` B, SHA-256 `D320A2D18F41CB7124F0CB15163A52BEDA7B81244F51737336B63A365525ABF7`, `aapt dump badging`: `package: name='dev.kiifu.koe' versionCode='15' versionName='0.15.0'`, `sdkVersion:'24'`, `targetSdkVersion:'36'`).
**Artefacts:** `pubspec.yaml`, `CHANGELOG.md`, `WORKLOG.md`, `assets/fonts/Nunito-*.ttf`, `lib/main.dart`, `lib/theme.dart`, `lib/ui/tokens.dart`, `lib/ui/koe_craft.dart`, `lib/ui/page.dart`, `lib/data/database.dart`, `lib/data/dictionary_db.dart`, `lib/data/library.dart`, `lib/screens/vocab_hub.dart`, `lib/screens/progress_hub.dart`, `lib/screens/today.dart`, `lib/screens/decks.dart`, `lib/screens/words.dart`, `lib/screens/kanji_progress.dart`, `lib/screens/kana_lab.dart`, `lib/screens/anki_study.dart`, `lib/screens/speaking_drill.dart`, `lib/screens/grammar_units.dart`, `lib/screens/grammar_lesson.dart`, `lib/screens/grammar_turn_practice.dart`, `lib/screens/grammar_library.dart`, `lib/screens/grammar_builder.dart`, `lib/screens/grammar_hub.dart`, `test/ui_screens_test.dart`.
**Status:** ✅ release verified by analyze + 58 tests + live Windows `koe.exe` + APK `aapt` · ⚠️ Android device visuals/audio unverified (no Android device/emulator attached).

### 2026-12-19 16:01 — 0.15.1: Fix Grammar End/Back exit and add top-left Back button
**What happened:** Fixed the bug where `End` and system Back could not exit `GrammarTurnPractice` or `GrammarLessonScreen`, and added a visible top-left Back arrow button to `KoePage`, bumping to `0.15.1+16`.
**Found / changed:** Both `GrammarTurnPractice` and `GrammarLessonScreen` called `Navigator.maybePop()` inside `onEnd` (and on final turn), which re-triggered `KoePage`'s `PopScope(canPop: false)` and blocked popping; replaced with `Navigator.pop()`, removed `_back()` in `GrammarLessonScreen`, and added a leading `IconButton(tooltip: 'Back', icon: Icons.arrow_back_rounded)` beside `End` in `KoePage` when `onEnd != null`. Added `GrammarLessonScreen and GrammarTurnPractice exit via End, Back button, and system maybePop` in `test/ui_screens_test.dart`. Verification: `Scaffold(` check (`main.dart:83`, `page.dart:151` only), `flutter analyze` (`No issues found!`), `flutter test` (`59/59` passed), `flutter build windows --release` (`91,648` B, live launch `PID=34940`, `EXITED=False`, `RESPONDING=True`, `TITLE=Koe`), `flutter build apk --release` (`82,656,428` B, SHA-256 `73EABEE25DF0430153AD7689BC68CA1B8BFA7E3E7161D8C826E6F263D9541E81`, `aapt dump badging`: `package: name='dev.kiifu.koe' versionCode='16' versionName='0.15.1'`, `sdkVersion:'24'`, `targetSdkVersion:'36'`).
**Artefacts:** `pubspec.yaml`, `CHANGELOG.md`, `WORKLOG.md`, `lib/ui/page.dart`, `lib/screens/grammar_lesson.dart`, `lib/screens/grammar_turn_practice.dart`, `test/ui_screens_test.dart`.
**Status:** ✅ release verified by analyze + 59 tests + live Windows `koe.exe` + APK `aapt` · ⚠️ Android hardware Back gesture untested on a physical device.
