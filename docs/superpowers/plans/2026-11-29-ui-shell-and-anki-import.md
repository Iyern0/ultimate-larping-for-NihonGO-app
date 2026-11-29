# Batch 1 + 2 in one go — plan

**Specs:** `docs/superpowers/specs/2026-11-29-ui-overhaul-design.md`, `docs/superpowers/specs/2026-11-29-anki-import-design.md`
**Decision (m00440):** build both in one batch — UI shell first (everything else hangs off it), then the importer, then the Decks tab.
**Rule for every slice:** `flutter analyze` must be clean before the next slice starts; a slice that cannot be verified is not done.

| # | Slice | Files | Verify |
|---|---|---|---|
| 1 | Design tokens + shared page shell | `lib/ui/tokens.dart`, `lib/ui/page.dart` | `analyze` |
| 2 | Shell owns the chrome: 10 screens become bodies | `lib/main.dart`, `lib/screens/*.dart` | `analyze` + `grep -c "Scaffold("` |
| 3 | One card face for every drill | `lib/ui/card_face.dart`, 5 drill screens | `analyze` |
| 4 | Anki core: protobuf walker, ZIP/collection reader, template renderer | `lib/anki/{protobuf,apkg,template}.dart`, `tool/inspect_apkg.dart` | real `.apkg` parsed by CLI |
| 5 | Schema v4 + importer + media extraction (isolate) | `lib/data/database.dart`, `lib/anki/importer.dart` | fixture test |
| 6 | Decks tab + import UI + deck study session | `lib/screens/decks.dart`, `lib/main.dart` | `analyze` |
| 7 | Ship check | — | `flutter build apk --debug`, owner installs on phone |

**Ordering reason.** Slices 1-3 must land before any new screen exists, otherwise the Decks tab would be the one screen without the shell. Slices 4-5 are pure Dart with no UI, so they are the cheapest to test on this machine. Slice 6 is the only step that cannot be verified without the phone.

**Not verifiable here:** there is no device and no AVD on this machine. Visual result of slices 2, 3 and 6 stays unproven until the owner installs the APK — say so rather than claiming a look.

## Status (2026-11-29)

| # | Slice | State |
|---|---|---|
| 1 | tokens + `KoePage` | ✅ `a915eca` |
| 2 | shell owns the chrome, 10 screens | ✅ `Scaffold(` only in `lib/main.dart`, `lib/ui/page.dart` |
| 3 | `CardFace` everywhere | ✅ every drill renders through it |
| 4 | Anki core | ✅ but under `lib/data/anki/` (`models`, `template`, `apkg`); `tool/inspect_apkg.dart` was replaced by tests |
| 5 | schema v4 + importer | ✅ inline, not on an isolate (spec Amendments §2) |
| 6 | Decks tab + study session | ✅ `acf7f36` |
| 7 | ship check | 🟡 `flutter analyze` clean, `flutter test` 16/16, `flutter build apk --debug` exit 0; **phone install still pending** |
