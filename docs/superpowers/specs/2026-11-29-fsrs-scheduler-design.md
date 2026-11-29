# FSRS Scheduler — Design

- **Date:** 2026-11-29
- **Batch:** A of 3 (scheduler). Batch B = Anki `.apkg` import, batch C = UI/UX pass.
- **Status:** approved in conversation, awaiting implementation plan
- **Touches:** `lib/data/database.dart`, `lib/services/fsrs.dart` (new), `lib/data/scheduler.dart` (new), review screens, `lib/screens/progress.dart`

## 1. Problem

The current scheduler is a fixed ladder applied identically to every card of every drill.

Evidence, all from the shipped code:

| # | Finding | Location |
|---|---|---|
| 1 | `const ladderDays = [1, 3, 7, 14, 30]`; `interval = correct ? ladderDays[step] : 0`. No ease factor, so a mature card caps at **30 days** where Anki reaches ~250. | `lib/data/database.dart:209-212` |
| 2 | Any miss sets `nextStreak = 0`, so a hard card re-walks 1 → 3 → 7 forever. | `lib/data/database.dart:210-212` |
| 3 | `lapses` is written but **never read** — no leech rule, stuck cards recur forever. | `lib/data/database.dart:218`; schema `:47`, `:90`, `:109` |
| 4 | No review log, so retention %, cards/minute, and "did this change help?" are all uncomputable. | — (table absent) |
| 5 | One shared scheduler `_recordCard` serves kana, vocab, naturalness and grammar. | `lib/data/database.dart:192-229` |
| 6 | Binary `correct` grading cannot express "barely remembered", the exact case that decides whether an interval grows or holds. | review screens |

The consequence is measurable but currently unmeasured: efficient cards are drilled far past the point of usefulness, hard cards are drilled from scratch forever, and there is no instrument to tell which is happening.

## 2. Decisions

| # | Decision | Rationale |
|---|---|---|
| Q1 | Schedule quality first — fewer reviews at equal retention — before Anki import and UI polish | It is the only change that reduces daily cost without removing material |
| Q2 | Four grades: Again / Hard / Good / Easy | Binary and ternary both discard the "barely" signal that drives interval growth |
| Q3 | Due queue first, then a hard minute cap; no rollover debt | Preserves the day-1 quit defence after a break |
| Q4 | FSRS-5 with published default weights, no optimizer in v1 | Only FSRS exposes a retention target, which is what turns "efficient" into a dialable number; SM-2 has no forgetting model |
| — | One `card_state` table keyed `(deck, card_id)` instead of five near-identical tables | Batch B's Anki import needs exactly this generic shape; doing it now avoids migrating twice |
| — | Migration never reschedules: `due_at` preserved byte-for-byte | An upgrade must not cause a surprise 200-card day |

## 3. Non-goals

- Anki `.apkg` import, deck browser, collection browser.
- Visual restyle, new typography, new motion.
- Audio, speech scoring, or `lib/services/mora.dart`.
- FSRS weight optimization from `revlog` (deferred until ≥400 reviews exist).
- Syncing or accounts — the app stays offline and local.

## 4. Data model (db v3 → v4)

### 4.1 New tables

```sql
CREATE TABLE card_state (
  deck           TEXT    NOT NULL,   -- 'kana' | 'vocab' | 'naturalness' | 'grammar' | 'anki:<id>'
  card_id        TEXT    NOT NULL,
  state          INTEGER NOT NULL DEFAULT 0,  -- 0 new, 1 learning, 2 review, 3 relearning
  due_at         INTEGER,                     -- epoch ms; NULL for never-scheduled new cards
  stability      REAL    NOT NULL DEFAULT 0,  -- days until R = 0.9
  difficulty     REAL    NOT NULL DEFAULT 0,  -- 1..10
  reps           INTEGER NOT NULL DEFAULT 0,
  lapses         INTEGER NOT NULL DEFAULT 0,
  learning_step  INTEGER NOT NULL DEFAULT 0,  -- index into the learning steps table
  last_review_at INTEGER,
  suspended      INTEGER NOT NULL DEFAULT 0,  -- 1 = leech, excluded from queue
  PRIMARY KEY (deck, card_id)
);

CREATE INDEX idx_card_state_due ON card_state (deck, suspended, due_at);

CREATE TABLE revlog (
  id                INTEGER PRIMARY KEY AUTOINCREMENT,
  deck              TEXT    NOT NULL,
  card_id           TEXT    NOT NULL,
  grade             INTEGER NOT NULL,      -- 1 Again, 2 Hard, 3 Good, 4 Easy
  reviewed_at       INTEGER NOT NULL,
  elapsed_days      REAL    NOT NULL,
  scheduled_days    REAL    NOT NULL,      -- interval the answer produced
  state_before      INTEGER NOT NULL,
  stability_before  REAL,
  stability_after   REAL,
  difficulty_before REAL,
  difficulty_after  REAL
);

CREATE INDEX idx_revlog_card ON revlog (deck, card_id, reviewed_at);
CREATE INDEX idx_revlog_time ON revlog (reviewed_at);
```

`revlog` is append-only. Nothing ever updates or deletes a row — it is the evidence base, and the undo path reads it rather than mutating it.

### 4.2 Settings keys

All four are `settings` rows with these defaults; none are hardcoded constants:

| Key | Default | Meaning |
|---|---|---|
| `fsrs_retention_target` | `0.90` | Interval solving target |
| `fsrs_new_per_day` | `10` | New cards admitted per deck per day |
| `session_minutes_cap` | `20` | Hard stop for one review session |
| `fsrs_leech_threshold` | `8` | Lapses at which a card is suspended |

### 4.3 Migration steps (v3 → v4)

1. `CREATE TABLE card_state`, `revlog`, indexes.
2. For each legacy table (`kana_state`, `vocab_state`, `naturalness_state`, `grammar_state`) and each row:
   - `deck` = literal (`'kana'`, `'vocab'`, `'naturalness'`, `'grammar'`), `card_id` = `id`.
   - `due_at` = legacy `due_at`, copied verbatim.
   - `lapses` = legacy `lapses`, `reps` = legacy `seen`, `last_review_at` = legacy `last_seen_at`.
   - `state` = `2` (review) when legacy `seen > 0`, else `0` (new).
   - `stability` = seed table `[1, 3, 7, 14, 30][min(streak, 4)]` (approximation of the ladder position; only used until the card's next answer, which recomputes stability from `revlog`-free FSRS state).
   - `difficulty` = `5.0` (neutral start; FSRS re-derives it from the first graded answer).
3. Keep the four legacy tables **read-only for one release**. They are dropped in v0.7 after the new build is verified on device. The upgrade itself deletes nothing.
4. `PRAGMA user_version = 4`.

Upgrade is idempotent: re-running on an already-migrated db is a no-op guarded by `user_version`.

## 5. Scheduler

`lib/services/fsrs.dart` is pure Dart — no Flutter, no `sqflite`, no `DateTime.now()` inside the math (time is passed in). That makes every function unit-testable off-device.

### 5.1 State variables

- `S` — stability, days until recall probability reaches 0.9.
- `D` — difficulty, clamped to `[1, 10]`.
- `R(t)` — retrievability at `t` days after the last review.

### 5.2 Forgetting curve and interval

```
R(t, S) = (1 + FACTOR * t / S) ^ DECAY
FACTOR  = 19/81
DECAY   = -0.5

interval(S, r) = (S / FACTOR) * (r ^ (1/DECAY) - 1)
               = (81/19) * S * (r^-2 - 1)
```

`interval(S, 0.9) = S` exactly. Target `0.85` yields ~`1.64 × S`, i.e. ~**39% fewer reviews** for a few percent more misses.

### 5.3 Weights (FSRS-5 defaults, `w[0..18]`)

```
w = [0.40255, 1.18385, 3.17300, 15.69105, 7.19490, 0.53450, 1.46040, 0.00460,
     1.54575, 0.11920, 1.01925, 1.93950, 0.11000, 0.29605, 2.26980, 0.23150,
     2.98980, 0.51655, 0.66210]
```

Implementation note: the `w17`/`w18` slots (short-term stability, FSRS-5.5+) are carried but unused in v1 — first review of a new card uses `S0(G)` only. The array is a `const` in one place so a future optimizer can replace it wholesale.

### 5.4 Initial values (new card, first-graded answer)

```
S0(G) = w[G-1]                                    // G in 1..4
D0(G) = clamp(w4 - exp(w5 * (G - 1)) + 1, 1, 10)
```

Produces, at defaults: Again `0.40 d`, Hard `1.18 d`, Good `3.17 d`, Easy `15.69 d`.

### 5.5 Updates on a graded review

Let `t` = days since last review, `R = R(t, S)`.

```
// difficulty (all grades)
D' = D - w6 * (G - 3)
D'' = w7 * D0(4) + (1 - w7) * D'                  // mean reversion toward "Easy" baseline
D_next = clamp(D'', 1, 10)

// success (G in {2,3,4})
S_grow = exp(w8) * (11 - D) * S^(-w9) * (exp(w10 * (1 - R)) - 1)
penalty = (G == 2) ? w15 : 1                      // hard penalty
bonus   = (G == 4) ? w16 : 1                      // easy bonus
S_next  = S * (1 + S_grow * penalty * bonus)

// lapse (G == 1)
S_next = w11 * D^(-w12) * ((S + 1)^w13 - 1) * exp(w14 * (1 - R))
S_next = min(S_next, S)                           // a lapse can never increase stability
```

Next due = `now + interval(S_next, target)`, then fuzz, then clamps.

### 5.6 Clamps and fuzz

- Minimum review interval **1 day**; maximum **1825 days** (5 years) — protects the UI from absurd `Easy` outputs on long-matured cards.
- Fuzz: ±5% of the interval, minimum ±1 day, applied after clamps. Prevents same-day cohorts from colliding forever.
- Learning steps are exempt from fuzz.

### 5.7 Learning steps (new and relearning cards)

| Grade | Next appearance |
|---|---|
| Again | 1 min (re-enter current session queue) |
| Hard | 6 min |
| Good | 10 min, then graduate to review state |
| Easy | graduate immediately, interval from `S0(4)` |

State machine: `new → learning → review`; `review --(Again)--> relearning`; `relearning --(Good/Easy)--> review`.

### 5.8 Leech

On `G == 1`, `lapses += 1`. When `lapses >= fsrs_leech_threshold`, set `suspended = 1`. Suspended cards leave the normal queue and appear on the retention screen's **Stuck cards** panel. Unsuspending is a manual act ("relearn from scratch": state → new, S/D reset, `reps` kept, `lapses` kept so the history stays honest).

## 6. Session behaviour

`lib/data/scheduler.dart` builds the queue; `_recordCard` in `lib/data/database.dart:192-229` is deleted and all four drills call the scheduler instead.

1. **Queue** = `state IN (2,3) AND due_at <= now AND suspended = 0`, ordered `due_at ASC`, plus new cards (`state = 0`) up to `fsrs_new_per_day` per deck per day, ordered by `card_id` for stability.
2. **Interleave:** learning-step cards (`due` within the session) re-enter the same session queue at their `due_at`, ahead of review cards when their minute arrives.
3. **Minute cap:** session stops at `session_minutes_cap`. Remaining due cards stay due — the count surfaces on Today as "12 due", not as a debt spike.
4. **Undo:** the scheduler holds the single last graded action in memory (it does not query `revlog` by session id — no such column exists). Undo restores `stability`, `difficulty`, `state`, `due_at`, `learning_step`, `reps`, `lapses`, `suspended` from that in-memory `*_before` snapshot, then deletes the `revlog` row it wrote. One level deep, current session only, cleared on screen dispose.
5. **No new-card catch-up:** if you skip three days, new cards do not accumulate. Only reviews do.

## 7. UI

### 7.1 Review screen (the only screen whose behaviour changes)

- Front face: unchanged — prompt, audio, existing reveal gesture.
- Reveal face: four buttons in one row — `Again · Hard · Good · Easy` — each labelled with the interval it would produce (`<10m` · `16d` · `34d` · `250d`). The label is computed by calling the scheduler in preview mode (no db write).
- Colour **and** text, never colour alone. Again red, Hard amber, Good green, Easy blue, from existing `lib/theme.dart` tokens.
- One tap commits and advances. No confirmation dialogue.
- Undo control in the top bar, enabled only when a `revlog` row from this session exists.

### 7.2 Retention screen (new panel in `lib/screens/progress.dart`)

| Panel | Definition |
|---|---|
| True retention | Of `revlog` rows where `state_before = 2` and `elapsed_days >= 1`, the share with `grade >= 3`, first attempt only. Windows: 7d / 30d / all. Target line drawn at `fsrs_retention_target`. |
| Reviews per day | Count of `revlog` rows per local day, last 30 days. |
| Forecast | Bars from `card_state.due_at` for the next 30 days, suspended excluded. |
| Stuck cards | `suspended = 1`, with one action: relearn from scratch. |

Empty states matter: with zero reviews each panel says what it will show rather than rendering an empty axis.

## 8. Testing

All tests run on the laptop — `fsrs.dart` has no platform dependency.

**Unit (`test/fsrs_test.dart`)**
1. `interval(S, 0.9) == S` within 1e-6.
2. `interval` monotonically decreasing in retention target; `interval(S, 0.85) / interval(S, 0.9) ≈ 1.64`.
3. New-card first intervals match `w[0..3]` in order: Again < Hard < Good < Easy.
4. `S_next` strictly increasing in grade for a fixed `(S, D, R)`.
5. Lapse never increases stability, for a grid of `(S, D, R)`.
6. `D` stays within `[1, 10]` across 10,000 random grade sequences.
7. Clamps hold: no interval below 1 day, none above 1825 days.
8. Fuzz stays within ±5% and never inverts a ranking.
9. Learning steps unchanged by fuzz.

**Migration (`test/migration_test.dart`)**
10. Build a v3 database in memory with fixture rows in all four legacy tables (including `seen = 0`, `streak = 0`, and `due_at = NULL`).
11. Migrate. Assert: row count per deck equal; every `due_at` byte-identical; `lapses`/`reps` carried; no legacy table dropped; `user_version = 4`.
12. Run migration twice — second run is a no-op.

**Session (`test/scheduler_test.dart`)**
13. Due before new; oldest due first.
14. New-card cap honoured per deck per day.
15. Learning `Again` re-enters the same session queue, not tomorrow.
16. Minute cap ends the session with cards still due.
17. Leech suspension triggers exactly at the threshold.
18. Undo restores every field and removes exactly one `revlog` row.

## 9. Acceptance criteria

1. `flutter test` green, including all 18 above.
2. All 139 existing cards (46 kana + 60 vocab + 21 naturalness + 12 grammar) readable after migration with unchanged `due_at`.
3. On device: one review session logs `revlog` rows with all ten columns populated.
4. Retention screen renders real numbers after one session, none of them `NaN` or empty-axis.
5. A card answered `Easy` three times in a row exceeds 100 days — the concrete behaviour the old ladder could not produce.

## 10. Risks

| Risk | Mitigation |
|---|---|
| Migration loses or rewrites progress | Round-trip test (#11, #12) gates the release; `due_at` copied verbatim, never recomputed; legacy tables kept one release |
| Cold start on default weights looks noisy | Expected and documented; retention screen is the instrument; weights are one `const` array, replaceable |
| `Easy` at default weights is aggressive (~`w16 = 2.99` applied as a growth multiplier) | The 1825-day clamp is the backstop; the acceptance test watches for cards parked beyond a year after a single `Easy` tap |
| Four buttons slow sessions | Review duration falls out of `revlog.reviewed_at` deltas; if cards/minute drops materially, fall back to three grades — not to binary |
| Queue code paths multiply (4 drills × new states) | One scheduler, one queue builder, drills only render |

## 11. Out of scope for this batch

Anki `.apkg` import (batch B), deck browser, visual restyle (batch C), FSRS weight optimization, cloud sync, stats export.
