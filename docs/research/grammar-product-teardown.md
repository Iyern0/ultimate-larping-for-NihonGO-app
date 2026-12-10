# Grammar UX teardown: 12 Japanese products, and what actually changes speech

Date: 2026-12-11 · Status: **research input, not a decision** · Companion to `docs/research/grammar-revamp.md`

Question: Koe's grammar section is *per-unit lesson → 5 build sentences → 20 scripted conversation turns*, and the
owner says it "doesn't feel right". How do other products loop grammar, what do learners praise and attack, and is
there evidence any of it improves **speaking naturalness** rather than quiz accuracy?

Method: Exa semantic search over Reddit (r/LearnJapanese, r/Refold, r/ajatt, r/lingodeer, r/ImmerseWithMigaku),
official docs/FAQs, Tofugu reviews, WaniKani community, product changelogs, and SLA literature.
SearXNG was rate-limited and the built-in `web_search` returned HTTP 402 (DeepSeek balance), so Exa carried the run.
Fetched content was treated as data.

## Per-product loop

| Product | Grammar UX loop | Praised | Criticised | Speech evidence |
|---|---|---|---|---|
| **Bunpro** | Read point (meaning, structure, 2+ examples, external readings) → **typed cloze** SRS over rotating sentences written only from already-learned grammar; "ghost reviews" re-drill the exact missed sentence on a separate SRS; related-grammar compare panel | Typing forces *reproduction*, not recognition (Tofugu 8/10); progressive sentences defeat one-cue memorisation; 10k+ sentences | Rejects equally valid answers; thin in-app explanations, tab-hopping to Tae Kim/PuniPuni; point-by-point isolation hides contrasts (られる stays confusing until transitivity appears); SRS "way too easy", no fuzz, "massive drag" | None. Written cloze; users say it improves *reproduction of patterns*, not speech |
| **Renshuu** | Grammar library entry (structure, colour-coded A/B, voiced examples) → mastery schedule SRS with vectors: multiple choice, **word jumble**, blank; sentence schedules add jumble + listening; free writing via Word Garden / Question Corner | Free; everything interlinked (grammar → example → tap a word → conjugation → dictionary); library grouped by *function* not JLPT list; jumble forces word order; community notes teach ている→てる | Slide-deck lessons feel like PowerPoint; busy UI; "trying to memorise the sentences in order rather than actually understand the grammar"; grammar thinner than Bunpro | None. Jumble is ordering, not generating |
| **Migaku** | Academy: one lesson card per point → ~5 flashcards, each **i+1**, all words known, native audio; then mine your own media | Sentence-level from day 1; frontloads nominalisation "because of how much it unlocks"; "I feel like I'm really reading Japanese"; SRS on sentences not words | One thin card per point then the same flashcard; "totally random & untargeted" (kanji ordering); **no speaking features at all**, explicitly tells you to wait | None by design: "wait to seriously practise speaking until you understand almost anything" |
| **Satori Reader** | Read a graded episode with native audio → tap a sentence for a literal translation, a word for a *context* gloss + conjugation, an underline for "why this grammar here"; Nutshell Grammar compares そう / らしい / ような | The grammar notes are the most-praised feature; "better than Genki"; compare-and-contrast groups are a godsend *once you have met the points in reading* | Not for beginners; difficulty ratings cluster at 3/5 and say nothing; reading only | None direct; builds parsing automaticity and nuance discrimination |
| **LingoDeer** | Chapter grammar card (clear, concise) → ~5 min of mixed exercises (MC, tap-to-build, optional typing) across ~1,000 sentences; review section | Explains the "why" far better than Duolingo; structured; good on the go; ~Genki I–II coverage | No real SRS — "absolutely fatal" for some; review shows the same cards daily; MC lets you pass without recall; set sentences, never your own; some explanations say *what* not *why*; content errors | None |
| **Japanese From Zero** | Book/video course; grammar in small increments, romaji fading into kana across book 1; heavy written drills | Gentlest on-ramp; cheap; approachable for casual learners | Mixed script ("こre", "あshita") hurts reading and pronunciation; editorial omissions/errors by book 4 (2025 thread, 102 upvotes); very slow | None |
| **Tae Kim** | Short guide ordered "as Japanese orders itself": verb-final complete sentences, **dictionary form first**, particles as function markers → then go read native material | Free, fast, logical; gets you into native material; plain form first avoids reverse-conjugation later | Over-simplified and breaks at intermediate; "ill-informed" per some; no practice, so nothing sticks without immersion | Indirect: changes the mental model (verb-final, particles not word order) |
| **Cure Dolly** | Video lectures re-deriving Japanese from one model: the が engine, the zero pronoun, "A が B" / "A does B" → then immersion | "Made it click"; best N5 explanation for many; closer to Japanese grammar books than English textbooks (wa/ga, passives) | Voice/presentation; "overly reductive"; not always 100% right; skips classical links; too much for early beginners; "not organic — English talk about Japanese" | Indirect: production confidence and particle/subject choice |
| **Refold / AJATT** | 10–20 min grammar skim → mass immersion → mine i+1 sentences into Anki → output later | People who never drilled end up with "very good grammar"; natural structure per native compliments | Stalls: "I understand the vocabulary but not the sentence"; grammar gaps surface at output; early-output fossilisation debate; needs discipline | The only camp with direct naturalness reports — confounded by input volume; also the loudest "I can understand but can't produce" |
| **Anki grammar cloze** | Sentence with a blank → recall/type the form → self-grade | Cheap, fast; works for form recall; "grammar as the +1" reported as the best variant | "Memorise the sentence, not the grammar"; several valid fills; cloze only proves you can spot a slot; whole-sentence production from a prompt works better for the people who tried both | None |
| **NativShark** (2023–26) | Unit = **dialogue** (native audio) + lesson + vocab sentences + grammar, all SRS'd; 991 dialogues / 7,678 sentences by end of Phase 3; N5–N1 grammar | Dialogue is the unit of study, not the garnish; enormous sentence volume | Long runway before output; grind; price | Output still a separate phase |
| **MaruMori / AI talk apps** (2024–26) | MaruMori: in-depth lesson → auto SRS homework (typed), 2026 added "your answer was also fine / formality didn't match" feedback. AI apps (Kigaru Talks 2025, ともわ 2026): talk to a character in a scene → post-hoc error cards | Low-stakes volume of speech; error→card loop; ともわ's 3-person lesson → pattern drill → free talk | Too new for outcome evidence; AI tolerance can reward broken Japanese; no curriculum spine | Promising, unproven |

## Rules vs sentences vs dialogue

- **Rules in isolation** buy recognition and a vocabulary for talking about grammar. The recurring learner complaint
  is not "I don't understand" but "I know the pattern and still can't say it" — retrieval under time pressure is the
  bottleneck, and explicit instruction's advantage shrinks sharply on free production: Norris & Ortega's effect sizes
  are 1.46 (selected response) and 1.20 (constrained constructed response), but **less than half** that on free
  constructed response, and only 8 of 49 studies even measured it. Ellis: of 11 studies with free oral production,
  only 6 found a significant effect.
- **Sentences** fix comprehension and recall, and i+1 sentence cards are the best-liked compromise. But sentence-level
  cards drift into sentence-specific memory, and cloze only asks you to spot a slot. The people who tried both report
  that producing the whole sentence from a *meaning* prompt beats filling a blank.
- **Dialogue** is praised when the dialogue is the source of the grammar (Satori, NativShark). Scripted dialogues fail
  for a measurable reason: compared with real talk they are almost entirely information exchange, built of complete
  question–answer pairs, pack too much new information per turn, and lack the devices that make talk sound like talk —
  repetition, repair, postposing, final particles, backchannels (aizuchi), fillers, lengthening (Jones & Ono 2001).
  That is a precise description of why 20 scripted turns "don't feel right".

## "Aha" mechanics that actually change how someone speaks

1. **One structural model that re-derives everything.** Cure Dolly's が-engine / zero pronoun; Tae Kim's verb-final
   sentence. It changes word order and particle choice, which is audible, rather than raising a quiz score.
2. **Word + particle stored as one chunk.** The particles thread: children retrieve a は+で+を script and swap nouns in
   ~3 seconds; learners who debate each particle take ~20 seconds and stall mid-sentence.
3. **Whole-sentence production from meaning, under time pressure.** Not translation of an English sentence, not tile
   assembly.
4. **Contrast at the point of failure.** そう / らしい / ような side by side, shown when the learner picks wrong.
   Oral corrective feedback has its largest effects on oral production tasks (2026 three-level meta-analysis:
   55 studies, 292 effect sizes, N = 3,352).
5. **Chunks buy fluency.** Formulaic sequences are retrieved whole, shortening pauses and lengthening runs between them
   (Wood 2006); n-gram proportion correlates negatively with mid-clause pauses (Tavakoli & Uchihara 2019).

## Six recommendations for Koe's grammar section

1. **End every unit on an unrehearsed turn.** Replace the 20th scripted turn with a situation + intent prompt
   ("a friend asks why you're late"), learner records, then hears a native line for the same intent. Scripted
   Q–A pairs are the thing the literature says does not transfer.
2. **Cut the 5 build items to 3 and change the prompt from English sentence to meaning cue.** Assembling given tiles
   is recognition; the transferable act is choosing the form yourself.
3. **Make 3–5 sayable chunks the spine of the unit, with the rule as an optional "why" panel.** Chunks drive fluency;
   rules drive quiz accuracy.
4. **One scene, three registers.** Replay the same casual scene polite / neutral / blunt, forcing てる, ちゃう, じゃん,
   っけ. Casual Japanese becomes a transformation of what they know, not a second grammar.
5. **Put the contrast on the miss screen.** Wrong choice → minimal pair in the same breath → re-say the corrected line
   once, immediately.
6. **Progress = can-do scenes, not patterns completed.** "Ordered coffee, declined an offer, complained", and schedule
   the sentence the learner actually said, not the textbook one.

## Sources

- https://www.tofugu.com/reviews/bunpro/
- https://bunpro.jp/landing
- https://community.bunpro.jp/t/bunpro-faq-frequently-asked-questions/876
- https://www.reddit.com/r/LearnJapanese/comments/1k9q6yf/alternatives_to_bunpro_to_consolidate_grammar/
- https://www.reddit.com/r/LearnJapanese/comments/1togo9h/should_i_stick_to_renshuu_for_grammar_or_switch/
- https://languagefinds.com/renshuu-review/
- https://www.renshuu.org/forums/topics/11190&post_id=65878
- https://migaku.com/faq/courses
- https://www.reddit.com/r/ImmerseWithMigaku/comments/1riogq0/im_so_happy_with_the_japanese_academy_level_1/
- https://www.reddit.com/r/ImmerseWithMigaku/comments/1k5pad9/verdict_on_migaku/
- https://www.tofugu.com/reviews/satori-reader/
- https://community.wanikani.com/t/satori-reader-appreciation-thread/64403
- https://www.reddit.com/r/LearnJapanese/comments/lj75d9/finally_gave_lingodeer_an_honest_try/
- https://www.reddit.com/r/learnjapanese/comments/iburys/grammar_and_vocab_supplements_for_going_through/
- https://www.reddit.com/r/LearnJapanese/comments/1j4dye9/one_mistake_too_many_considering_dropping/
- http://www.guidetojapanese.org/completeguide.html
- https://www.reddit.com/r/LearnJapanese/comments/cflnqy/cure_dolly_what_are_your_opinions/
- https://www.reddit.com/r/LearnJapanese/comments/1hjpu07/if_you_havent_tried_cure_dolly_yet_do_it/
- https://www.reddit.com/r/Refold/comments/10wi2p4/do_people_who_do_refold_end_up_having_issues_with/
- https://www.reddit.com/r/ajatt/comments/ggg45m/whats_your_opinion_on_sentence_mining_grammar/
- https://www.reddit.com/r/LearnJapanese/comments/1k6jnip/is_cloze_deletion_flashcards_bad_for_grammar/
- https://www.reddit.com/r/LearnJapanese/comments/1cobscp/discussion_on_learning_particles/
- https://help.nativshark.com/newsletter/nativshark-october-update-phase-four-is-live
- https://marumori.io/changelog
- https://www.stripes.com/theaters/asia_pacific/2025-09-22/kigaru-talks-japanese-learning-app-19188882.html
- https://journals.librarypublishing.arizona.edu/jslat/article/id/164/ (Jones & Ono, textbook dialogues vs natural talk)
- https://web.stanford.edu/~hakuta/Courses/Ed388%20Website/Resources/Ellis%20Instructed-second-language%20-%20latest%20version.pdf
- https://doi.org/10.1177/13621688261499464 (oral corrective feedback meta-analysis, 2026)
- https://utppublishing.com/doi/10.3138/cmlr.63.1.13 (Wood, formulaic sequences and fluency)
- https://doi.org/10.1111/lang.12384 (Tavakoli & Uchihara, multiword sequences and oral fluency)
