# Glass Table — Decision Ledger

> **This file was rewritten on 2026-09-04.** It replaces the former options-and-
> recommendations document (sections §1–§10 and §A–§H). That document's *substance* is
> preserved here — every one of its sections has an entry below, tagged with its old
> anchor (e.g. `[was §G]`), so existing cross-references from `CLAUDE.md`, `CONTEXT.md`,
> `README.md`, `product-brief.md`, `risks.md`, `open-questions.md` and the specs still
> land on the reasoning they cite. The verbatim original is in git at commit `4236332`
> (`git show 4236332:docs/decisions.md`).
>
> The change of form is the point: the old document recorded *what we were going to do*.
> This one records **what was decided, what actually happened to it, and what is true
> now** — including the decisions that were implemented and then undone, which is the
> knowledge git alone cannot reconstruct.

## Statuses

| Status | Meaning |
|---|---|
| **ACTIVE** | Decided, implemented, still true. |
| **REVERSED** | Implemented, then deliberately undone. The undoing is the interesting part. |
| **SUPERSEDED** | Still broadly true but replaced by a later, different decision. |
| **DEFERRED** | Decided in principle, deliberately not built yet, with a named trigger. |
| **EXPERIMENTAL** | Shipped but explicitly provisional; expected to change on evidence. |
| **ABANDONED** | Planned, never built, and no longer intended. |
| **UNKNOWN** | Recorded as decided, but the current state cannot be established from repo, git, or memory. |

Founding constraints that shaped everything below: **solo full-time developer, strong in
TS/React, zero shipped Swift, poker beginner, no professional validator; iPhone-only
forever; fully free, on-device, no backend; audience is 20s–30s Korean home-game players.**

---

# 2026-07-21 → 07-22 · Founding decisions

### D01 · Tech stack: SwiftUI + pure-Swift engine, no Rust/C core `[was §1]`
**Status: ACTIVE**

- **Decided:** Write the whole thing in Swift/SwiftUI, including the equity engine. No
  React Native, no Rust/C core behind an FFI.
- **Why:** iPhone-only-forever removes React Native's single real advantage while keeping
  all its costs — and an 8-way Monte Carlo engine cannot live in JS anyway, so RN would
  have forced a native module or WASM regardless. A Rust/C core adds a second toolchain
  and a second unfamiliar language to solve a problem Swift already solves natively;
  portability is worthless on one platform. The custom table, the 13×13 grid and the
  reveal animations are exactly where SwiftUI is strongest. Full-time work made the
  from-zero Swift learning cost affordable.
- **Named revisit trigger:** profiling showing Swift cannot hit the latency budget. It
  never has.
- **Current state:** three Swift modules, **zero third-party runtime dependencies**.
- **Evidence:** `project.yml`, `GlassTableEngine/Package.swift`, `GlassTableDrills/Package.swift`.

### D02 · No backend, ever, for v1 `[was §5]`
**Status: ACTIVE**

- **Decided:** No server. Progress is local. Puzzle sharing (if built) is a file through
  the iOS share sheet. Remote content, if ever wanted, is static JSON on a CDN — still
  not a backend.
- **Why:** free + on-device + no accounts + no purchase ⇒ nothing for a server to do. A
  backend only becomes necessary with sync, accounts, or IAP receipt validation, none of
  which are in scope.
- **Current state:** the app has **zero networking**. This is now also a privacy-label
  claim and part of the Korean legal position, so it has become load-bearing in two more
  places than it started.
- **Evidence:** `docs/privacy-policy.md`; `Progression/ProgressionStore.swift`.

### D03 · No monetization: free forever, no ads, no IAP `[was §6]`
**Status: ACTIVE**

- **Decided:** Fully free. No ads either.
- **Why:** removes an entire subsystem and its risks (receipt validation, accounts,
  paywall seams). Ad networks on a poker app invite gambling-ad policy problems and
  cheapen the study-tool tone that also helps the Korean rating. On-device ⇒ running cost
  ≈ zero ⇒ free-forever is sustainable. A tip jar is YAGNI.
- **Current state:** unchanged. `ITSAppUsesNonExemptEncryption: false`, no StoreKit.

### D04 · Correctness is a hard, milestone-blocking gate `[was §10]`
**Status: ACTIVE**

- **Decided:** the engine ships only behind golden published-matchup vectors
  (AA vs KK ≈ 82.4/17.6, QQ vs AKs ≈ 54/46, QQ vs AKo ≈ 56.3/43.7, AK vs AQ ≈ 74/26,
  77 vs AKo ≈ 55/45), a reference-oracle cross-check on random spots, property tests
  (equities sum to 100 %, monotonicity, enumeration ≈ MC within CI, better hand ranks ≥),
  and a determinism test.
- **Why:** "if the numbers are ever wrong, the product is worthless."
- **Current state:** 92 engine tests, run in **release config**, in CI weekly and on any
  `GlassTableEngine/**` change. Last green 2026-08-30.
- **Evidence:** `.github/workflows/engine-gate.yml`, `GlassTableEngine/Tests/`.

### D05 · Two independent reference oracles (eval7 + OMPEval)
**Status: ABANDONED** — only one was ever wired up.

- **Decided:** cross-check the from-scratch engine against **two** oracles from different
  codebases so bugs cannot correlate — eval7 (Python, MIT) as primary and OMPEval (C++,
  ISC) as the trustworthiness anchor. Ship only if the engine matches *both*.
- **What actually happened:** only eval7 was ever used. A grep of `tools/`, the engine,
  the tests and CI finds **zero references to OMPEval**. `tools/gen_fixtures.py` is
  eval7-only and its own header says "This script IS the oracle."
- **Why it changed:** no record. Most likely the eval7 fixture proved sufficient and the
  C++ toolchain was not worth standing up — but that is inference, not evidence.
- **Current state:** one frozen fixture of 500 spots (`random_spots.json`) checked into
  the repo, cross-checked at 200k MC iterations with tolerance 0.006. The "two
  independent codebases" property the decision was *for* does not exist.
- **Evidence:** `tools/gen_fixtures.py:1-14`, `GlassTableEngine/Tests/GlassTableEngineTests/EquityOracleTests.swift`.

### D06 · Perfect-hash evaluator
**Status: DEFERRED** — a naive evaluator shipped instead, and is still what runs.

- **Decided:** target a phevaluator-style quinary perfect-hash design (~100 KB tables).
  Explicitly reject the two-plus-two 123 MB lookup table as hostile on mobile.
- **What shipped:** a naive 5-card classifier taken best-of-21 for seven cards, flagged
  in its own source header as the deliberate simple version, with the perfect-hash
  rewrite deferred to "Milestone 3 profiling".
- **What changed since:** `e0084ac` (2026-08-08) made the naive path allocation-free —
  `evaluate7` 2.9×, `madeHand` 47×, the whole engine gate 284 s → 128 s. That removed
  most of the pressure to rewrite.
- **Current state:** naive evaluator, fast enough, still the reason the engine gate needs
  release config. No profiling has demanded the rewrite.
- **Evidence:** `GlassTableEngine/Sources/GlassTableEngine/HandEvaluator.swift:2`; commit `e0084ac`.

### D07 · Determinism: compute on the fly, seeded — never store benchmarks `[was §2]`
**Status: ACTIVE**

- **Decided:** enumerate where the space is small (river, turn→river's 44 boards,
  heads-up vs a capped range); fixed-seed Monte Carlo where it is large, with enough
  iterations that the 95 % CI < 0.5 %. Compute during the user's think-time, on a
  background task, started the instant the spot is dealt. Latency budget < 100 ms,
  ceiling 200 ms. **No pre-stored benchmark data model.**
- **Why:** "a benchmark that jitters between runs is a bug users will screenshot." Fixed-
  seed live compute gives determinism without a stored-benchmark schema.
- **Current state:** ACTIVE and now a repo-wide invariant: everything is seeded through
  `SplitMix64`, no `Date.now()`-style nondeterminism exists in any generator, and
  "same seed → same spot" is load-bearing enough that the 2026-08-09 refactors were
  verified by byte-comparing tens of thousands of generated outputs against the previous
  build.
- **Evidence:** `GlassTableEngine/Sources/GlassTableEngine/RNG.swift`; `CONTEXT.md`; commits `0d8d87f`, `7640fef`.

### D08 · 8-max table, screen solved by phase-multiplexing `[was §3]`
**Status: SUPERSEDED** — the shipped table is heads-up; 8-max survives only in the drills.

- **Decided:** keep 8-max (the audience's real home game is 8–9 handed). The three things
  that "must coexist" — 8 seats, the 13×13 grid, live EV — never need to be on screen at
  once, so the decide→reveal loop time-multiplexes them: table-only during the decision,
  grid + EV as a bottom sheet during the reveal. Explicitly rejected cutting to 6-max.
- **What actually shipped (R4-S4, 2026-08-04):** **a heads-up hand.** Villain opens 3bb
  from an earlier seat, hero is in position, blinds are dead, 100 bb, one raise per
  street at a fixed 3×.
- **Why it changed:** honesty about scope and about grading. The spec's own words: the
  format is "a postflop hand, honestly scoped." Multiway EV under the checkdown model is
  not closed-form; heads-up subtrees are. The full 8-seat table was never the thing the
  bot could be graded against.
- **What survives of the original:** 8-max **positions** are real everywhere else —
  `Position.preflopOrder`, seven RFI charts, the 포지션 drill, seat-scaled archetype
  ranges. The audience-fit argument still holds for the curriculum; it just does not
  describe the 테이블.
- **Current state:** `product-brief.md` still describes 8-max as the table size. That
  sentence is about the *curriculum's* frame of reference, not the shipped table — a
  reader can be misled.
- **Evidence:** `docs/specs/2026-08-04-r4-s4-table-design.md:17-30`; `GlassTableDrills/Sources/GlassTableDrills/Table.swift:15-25`.

### D09 · Bot architecture: ranges as versioned JSON + single-street-lookahead heuristic `[was §4]`
**Status: REVERSED in storage, SUPERSEDED in policy** — nothing is JSON; nothing is a distribution.

- **Decided (original):** a range is a weighted map over 169 classes or 1326 combos
  stored as **bundled JSON**, carrying `schemaVersion` and `rangeSetVersion` so saved
  hands stay reproducible across updates. Postflop = a single-street-lookahead heuristic
  over legible features producing an **action distribution**, each action carrying a
  `rationale` object rendered as Korean prose.
- **What actually shipped:** **no data files at all.** The only non-code resources in the
  app bundle are three Pretendard fonts and the app icon. Every range is *computed at
  runtime* from two published numbers (VPIP/PFR) plus Bill Chen's formula plus a seat
  factor. Postflop is a **deterministic printable bucket table** — bet/call/raise rows
  over five made-hand buckets — with **no mixing and no randomisation anywhere**.
- **Why it changed:** determinism turned out to be worth more than realism. Because the
  policy is deterministic, an observed action **inverts** into the exact surviving combo
  set — which is the product's whole thesis made mechanical. A mixed strategy would have
  made narrowing probabilistic and the grade unverifiable. And because ranges are derived
  rather than stored, there is no range-set to version: the *rule* is the artifact, and
  it is printable in-app.
- **Current state:** ACTIVE in its replacement form. The `rangeSetVersion` /
  `schemaVersion` reproducibility mechanism does not exist for ranges (the progression
  store has its own `schemaVersion`, which is a different thing). One structural
  consequence is pinned by test: **no archetype slowplays**, so a check-raise cannot
  happen and hero never faces a raise — the test exists so a future slowplay row forces
  real coverage before it ships.
- **Evidence:** `Archetype.swift:57-91`, `PostflopPolicy.swift`, `docs/specs/2026-08-04-r4-s3-postflop-policy-design.md`, `docs/specs/2026-08-04-r4-s4-table-design.md:43-56`.

### D10 · Korean legal position: not a legality wall, a rating-track problem `[was §7]`
**Status: ACTIVE, but its factual premise has changed — see D34.**

- **Decided:** no real money and no cashout ⇒ **not 사행성게임물** (illegal gambling
  requires property gain/loss). No purchasable chips ⇒ the 웹보드게임 payment-cap /
  opponent-selection regime has nothing to attach to. Both escape structurally. The one
  thing to plan for is a **청소년이용불가 / KR-19** rating, which is barred from Apple's
  self-rating track and forces a direct GRAC review + Rating Classification Number
  (~10–15 business days, a fee, a gameplay video) — administrative, not a wall.
- **The lever is presentation:** Apple's age rating turns on the questionnaire answer.
  "Frequent/Intense Simulated Gambling" → 17+/KR-19 → GRAC number required;
  "Infrequent/Mild" → 12+/KR-15, self-rating, no GRAC number. The more the app reads as
  calculators / equity / range drills and the less it depicts theatrical chip-betting,
  the lower the rating.
- **Standing constraint that must never be violated:** never add purchasable currency or
  cashout. That is what keeps the structural escape valid.
- **Evidence:** `docs/risks.md` "Legal & store"; `docs/submission.md`.

### D11 · Ship Math Drills first `[was §9]`
**Status: SUPERSEDED** — it shipped, then the app was rebuilt around a course.

- **Decided:** the first shippable thing is Math Drills alone (outs/rule-of-2·4, pot odds,
  call/fold, MDF, blockers). Complete and useful on its own; lowest gambling-simulation
  signal, so it validates the Korean rating path before any betting UI exists; forces the
  correctness-proven engine and the whole submission pipeline into existence first.
- **What happened:** shipped 2026-07-23 and tagged `v1.0.0-beta.1`. Ten days later the
  revamp (D25) replaced the drill-grid home with a course, and the five M1 drills became
  path nodes and 자유 연습 entries.
- **Current state:** the *strategy* was correct and paid off (engine, pipeline, CI and
  submission prep all exist because of it). The *artifact* no longer exists as such.
- **Evidence:** `docs/records/2026-07-21-m1-plans.md` status banner; commit `7daef48`.

### D12 · Curriculum order: fundamentals → ranges → exploitation, gated but skippable `[was §8]`
**Status: SUPERSEDED** first by the 2026-08-03 linear course described below,
then by D45's open nine-unit path on 2026-09-23.

- **Decided (original):** a 12-step ladder (equity intuition → outs → pot odds →
  position/preflop ranges → ranges as a concept → equity vs a range → board texture →
  value vs bluff → MDF & blockers → fold equity → exploit deviations → multi-street
  planning), with **light and skippable** gating so a curious user can jump ahead.
- **2026-08 state:** 8 units / 17 path concepts (18 overall; MDF is free-play-only),
  ordered 기초 → 레인지 → 보드 → 결정 → 상대, with **strictly linear unlocking and no
  skipping**. The first-run diagnostic could pre-clear nodes but was later deleted
  (D30). 자유 연습 offers every drill, unlimited, ungated, off the path.
- **Why it changed:** the ladder's steps were plateaus, not teachable units; R1 needed
  something a node could *be*. Skippability moved from the path into free play, which
  keeps the path's ordering meaningful.
- **Evidence:** `GlassTableDrills/Sources/GlassTableDrills/Progression/Curriculum.swift`; `docs/specs/2026-08-03-r1-progression-shell-design.md` §4.

---

# 2026-07-22 → 07-23 · Milestone 1

### D13 · Bet sizing: preset %-pot buttons, pro unit on top, no slider `[was §A]`
**Status: ACTIVE**

- **Decided:** a fixed menu (33 / 50 / 75 / 100 / 150 % pot + all-in) rendered as preset
  buttons. **Headline is the pro unit** — % of pot postflop, big blinds preflop — with the
  resolved chip amount as a dim sub-label so a beginner never does pot math. 100 % is
  labelled "Pot", the top size "All-in".
- **Why no slider:** every serious tool and every real client converged on presets;
  GGPoker warns sliders cause mobile misclicks. Decisively: **the bots only understand
  the fixed menu**, so a free slider would let hero pick sizes the bot cannot reason
  about — dead flexibility that would silently corrupt grading.
- **Current state:** ACTIVE; the 테이블's sizes come from this menu.

### D14 · Range-grid conventions: the universal ones `[was §B]`
**Status: ACTIVE** (one clause obviated)

- **Decided:** pairs on the diagonal AA→22; **suited upper-right, offsuit lower-left**;
  colour = action (red raise/3-bet, green call, grey fold); mixed strategies as
  proportional split-fill cells.
- **Current state:** the layout conventions are ACTIVE (`DesignSystem/RangeGridView.swift`).
  The split-fill clause is **obviated, not implemented**: nothing in the app mixes (D09),
  so there is no frequency to split. If mixing is ever added, this clause is the spec.
- **Later addition (R3):** the range-read reveal draws **one grid with two independent
  channels** — fill = the true range, ring = your estimate — rather than two grids side by
  side, which at ~12 pt a cell on a 12 mini would be illegible and would need a third
  fill colour that could not be colour-blind-safe. Readable in greyscale, with a printed
  legend. `docs/specs/2026-08-04-r3-range-read-design.md` §9.

### D15 · Archetype parameters: VPIP/PFR from the literature `[was §C]`
**Status: ACTIVE — these five pairs of numbers are the entire bot.**

| Archetype | VPIP | PFR | Character |
|---|---|---|---|
| **Nit** | 12 | 9 | tight-passive |
| **TAG** | 20 | 17 | tight-aggressive |
| **LAG** | 27 | 22 | loose-aggressive |
| **콜링 스테이션** | 40 | 10 | loose-passive (huge VPIP–PFR gap) |
| **매니악** | 55 | 40 | loose + hyper-aggressive |

- The defining discriminator is the **VPIP–PFR gap** — tiny for TAG/LAG, 20+ for the
  Station. Everything the archetype *is* falls out of it.
- **Current state:** these literal numbers are in `Archetype.swift:16-30`, and every range
  the bot has is derived from them plus a seat factor normalised so the average across the
  seven acting seats reproduces the declared statistic.

### D16 · Grading feedback: EV loss in bb + soft severity bands `[was §D]`
**Status: ACTIVE**

- **Decided:** for decision grading, lead with **EV loss in big blinds** — continuous and
  honest rather than a demoralising binary — mapped to three soft bands. For estimation,
  grade on **error bands (정확 / 근접 / 빗나감)** rather than 정답/오답, so estimating
  feels like calibration, not pass/fail.
- **Two vocabularies, never mixed:** EV loss shows 최선 at exactly 0 bb, 거의 최선 up
  to 0.5 bb, then 부정확 / 실수 at 2.0 bb; exact and near-best choices share the
  best progression band. Estimation uses 정확 / 근접 / 빗나감. `CONTEXT.md` states
  this separation as a rule.
- **Why "decide first, then reveal" is defensible in-app:** active recall + progressive
  disclosure (Nielsen / NN-group) — the transparency thesis made explicit.
- **Current state:** ACTIVE. The bb thresholds are **EXPERIMENTAL** — see D28.

### D17 · Korean terminology `[was §F]`
**Status: ACTIVE**

- **Decided, confirmed against real Korean usage** (pokergosu, CoinPoker KR, namu.wiki):
  actions and streets always Hangul (콜 · 레이즈 · 폴드 · 체크 · 벳 · 올인 · 프리플랍 ·
  플랍 · 턴 · 리버; **플랍**, not 플롭); acronyms and positions always Latin (GTO, EV, MDF,
  SB/BB/UTG/HJ/CO/BTN); **3벳 / 4벳** = digit + Hangul; **TAG/LAG stay Latin** because
  Hangul 태그/래그 collide with everyday "tag"/"lag"; learning-critical concept terms shown
  **bilingually** on first sight (에퀴티/Equity, 팟 오즈/Pot odds, 블로커/Blocker) because
  users meet them in English solver tools.
- **Implementation rule that matters:** Korean **particles are computed**
  (`KO.subject/object/topic/copula`), never baked into format strings.
- **Current state:** ACTIVE. The canonical term table is `docs/glossary.md`.
- **Evidence:** `GlassTableDrills/Sources/GlassTableDrills/Korean.swift`; `docs/glossary.md`.

### D18 · MIT license → no license
**Status: REVERSED**

- **Original:** the baseline commit added an MIT `LICENSE` and several documents planned
  around it.
- **Reversed 2026-07-31 (`f1eab51`):** LICENSE deleted, all rights reserved.
  **2026-08-01 (`9677f8f`)** corrected every document that still claimed MIT, noting the
  file had in fact never existed as applied. **2026-08-02 (`3cd6154`)** moved the README's
  License section to the end.
- **Current state:** "Copyright (c) 2026 Michael Ju. All rights reserved. No license is
  granted… This repository is public for portfolio review purposes only."
  Third-party license *facts* (eval7 MIT, OMPEval ISC, poker-eval GPL) remain in the docs
  as dependency constraints — those were never about this repo's own license.

---

# 2026-07-24 → 07-25 · Post-M1 polish

### D19 · App icon: percent-on-disc → range-grid heatmap
**Status: REVERSED**

- **Original (`9530fa4`, 2026-07-23):** a card-free abstract mark — a table disc with a
  percent sign — chosen deliberately to weaken the "gambling" signal for the rating.
- **Replaced (`055eeb7`, `a32b03f`, 2026-07-24):** a 4×4 equity-heatmap range grid with the
  four suits on the pair diagonal in card colours, then softened to follow the heatmap
  falloff rather than solid white.
- **Current state:** the heatmap icon ships. `docs/records/2026-07-21-m1-plans.md`
  Task 10 still tells a reader to verify the old percent-on-disc icon — stale text in a
  historical document.

### D20 · Onboarding: guide document → played hand → deleted entirely
**Status: REVERSED, twice — and the second reversal is the durable one.**

- **v1 (`GuideView`):** 3분 시작 가이드 — eight cards of Korean prose on felt,
  auto-opened on first launch.
- **v2 (`2cd45fc`, 2026-07-25):** replaced by **첫 핸드** — one authored hand
  (Ah Kh vs Qs Qd on Qh 7h 2s 3c) that asks each of the five drills' own questions in the
  order the hand asks them, guess-before-explanation throughout. Every number in it is
  *computed*, not typed. It wrote nothing to the progress store, because "a 🔥 handed out
  for free is a lie."
  **The research behind it is worth keeping** (`docs/records/2026-07-25-onboarding-first-hand.md`):
  the pretesting effect (Richland, Kornell & Kao 2009 — subjects quizzed *before* reading,
  who mostly answered wrong, outperformed subjects given extra study time across all five
  experiments); Duolingo's revealed preference in demoting pre-lesson prose and moving the
  surviving explanation *into* the post-answer banner; NN/g's mobile-tutorial test (70
  users) where the only significant effect ran backwards — tutorial readers rated the same
  tasks *harder*. Conclusion: **the container was wrong, not the length.**
- **v3 (`0d86328`, 2026-08-04):** **deleted.** R1's per-node 보여주기 already teaches on
  first exposure, "so a separate onboarding was a second system doing the same job."
  `FirstRunView` (the R1 replacement) went with it in the same commit; `FirstHandView`
  (598 lines) had already been swept in `df40449`.
- **Current state:** there is **no onboarding**. Teaching happens inside every node's
  천천히 walkthrough, and 천천히 can be replayed on demand from 오늘 and 기록. The
  finding that survives all three versions: *explanation belongs where the confusion is,
  after a committed answer.*

---

# 2026-07-23 → ongoing · Store submission

### D21 · Public repo, to host the privacy policy
**Status: ACTIVE**

- **Decided:** make the repo public so GitHub Pages can serve the privacy policy at a
  stable URL, satisfying App Store Connect's requirement without standing up hosting.
- **Current state:** repo is public; Pages builds from `main:/docs`; policy live at
  `https://mhju0.github.io/glass-table/privacy-policy.html`. Coupled to D18 — public *and*
  all-rights-reserved, explicitly "for portfolio review purposes only."

### D22 · Proceed without Korean legal counsel for M1
**Status: SUPERSEDED — the condition that made it safe no longer holds.**

- **Decided 2026-07-23:** ship M1 without counsel. Math Drills is the lowest-signal build,
  and the GRAC direct review is an administrative fallback rather than a wall.
  **Explicitly conditional: "revisit counsel before the betting-table milestone."**
- **What changed:** the betting-table milestone shipped (R4-S4/R5, 2026-08-04). The
  condition fired. Counsel has not been consulted.
- **Current state:** `open-questions.md` #11, marked "now live rather than hypothetical."

### D23 · Pause store submission for a dogfood phase
**Status: ACTIVE — and it is where the project still sits, 6 weeks later.**

- **Decided 2026-07-23 (`7daef48`), owner decision:** stop before Apple Developer
  enrollment. Dogfood on the owner's own device via free personal-team provisioning
  (7-day expiry, redeploy weekly). When resumed: enroll → **TestFlight upload only**;
  never submit for review without an explicit go.
- **Why:** the app should earn its submission by being used, not by being finished.
- **Current state:** never resumed. Not enrolled. No release. Zero GitHub issues have ever
  been filed, so the intended feedback loop produced no visible artifacts.
- **Evidence:** `docs/records/2026-07-21-m1-plans.md`; `gh issue list` empty.

---

# 2026-08-03 → 08-04 · The revamp (R1 → R5b)

### D24 · The preflop-chart licensing problem `[was §E, amended]`
**Status: ACTIVE in its final form; the original §E is REVERSED.**

- **Original §E:** baseline the archetypes on **GTO Wizard's** free 8-max cash ranges,
  cross-referenced to Upswing's 9-handed RFI; generate our own values rather than shipping
  competitors' PDFs; disclose the 8-handed interpolation.
- **Research finding, 2026-08-03:** **no NLHE preflop chart exists under a redistributable
  licence.** Upswing, PokerCoaching, GTO Wizard, Preflop Wizard and FreeBetRange are all
  all-rights-reserved marketing assets, free to *read* only. Shipping a chart's 169 cell
  values **is** redistribution, attribution notwithstanding — solved frequencies may be
  uncopyrightable facts, but a specific chart's exact values function as a database, and
  "we cited them" is not a licence. So "generate our own values" was never merely IP
  caution; it was the only viable path.
- **Second reversal in the same decision:** GTO Wizard was **demoted as the baseline**
  because it is the product `product-brief.md` names as the direct competitor — values
  traceable to it inside a free competing app are the highest-exposure option available
  and the worst look.
- **Current state:** benchmarks are **Upswing's free 9-handed RFI PDF** and
  **PokerCoaching's free charts**, *named in-app as what the derivation was checked
  against and never reproduced*. The 8-handed interpolation is disclosed in-app, and
  **that disclosure is the transparency feature.**
- **Evidence:** `docs/specs/2026-08-03-r1-progression-shell-design.md` §13; `RFIChart.swift:6-24`.

### D25 · The chart derivation rule: equity-vs-random → Bill Chen's formula
**Status: REVERSED within one day, on measurement.**

- **Original rule (R1 §13, approved 2026-08-03):** derive every opening range as
  "top N % by all-in equity versus a uniform random hand."
- **Measured and rejected (2026-08-04):** over all 169 classes the rule puts **76s in the
  bottom quartile, 22 at 87/169, and A9o *above* AJs**. It cannot see playability, so it
  would have shipped a chart that opens A9o under the gun while folding 76s everywhere.
- **Replacement:** **Bill Chen's published starting-hand formula**, which matches
  convention on every boundary case tested — AJs above ATo, 76s and 22 inside late ranges,
  A9o outside early ones, 72o last, and every chart nested (UTG ⊂ UTG+1 ⊂ LJ ⊂ HJ ⊂ CO ⊂ BTN).
- **Why this matters beyond charts:** Chen is now the derivation rule for **everything** —
  RFI charts, archetype play/raise/call ranges, the defend chart, the table's hero band.
  One published formula is the root of every range in the app.
- **Evidence:** `docs/specs/2026-08-04-r2-range-primitive-design.md` §1; `GlassTableEngine/Sources/GlassTableEngine/Chen.swift`.

### D26 · Progression: FSRS-6 over **concepts**, not drills or hands
**Status: ACTIVE**

- **Decided:** the unit of mastery and review is the **concept** (18 of them), because the
  same concept is exercised by several nodes. Four mastery tiers
  (attempted → familiar → proficient → mastered), and **숙달 is reachable only through a
  boss node**, because a boss certifies transfer rather than fluency. Review is FSRS-6 with
  published default weights. Estimation concepts additionally collect a **point + 90 %
  interval scored by the Winkler rule**, feeding a calibration verdict — so the app can
  say whether you are overconfident, not just whether you were right.
- **Deliberate exclusions, reasoned in `Concept.swift`:** `rangeRead` is emphatically an
  estimate but is *not* Winkler-scored, because it is answered with a width and a shape,
  not a point plus an interval — its softness rides on overlap bands instead. `evLoss` is
  excluded for a different reason: the answer is a *choice*, so what is continuous is the
  grade, not the answer, and there is nothing to put an interval around.
- **Evidence:** `Progression/Concept.swift`, `Progression/FSRS.swift`, `Progression/Calibration.swift`.

### D27 · Explicitly rejected: engagement theater
**Status: ACTIVE (a standing "do not build" list)**

- **Decided (R1 §7.2):** build streaks with **silent freezes** and mastery counts; do
  **not** build leagues, XP, hearts/lives, IAP, ads, accounts or networking.
- **Related shipped rule:** 기록 leads with mastered-concept count — "never XP and never
  streak" (`ProgressionModel.swift:70`).
- **Current state:** the list has held. The streak is drawn with SF Symbols rather than
  emoji since 2026-08-07 (`c583989`) — the last two emoji used as icons in the app.

### D28 · EV-loss thresholds are absolute bb
**Status: EXPERIMENTAL — flagged as provisional by its own spec.**

- **Decided:** severity bands at 0.5 bb and 2.0 bb, absolute.
- **Known weakness, stated at ship time:** the thresholds are not pot-relative, so a 2 bb
  error in a 7.5 bb pot and in a 60 bb pot grade identically. R4-S2 §2 calls this "the
  model's weakest joint" and §7 says explicitly that retuning is out of scope for that
  slice and **should be revisited against real answers**.
- **Current state:** unchanged since ship. No real answers have been collected (D23).

### D29 · The checkdown model, disclosed
**Status: ACTIVE**

- **Decided:** grading assumes that after the current street settles there is **no further
  betting**. Exact on the river, an approximation before it.
- **Why disclosed rather than hidden:** every simplification the app makes (checkdown,
  seat-insensitive defense, no 4-bets, one raise per street at a fixed 3×) is **stated on
  screen, not smuggled**. That is a house rule: "every reveal shows where its number came
  from; sampled numbers say so."
- **A consequence that changed the design:** hero's preflop street was originally *not
  played at all* in R4-S4 (see D31) precisely because grading it under this model would
  teach a lie — a 3 bb call needs ~29 % equity, which almost any two cards clear.

### D30 · First-run diagnostic that can pre-clear path nodes
**Status: REVERSED (implemented, then deleted)**

- **Decided (R1 §6):** first run offers a diagnostic; passing pre-clears nodes so an
  experienced user is not walked through 쇼다운. `Curriculum.status` was written to
  tolerate a pre-cleared *gap* — it opens the node after it rather than stranding the path.
- **What happened:** `a2c3063` implemented `FirstRunView`, including an eight-item
  diagnostic and `applyDiagnostic()` to pre-clear nodes. `0d86328` deleted that view and
  its root presentation. The earlier handoff's "never built" claim contradicts Git
  history. `[V]`
- **Later proposal:** an intro card was discussed during the 2026-08-06 wiring pass.
  `[C]` agent memory is the only source for that substitution decision; no intro card
  exists in the current source.
- **Current state:** the code path exists and nothing produces it. Combined with D12's
  strictly-linear unlocking, **there is currently no way to skip anything on 길** — 자유
  연습 is the only escape.

### D31 · Hero's preflop street: not played → played for real
**Status: REVERSED within the same day, and this is the good kind of reversal.**

- **R4-S4 (spec §1):** hero's preflop decision is **deliberately not played**, because
  grading it under the checkdown model would teach "call everything." Hero's hand is dealt
  from a stated playable band (top 30 % by Chen) instead. The spec named the escape route:
  "a real defending-chart slice can add the preflop street later, the way R2 added RFI."
- **R5 (same day):** the defending chart was built — 3벳/콜/폴드 bands derived from the
  opener's width (top 0.30× / to 0.75×, by Chen) — so hero is now dealt **any two cards**
  and plays fold/call/3-bet for real, graded against the chart rather than against bb EV.
  The bot answers a 3-bet with a character-scaled top slice of its opening range and
  **never 4-bets (stated on screen)**.
- **Why it matters:** the grading truth changed shape. Preflop is graded against *a chart*
  (ordinal, three-way), postflop against *bb EV*. Two grading vocabularies coexist in one
  hand, on purpose.
- **R5b** then put the same chart on the path as unit 8's 디펜드 차트 drill, with ordinal
  three-way grading where one band off = 근접.
- **Evidence:** `docs/specs/2026-08-04-r4-s4-table-design.md:17-30`, `…r5-hero-preflop-design.md` §1–3, `…r5b-defend-drill-design.md`.

### D32 · MDF is parked, not deleted
**Status: DEFERRED — and the gate is now open.**

- **Decided (R1 §3.2, §12.6):** MDF leaves Block A and gets **no path node**, though it
  keeps a `Concept` case so 자유 연습 progress is still recorded.
- **Why:** the shipped MDF drill is only the **frequency half** — `BetSpot` is
  `(pot: Int, bet: Int)` with no cards and no range, grading `pot/(pot+bet)`. The actual
  skill is *selecting which combos make up the defense*, whose prerequisites (fold equity,
  combos-in-a-range) did not exist. Shipping the frequency half alone "would teach a
  referent-free formula, which is the exact defect the audit identified."
- **What changed:** the named prerequisites shipped in R2–R4 (`HandRange`, `RangeOnBoard`,
  `PostflopPolicy.narrowed`). **There is still no fold-equity primitive in the engine.**
- **Current state:** completing MDF is a **full slice** on the order of R4-S1 (spot type +
  defense-selection grading + screen + beats + its own spec) — never a node-only change.
  The parked state is guarded by tests (`CurriculumTests`, `RangeReadTests`), so it will
  not drift silently.
- **Do not file "MDF has no path node" as a bug.** It was misread as a gap once already
  (2026-08-10) and a 30-minute node fix was pitched; it is not one. `[C]`

### D33 · Table results are not persisted
**Status: DEFERRED, on purpose**

- **Decided (R4-S4 §5):** table decisions are **not** written into concept records,
  because they would distort `evLoss`'s FSRS scheduling and mastery, which belong to the
  drill. The hand summary is the whole record in v1.
- **Deferred:** a separate table-stats store (hands played, mean loss per hand). Agreed
  during the wiring pass to let dogfood decide whether it is wanted. `[C]`

---

# 2026-08-04 → 08-07 · The visual system

### D34 · Surface material: three generations `[was §G]`
**Status: ACTIVE in its third form. The first two are REVERSED.**

**Generation 1 — Toss-inspired, borderless (2026-07-22, `8d59189`).** A green content
zone on top, a white action sheet at the bottom, no borders. Shipped through all of M1.

**Generation 2 — glass as a material, plus a dark twin (2026-08-03/04, `3d616a4`, `df40449`).**
Translucent `.ultraThinMaterial` surfaces, ivory-veiled, lit at the edge; `GT`/`GTBand`
tokens resolved per interface style so the app followed the system light/dark setting.
`dyn()` did the resolving.

**Generation 3 — glass is a colour; one appearance (2026-08-04, `b8173dd`).** REVERSED
generation 2, and the reversal was driven by **measuring real pixels out of a
`tools/uisweep.sh` capture rather than reading the tokens**:

- **The material was not separating anything.** WCAG 2.1 SC 1.4.11 wants **3:1** for a UI
  boundary. Measured on the shipped build: a glass card against the felt **1.71:1** on
  오늘 and **1.19:1** on 설정; the answer sheet against the felt **1.17:1**; a choice
  button against the sheet **1.36:1**. Taking the most generous reading — the 1 px border
  as the boundary — it topped out at **2.49:1**. Three choice buttons read as three rows
  of text *because that is what the numbers said they were.*
- **There was nothing to blur.** `FeltBackground` is a flat fill plus a spade at 3.5 %
  opacity, so `.ultraThinMaterial` was paying an offscreen pass per surface to arrive at a
  solid tint — and it had to be forced to `.dark` to stop the system flipping it, which is
  where the "ink never flips" rule came from.
- **The boundary moved to the edge.** `borderStrong` is opaque `#8C938B` — 3.0:1 against
  the glass, 5.3:1 against felt or a recessed inset. Opaque because `strokeBorder` paints
  over the shape's own fill, so a translucent edge resolved differently on a card
  (`#8C938B`) than on a choice button (`#777F77`), and only the first cleared 3:1.
- **Insets go down, not up.** White ink cannot survive two 3:1 steps up from the felt: the
  second puts the fill at `#A8AEA6`, where `ink` measures 1.9:1. So `GT.surface` is a well
  cut *toward* the table (`#16261E`), not ivory laid on top. **Direction was forced by the
  arithmetic, not chosen.**
- **The alternative was tried and rejected:** brightening the glass to `#566D60` clears
  3:1 against the felt but drops `inkMuted` to 2.2:1 and the three band inks to 2.6–3.3:1
  — one boundary failure traded for six ink failures.
- **One appearance.** The two schemes measured **1.50:1 apart on the felt and 1.04:1 on
  every glass surface** — the same pixel. So `UIUserInterfaceStyle: Dark` is pinned in
  `project.yml` (not via `.preferredColorScheme`, so system UI — sheets, keyboards, alerts
  — stays in the same room), `dyn()` is gone, and the sweep makes one pass instead of two.
  **"Dark mode was never the same room at night; it was the same room."**

**Current state:** glass is the opaque value the stack already resolved to (`#3B4941`,
measured off a screenshot as `#38473E`). Every boundary is measured off real screenshots
against 3:1. **Ink never flips.**

### D35 · Action accents mark money, never merit `[was §G, amended 2026-08-07]`
**Status: ACTIVE — and stated as a rule that pre-emptively rejects a future "improvement".**

- **Problem:** the table's three actions shared one surface, one border and one weight, so
  fold / call / raise read as three rows of text.
- **Decided:** separate them with a 3 pt rule under the price, coloured by **what kind of
  money the button commits** — `actionCall` `#A67C1F` for the call denominator,
  `actionBet` `#3E9A6E` for a wager, `borderStrong` for 폴드, which puts nothing in. The
  raw price-bar segments could not be reused as a hairline on `surface` (they measure
  2.79:1 벳 and 2.54:1 콜, under 3:1), so these are the same hues raised until they clear
  it, at **4.6:1 and 4.2:1**.
- **The rule:** the colours deliberately **do not rank the options**. The table grades the
  choice, so an action styled as the primary CTA would hand over the answer before the
  user commits — the same reason `GTChoiceButton` renders every drill answer identically
  and only turns mint once *selected*.
- **Stated consequence:** *"Any future 'make the recommended action stand out' is a bug,
  not a polish."*

### D36 · Nav chrome: draw it ourselves, not on system Liquid Glass
**Status: ACTIVE (REVERSES the default platform behaviour)**

- **Problem:** under iOS 26 a toolbar item is handed a glass capsule whose material samples
  whatever is behind it. On a sheet that is the outgoing screen, so the button visibly
  changed shade while the sheet settled, and the ring read as a floating bubble rather than
  a control.
- **Decided (`3c10ab2`):** one `ChromeButton` for every screen — a bare glyph on felt, with
  *direction* carrying meaning (down returns a sheet the way it came up; left steps back
  one level inside it). 닫기 moved to the leading edge everywhere; the glossary became a
  sheet rather than a push so it stops inheriting the one control the app cannot draw itself.
- **Coupled cost:** this is why the app requires **Xcode 26** to build — the chrome calls
  `sharedBackgroundVisibility` and `#available` guards runtime, not compile.

### D37 · Type scaling: text scales with the reader, a card does not `[was §H]`
**Status: ACTIVE. This entry exists because of a shipped critical bug.**

- **The bug it settles:** every font in the app is declared `relativeTo: .body`, so it
  follows Dynamic Type — correct for text, wrong for the one thing that is not text. A
  card's rank was drawn with `GT.title(size * 0.36)` inside a frame fixed at
  `size * 0.72 × size`. At accessibility sizes the label outgrew the card and truncated:
  **every rank rendered as "…"**. 쇼다운 asked who won above nine blank cards; the table
  could not be read at all. **The setting that exists to help made the app unplayable.**
- **Why scaling the card is not an option, arithmetically:** at `accessibility-XXXL` body
  text grows roughly **3×**, putting a 46 pt board card at ~143 pt and a five-card row at
  **~715 pt against 393 pt of screen**. Even `CardRow`'s smallest rung (48 pt → 34.5 pt
  wide) reaches ~535 pt. **There is no rung that fits.**
- **Decided:** a card is a **pictogram**, so it opts out (`GT.fixed`,
  `.custom(_:fixedSize:)`). The glyph is a fraction of the card; the card is sized so five
  fit a board on the narrowest supported screen. VoiceOver already publishes each card
  ("스페이드 A"), which is where the content goes instead.
- **One-row diagrams clamp rather than opt out:** the drills' 자리 strip and the table's
  스트리트 strip are real text in flexible chips, so they keep scaling but stop at
  `.xxLarge`, short of where `UTG+1` broke into three lines. Both are diagrams whose
  meaning depends on seeing every entry at once.
- **The rule for anything added later:** ask whether the glyph is *read* or *looked at*.
  Read → let it scale. Looked at, or pinned to a fixed geometric frame → `GT.fixed`, and
  make sure VoiceOver carries the content. **A fixed frame around scaling text is the
  defect**, and it is invisible until someone sweeps at an accessibility size — so
  `xcrun simctl ui <dev> content_size accessibility-extra-extra-extra-large` followed by
  `tools/uisweep.sh` is part of looking at the app, not an extra.

---

# 2026-08-06 → 08-09 · Completeness and performance

### D38 · Wire the dead ends before adding anything new
**Status: ACTIVE (a completed pass, and a stance worth keeping)**

- **Decided:** rather than build features, find **shipped machinery with no UI attached to
  it** and connect it. That pass wired: 천천히 replay sheets, Settings 백업 만들기 /
  백업 불러오기 / 진행 초기화, an honest 오늘 subtitle that only claims what a button can
  deliver, a due-filtered 복습 sheet (instead of dumping the user on the 길 tab), the
  designed-but-never-instantiated `GlossaryChip` in every drill reveal, streak-freeze
  display, and grade-reveal haptics.
- **Agreed skips, recorded as YAGNI at the time:** mid-session resume; the R1 first-run
  diagnostic (D30); a table-stats card in 기록 (D33 — "dogfood decides"). `[C]`
- **Deferred to a pre-submission bundle:** a daily reminder notification (R1 §6's day-3
  prompt) and a VoiceOver pass over `TableView` / `NodeSessionView`. `[C]`
- **Evidence:** commits `e059ec6`, `f38c520`, merge `5e8b73e`.

### D39 · Behaviour-preserving refactors must be *proven*, not asserted
**Status: ACTIVE — this is now the house method for performance work.**

- **Decided:** when a change must not alter output, the test suites are not convincing on
  their own (92 engine tests cover a tiny slice of the input space). Instead:
  `git archive HEAD~1 <package> | tar -x` into a scratch dir, point a throwaway SwiftPM
  executable at both the old and new package, dump a large deterministic sweep of outputs
  (tens of thousands of lines, floats to 9–12 decimals), and **diff. Byte-identical is the
  bar.** Include the seeded/Monte-Carlo paths, because matching MC output is what proves
  the RNG consumption order is unchanged — the real risk when rewriting a sampling loop.
- **Applied, with numbers:** the 2026-08-08/09 campaign compared 1,000 generated spots
  across 40 seeds, their narrowed distributions to twelve decimals, 6,000 grades with their
  Korean text, and 10,000 walkthrough beats — all byte-identical — plus a 58-screen pixel
  sweep (56 identical; the two that differ are a card fade-in caught mid-animation, which
  reproduces on an *unchanged* build).
- **Caveat that bites:** `tools/uisweep.sh` folders are only comparable **within one
  simulator size** — `GT_SIM` defaults to iPhone 17 and older folders were captured at a
  different resolution. To get a real baseline: stash, sweep, unstash, sweep, then diff
  with the top ~6 % cropped off (the clock changes every run). `[C]` + commits `0d8d87f`, `7640fef`.

### D40 · SwiftUI: never hold a generated spot in a computed property
**Status: ACTIVE (a rule extracted from a measured regression)**

- **Found:** a `spot` in a computed property regenerates on **every read**, and a SwiftUI
  `body` reads it 5–9 times. The generators are not cheap — 액션 리드 narrows a range per
  attempt, EV 손실 prices an equity per candidate — so every render re-ran the whole
  rejection loop **on the main thread**. Release measurements per body pass: 액션 리드
  769 µs → 86 µs, EV 손실 758 µs → 153 µs, 콜/폴드 178 µs → 36 µs, 아웃 135 µs → 45 µs.
- **Rule:** bind the spot **once per render**; push anything that depends only on the spot
  into the detached task that already computes for that spot.

---

### D43 · Failed saves remain recoverable; replacement commits after disk success
**Status: ACTIVE — 2026-09-05**

- **Decision:** before reset or import, copy the existing file to a unique recovery
  file, then atomically write the replacement. Change displayed progress and leave
  recovery mode only after that write succeeds. Disk loads and imports apply the same
  schema-version check.
- **Ordinary save failures:** retain recent answers in memory, show a persistent retry
  notice, and export that current state when the user creates a backup. Never imply an
  unsuccessful save was durable.
- **Reason:** takeover reproductions showed silent save failures, failed imports
  changing memory, and ignored quarantine failures overwriting recovery bytes. Fix
  these before the next dogfood build. Evidence: `ProgressionStoreTests` and
  `GlassTable/Tests/ProgressionModelTests.swift`.

---

### D44 · Progression credit must correspond to actual practice
**Status: IMPLEMENTED — 2026-09-05 cleanup branch.**

- Award the study day when an answer is recorded, using the due queue **before**
  rescheduling. Any due answer qualifies, including a miss; when nothing is due, new
  practice qualifies. Finishing a whole node is not required. Answer, schedule and
  streak persist together, replacing the separate end-session write.
- Boss sessions ask at least six questions and cover their whole concept pool before
  awarding mastery. Unit 2 needs seven; the fixed six-question run promoted position
  without testing it. Regular drill nodes remain five blocked questions.
- Evidence: review-queue regressions, curriculum coverage and app persistence tests.
  This amends R1's fixed six-question boss/session-completion wording, preserving its
  anti-farming rule and mastery-by-demonstrated-practice intent.

---

# Open / unresolved

### D41 · The age-rating answer for a build that now contains a betting table
**Status: UNKNOWN. Superseded by D58.** The combined release adds a four-seat chip table. Its final
questionnaire, regional path and the other distribution gates in
`docs/submission.md` remain open.

- **Answer of record (M1):** Simulated Gambling = **Infrequent/Mild**, on the rationale
  that there was no betting gameplay. That rationale **no longer describes the app**.
- **What is true now:** the 테이블 depicts simulated betting with bb stakes (no real money,
  no purchasable currency). An honest re-answer is plausibly Frequent/Intense → 17+/KR-19,
  which is barred from Apple's self-rating track in Korea and triggers the GRAC
  direct-review contingency.
- **2026-09-05 document state:** the review notes' "no simulated betting gameplay"
  phrasing had been removed without final replacement. The 2026-09-23
  `docs/submission.md` draft now describes both simulated-betting modes;
  App Store Connect review notes still need final submission review.
- **Standing instruction:** if the computed rating comes back 17+/KR-19, **stop before
  submitting** and treat the GRAC direct review as its own sub-project.
- **Evidence:** `docs/submission.md` at `0689b94`, "Age rating questionnaire"; `open-questions.md` #11.

### D42 · Still genuinely open
**Status: UNKNOWN / DEFERRED**

- **Korean app name / branding** — decided 2026-10-16 (owner): "Glass Table" in both stores,
  matching the GRAC application (`open-questions.md` #12). Amended for English only on
  2026-12-31 (D90).
- **A 6-max table-size option** — cheap after 8-max, demand unconfirmed (#14).
- **`.glasstable` puzzle-sharing schema** — never designed; blocks the post-v1 Lab (#16).
- **Whether the archetype bot is *useful*, not merely correct** — the top-severity entry in
  `risks.md`. The mitigation shipped as designed; the residual risk is empirical and only
  dogfood answers it.

---

## Standing non-goals (never revisit without new evidence)

From `product-brief.md`, unchanged since founding and reaffirmed by everything above:
no multiplayer, netcode, real money or purchasable chips — **ever**; no iPad, Android or
web; no tournaments or ICM; no rake modelling; no continuous bet sizing; no backend; no
money and no ads; no competing with GTO Wizard on equilibrium depth; no multi-street
planning for the bot.

Each has a named back-burner trigger in `docs/risks.md`. **Revisit only on evidence, not
vibes.**

This paragraph records the pre-2026-09-23 scope. D45 narrows the continuous
bet-sizing non-goal to the graded model, and its open path replaces the old lock.

---

# 2026-09-23 · Combined native release

### D45 · Open learning path with optional offline placement and separate table practice
**Status: ACTIVE — 2026-09-23 combined native release.**

- Keep all nine units and eighteen concepts open. Recommend the next lesson and
  resume unfinished work from Learn; opening an advanced lesson grants no earlier
  completion. The optional untimed self-report and three-question check suggests a
  starting point without awarding mastery or review credit. This supersedes D12's
  strict unlock and D30's abandoned first-run diagnostic.
- Use Learn, Play and Progress as the three main tabs. Fold the former Today
  recommendation into Learn. Keep the full path, individual practice, reviews and
  calibration available. Every concept has a replayable why/how/example intro;
  guided and independent attempts remain distinct.
- Support Korean and English across the app with an immediate Settings switch
  that keeps the active activity. Five stationary opponent rows use everyday
  names; selected details explain separate entry and preflop-raise tendencies.
  VPIP/PFR remain optional policy parameters, never measured user statistics.
- Add a distinct four-seat, offline table with one learner and three bots, 100
  starting chips each, fixed 1/2 blinds, carried stacks, explicit busted-seat
  refills and a factual hand review. The older heads-up table remains the graded
  chart/checkdown exercise. Four-seat decisions receive no action EV grade or
  FSRS credit. Legal integer-chip bets there coexist with D13's fixed menu for
  the graded model. The older blanket continuous-sizing non-goal was too broad.
- Schema 2 preserves prior progress with a byte-identical schema-1 migration
  copy. Persist drafts, committed answers/reveals and table hands atomically;
  show save failures. Progress compares like-for-like outcomes, with optional
  eligible response time after accuracy. Recent table habits use disclosed
  evidence thresholds and describe observed play, not personality or skill.
- **Evidence:** [combined delivery](specs/2026-09-23-beginner-native-release.md).
  Release 1.0 (4) was installed in place on iPhone 12 mini; existing nine answers,
  two concepts, one node and streak survived migration and relaunch. Physical
  VoiceOver, iOS 17, novice comprehension and distribution remain open.

### D46 · Casual, hand-held learning replaces "become a pro"
**Status: ACTIVE — approved by the owner 2026-10-03; delivery in progress on `feat/friendly-casual`.**

The owner found the lessons too hard, the guidance thin, the charts hard to read and
the terms unexplained. The goal is now a friendly, mainstream app that holds a new
player's hand. Research and before/after for every change:
[Glass Table Friendly Redesign](https://claude.ai/artifact/QnD5ia4AoS8wj44R2eznkA).
The owner approved all recommendations and delegated the seven open decisions:

1. **Topics.** (Grouping and order amended by D48.) Four tracks: The basics (basics, showdown, potMath) · Starting hands
   (position, rfi, defend) · Price & chance (outs, equitySense, potOdds, callFold) ·
   Reading opponents (rangeRead, actionRead). Hide hitFrequency, rangeAdvantage,
   evLoss and mdf from the path. Move combos, rangeNotation and evCall to an optional
   "Go deeper" group. Simplify position, rfi, defend, equitySense, rangeRead and
   actionRead. The `Concept` enum and saved progress for hidden topics stay intact.
2. **Coaching.** The free-table hand review may give a verdict per decision, and
   free play may offer an optional hint. Verdicts cite "the beginner chart", never
   "a pro". This amends D45's "factual review, no action grade"; free play still
   earns no FSRS credit. Graded lessons still never reveal the answer before commit.
3. **Starting check.** Shown once at first launch with a skip; "I'm new" skips the
   questions. Removed from Learn; kept in Settings. This amends D45's Learn placement.
4. **Chips.** Quick game (40 chips, with an ending) becomes the default; Long table
   (100 chips) stays as an option. Simulate 30/40/50 before fixing the number.
5. **Opponents.** A casual opponent (renamed **Casual / 캐주얼형** by the owner on
   2026-10-19; previously "Just for fun") is the default for new players;
   opponents get names instead of "Computer N". Seeded randomness, free table only.
6. **Checkpoints.** One optional mixed challenge per track.
7. **Order.** (a) small fixes · (b) free play · (c) learning structure and terms ·
   (d) lessons rewritten as "watch one, two with help, two alone", a track at a time.

Layout rule adopted with (a): items sharing a row align on centre when one is a
control and on first baseline when both are text.

### D47 · A lesson is passed at a pass mark, not on its last answer
**Status: ACTIVE — approved by the owner 2026-10-14.**

A lesson used to clear once every question was answered, right or wrong. The owner
asked for a pass mark and took all four recommendations from
[the mock](https://claude.ai/artifact/DyrNHkBBp9sUnUAUBQjdwr):

1. **Mark.** Two in three of a session's questions, rounded up, answered alone and
   exactly right: 2 of 3 for a lesson, 4 of 6 for a challenge (`PassMark`). An answer
   given with the hint never counts as right.
2. **Not passed.** The result screen offers "Try again with new cards", "Read the
   explanation again", "Go on to the next lesson anyway" and Done. The easier-lesson
   suggestion still appears when more than half were wrong.
3. **Old clears.** A lesson cleared under the old rule stays cleared, and a clear is
   never taken back by a later run.
4. **Path.** A lesson tried but not passed shows "Not passed · best R/Q" and no check.
   The best score is an optional `NodeRecord.best`, so older files read unchanged.

Every answer still counts in Records, accuracy and reviews; proficiency still needs a
perfect lesson; every lesson stays open; Records says "passed" for "completed". This
amends the completion-led summary of D08
(`specs/2026-10-06-approved-native-ux-delivery.md`): the result now shows a score and
which question had the hint, because the pass mark depends on both.

### D48 · Lesson order: game first, math last
**Status: ACTIVE — decided by the owner 2026-10-16. Amends D46 item 1 and replaces the
C019 "outs second" special case.**

Most learners take the lessons top to bottom, so the order should teach the game
before the math and need no jumping. The path order is now the suggested order, one
list with no special case:

1. **The basics:** Who wins? (showdown) · Who acts first? (position). Challenge `u1-boss`.
2. **Starting hands:** Enter first (rfi) · Opponent raised (defend). Challenge `u3-boss`.
3. **Reading opponents:** What could they hold (rangeRead) · Hands behind an action
   (actionRead). Challenge `u4-boss`.
4. **Price and chance:** Which river cards win (outs) · Count the pot (potMath) ·
   Chances at the final reveal (equitySense) · How often must I win (potOdds) · Call at
   this price (callFold). Challenge `u2-boss`.
5. **Go deeper (optional):** unchanged (combos, rangeNotation, evCall).

Consequences:
- Each challenge mixes only its own track's lessons. A challenge already dealt under
  the old tracks keeps the mix it was dealt (`Curriculum.isSavedSchedule`), so a run
  left half-way still loads; the format-1 `mixes` in `Curriculum.units` stay for
  format-1 saves.
- Saved progress is keyed by node id and unchanged; the suggestion lands on the first
  lesson still owed in the new order.
- The starting check's pot and price questions no longer move the start into the math
  track: a wrong showdown answer starts at Who wins?, any other miss at Who acts
  first?, and a regular player with every answer right at What could they hold.
  "I know the rules" still starts at Who acts first?.

### D49 · The graded table's flop is exact, not sampled
**Status: ACTIVE — approved by the owner 2026-10-16. Narrows D07 for the graded table.**

The graded table priced each flop combo from 200 fixed-seed runouts. Measured over 2,000
seeded hands (14,691 flop choices), that flipped 0.10% of choices between right and
wrong, all near-ties (at most 0.17bb), with EV errors up to 3.19bb. The flop now
enumerates every turn and river per surviving combo, like the turn and river already
did (`exactEquitiesHeadsUp`, which scores hero once per runout and shares it across the
range). Consequences:
- The reveal no longer says the flop is a sampled estimate (KO and EN basis copy).
- Grading still runs off the main thread when the decision appears, and the buttons
  wait for it. Release time per flop decision on an M1 Pro, 200 seeded decisions:
  p50 41ms, p95 159ms, max 196ms; D07's 200ms ceiling is not yet measured on a phone.
  A debug build takes about 1–2.5s per flop decision.
- `TableHand` no longer carries a sampling seed; a hand is still deterministic per
  deal seed.

### D50 · Best five of seven, shown after the answer
**Status: ACTIVE — owner approved option A on 2026-10-16.**

Two plain five-card rows did not show where each five came from. One shared view,
`BestFiveComparison` (logic in Drills `BestFivePair`), now shows each player's seven
cards with the two unused ones dimmed (the first-run guide's pattern), the hand name
and "내 카드 n장 · 공용 카드 n장". When two same-name hands are split by a kicker or the
second pair, those cards get an amber ring on both rows; the line underneath is the
reveal's own sentence. When the board plays, both rows light the same five board cards
and the line says the pot is split.

- Used in the "Who wins?" answer, its restored answer, the free-table hand review's
  ending (the winner and whoever came closest) and the Hold'em basics check. The
  basics check's first example (flush against straight) is now dealt from seven
  cards too (owner, 2026-10-17): my A♦ J♦ flush against the opponent's 9♣ 5♥ straight
  on K♦ 8♦ 7♠ 6♦ 2♣, each using both private cards, with no pair.
- Hold'em basics gets a third page, "같은 페어라면?" (owner, 2026-10-17): A♠ J♥ against
  Q♦ J♣ on J♠ 8♦ 5♣ 3♥ 2♠, answered 내 카드 / 상대 카드 / 비겨요. After the pick the rows
  above, then a "키커 · kicker" duel: the equal J pairs small and dimmed, then A♠ against
  Q♦ at 56pt with A♠ outlined amber, and a 용어 · 키커 chip. The line is the engine's.
  The second check's last button now reads 다음 and leads here; the lesson still saves
  only that it was finished. 키커 joins the glossary. The sentence no longer says 키커
  when the second pair of two pair or the pair of a full house decided it; it names
  that pair (두 번째 페어 / 함께 쓰는 페어).
  At the default text size the duel scrolls into view above the answer sheet when the
  pick is committed, without animation under Reduce Motion (owner, 2026-10-17).
- Only after the answer is locked in. Card faces stay 50pt (about 290pt for seven) at
  every text size; labels wrap.
- The "Who wins?" answer and its restored answer say the why sentence once, under the
  rows; the answer sheet keeps only the verdict and Next (owner chose this over keeping
  the sheet's box, 2026-10-17).
- A hole card that only repeats a board rank is not counted as used.
- The kicker sentence now compares ranks in evaluation order; it had named a six
  against a queen for K-K-6-6-5 against K-K-5-5-Q. No grading or saved data changed.
- Outs answer (owner, 2026-10-17): the two seven-card rows with the river dealt, then
  the winning rivers in one row per kind of hand I make (`OutsOutcomeGroups`, by
  category, a royal flush apart), strongest first. A tap deals that river into both
  rows; the first winning card starts picked and the answer sheet opens folded. No
  representative comparison and no panel at the bottom. The five that play get a 1.5pt
  amber outline inside the card and the deciding cards a 2.5pt one, so no outline
  reaches a neighbouring card.

### D51 · Learn is the lesson list, with one marked row
**Status: ACTIVE — owner chose variant A2 on 2026-10-17.**

Learn showed a suggestion card above several entries (전체 레슨, 한 가지 집중 연습, a
review row), so the same lessons were reachable three ways. Learn is now the list:
the tracks in D48 order, each lesson a 64×48 diagram, its title and one line on what
it practises, with hairline separators instead of boxes. Track headers show the name
and passed/total; a track's challenge is one quiet line (섞어서 확인하기 · 선택 도전).
더 해보기 (Hold'em basics, 함께 한 판) follows, then the optional deeper track.

- Removed: the suggestion card, 전체 레슨 (and the separate path screen), both
  한 가지 집중 연습 entries and the separate review row. Due reviews are one top line
  (↻ 복습 n개가 준비됐어요 · 시작); an open review continues from it (복습 이어서). The
  opening-guide resume row stays while it is pending.
- Exactly one row is marked, with a 1.5pt amber inset outline and the only filled
  action (Drills `Curriculum.markedLesson`): a lesson left open and not at its summary
  (진행 중 · 이어서); else Hold'em basics while it is suggested (여기서 시작 · 시작);
  else the suggested next lesson (다음 · 시작). A lesson left open outside the tracks
  (kept from an older path) gets its marked row at the top, so it can still be resumed. With every track lesson passed nothing
  is marked and a top line leads to practice (D38).
- A passed lesson gets a green ✓ on its diagram and a "연습" action that opens that
  skill's five-question round directly (연습 이어서 while that round is open). The
  action has one name everywhere, so Progress calls the mode 연습 / Practice too. No
  question counts on the list; D47's "통과 전 · 최고 R/Q" stays.
- Kept: the ahead-of-order dialog and the one-time scroll to the marked row (only
  when it is below the fold). At the accessibility sizes each row stacks: diagram,
  title, description, status, then a full-width action.
- Hold'em basics has no single-skill round, so a passed basics row keeps its ✓ and a
  chevron rather than a 연습 action.

### D52 · The Learn mark follows the learner
**Status: ACTIVE — owner, 2026-10-18. Amends D51's marked-row rule.**

D51 marked the open lesson or the suggestion, so a lesson played out of order was
forgotten once its session closed. The owner: "we should follow the learner even if
they do things out of lesson or out of order." Starting a lesson or challenge now
saves it as `lastNodeID` (schema 4, ADR 0001; a schema-3 file is copied before the
upgrade and reads with no record). The marked row (`Curriculum.markedLesson`):

1. A lesson left open and not at its summary: 진행 중 · 이어서, as before.
2. Else the last lesson started, while it is not passed (D47's pass mark, unchanged):
   다음 · 시작 on that row, with its "통과 전 · 최고 R/Q" line. This includes a
   challenge or an optional deeper lesson the learner chose.
3. Else, once it is passed, the next owed lesson after it in the D48 order; a passed
   challenge counts as the end of its track. With nothing owed after it, or after a
   deeper lesson (never suggested), the suggested lesson, which starts from the
   learner's starting point and wraps to earlier ones.
4. With no lesson started yet, or one with no row on Learn (kept from an older path,
   or unknown to this build): today's rule, Hold'em basics while suggested, else the
   suggested lesson.

With every track lesson passed nothing is marked (D38's practice line), unless the
last lesson started is a challenge or deeper lesson not yet passed. Practice rounds,
reviews and Hold'em basics do not change `lastNodeID`.

### D53 · Steps: each skill dealt harder as the learner goes
**Status: ACTIVE — owner, 2026-10-18. Extends D48's order and D52's mark.**

The owner asked for a step system that stays "simple and automatic; the learner never
picks a difficulty", and approved three defaults. A skill now has up to three steps,
named Learn, Apply and Sharp in code and docs only. On screen they are "1단계/2단계/3단계"
("Step 1/2/3"), shown as three pips and in the tag ("다음 · 2단계" / "Next · Step 2").

- **Which skills.** All 14 active track skills have all three steps: showdown, position,
  RFI, defend, range read, action read, outs, pot math, equity sense, pot odds,
  call-or-fold, combos, range notation and EV call. MDF, hit frequency, range advantage
  and EV loss remain at Learn. `DrillLevel.highest(for:)` is the
  one switch, and its doc comment lists the four steps for giving a skill steps.
- **What changes per step.** Showdown: Apply keeps the same hand type and no ties;
  Sharp adds ties and boards that play. Pot math: Apply deals more varied preflop
  betting; Sharp adds a flop bet and the count is typed (default 2). Call-or-fold:
  Apply shows only the needed share; Sharp shows no numbers and deals close spots.
  The Learn spots are byte-identical to before (`LearnSpotGoldenTests`).
  Correctness follow-up (2026-10-19): Sharp pot math explicitly folds unmatched
  callers before its flop, at the existing replay boundary so saved indexes and
  numeric answers stay unchanged. Action Read's Sharp step states the assumed
  opponent and policy; Range Read names formerly hidden opponent assumptions.
  A single action does not identify a latent opponent model. These disclosures
  preserve questions and grades while making their premises available before grading.
- **Order (default 1).** Track by track, each track's lessons at Learn, then those with
  Apply at Apply, then its challenge. After the four tracks, a Sharp lap: every Sharp
  lesson, then each challenge again (`<id>.3`), for tracks with a Sharp skill. A Sharp
  step is never suggested before the first lap is done. "Go deeper" has its own
  challenge (`deeper-boss`) and is still never suggested.
- **Steps are lessons.** A step is a node `<lesson>.2` / `.3` with its own pass record.
  It skips the walkthrough. Practice rounds and reviews deal a skill at the highest step
  passed. A first-lap challenge deals up to Apply, a `.3` challenge up to Sharp.
- **Tiers.** 능숙 (Strong) needs a perfect session at Apply or above, 숙달 (Mastered) a
  perfect challenge at the skill's highest step. For a skill with only Learn the rule
  is the one it had. Tiers never drop.
- **Persistence (schema 5, ADR 0001).** New optional keys hold the step of a practice
  round (format 2), of each review or challenge question, and of a day's practice key.
  Graded 1:1 table decisions count toward the day's practice under mode "table" without
  touching FSRS, accuracy or tiers. Upgrading a schema-4 file copies it first, then marks
  the steps a tier already shows: cleared stays Learn; 능숙 passes Learn and Apply;
  숙달 passes all three. It never marks a `.3` challenge.

### D54 · Largest text sizes: table parts stop at AX3, reading text goes on
**Status: ACTIVE — owner chose option B on 2026-10-18.**

All text grows to AX3 (over 200%). Above AX3, lessons, explanations, answers and
results keep growing to AX5. Only the dense table parts stop at AX3, through
`gtTablePartTextCap`: the free table's top-bar title, the Decision help pill, the raise title, the dock's
action buttons, the To call / Pot facts, seat chip and pot labels, the drills' price
bar and the hand-chart explorer cells. The 13×13 range and defend grid labels were
already sized to their cells, not to the text setting (D37).

- No press-and-hold Large Content Viewer on these parts (2026-10-18, build 35 gate): it
  swallowed scroll drags that started on them at AX sizes, so the free-table dock and
  range-read reveal could not be scrolled. Above AX3 the capped parts stay readable.

- Shrinking text to fit (`minimumScaleFactor`) is not used for text that follows the
  reader's size: it undoes their choice. Text wraps, or a table part stops at AX3.
  The milestone share card keeps it: it is an image drawn at one fixed text size.
- The cap goes on the specific part, never at the root. Card faces stay fixed (D37).
- D37's one-row seat and street strips keep their `.xxLarge` limit; they now wrap
  rather than shrink.

### D55 · Poker terms with explanations, without a terminology preference
**Status: ACTIVE — owner requested and clarified on 2026-10-19.**

The app introduces poker vocabulary rather than offering to hide it. A plain task
heading can lead, but the actual concept term stays alongside it. Actions use their
poker name with a short meaning and an unambiguous price. This replaces the old
experience/default/Settings terminology choice; question difficulty and assistance
remain separate teaching decisions.

- Remove “Use poker terms” and the Position “Show/Hide poker terms” switch. Ignore
  the retired `glassTable.pokerTerms` UserDefaults value; do not rewrite progress or
  reinterpret saved questions. Generated cards, answer indexes and grading stay the same.
- Position comparisons keep A/B paired with the real seat code and plain seat name
  in the diagram, prompt, choices and restored explanation. Learning the vocabulary
  must not reveal the action order before the answer.
- The glossary is a searchable Korean/English reference with abbreviation aliases.
  A contextual term chip opens the requested definition; the full glossary remains
  available. Closing it preserves cards, question, draft, reveal and assistance state.
  The owner explicitly treats looking up a word or reading a general explanation as
  active, self-directed learning: it counts as self-done and has no scoring effect.
  Only coaching for the current decision—such as advice on what to choose, a hint,
  or that question's worked calculation—counts as assisted work. This preserves the
  existing open-reference behavior of “Explain this skill”. No replacement toggle.
- Settings’ “How learning works” explains the actual lesson, step, pass, hint,
  challenge, review and progress behavior. Reference help is readable without a
  quiz gate and links unfamiliar vocabulary to the glossary. It distinguishes Play
  from the separately graded table and states the practice model’s limits.
- Keep existing visual language, Dynamic Type, offline behavior and recoverable
  progress. Do not add replacement preferences, account flows or telemetry.

### D56 · Agent handoff moves to private memory
**Status: ACTIVE — owner decided on 2026-10-28.**

Agent session notes no longer live in the repository. `docs/agent-handoff.md` and the
2026-09-04 session-history record moved to the private, git-ignored `.memory/` folder
shared by Claude Code and Codex; current state and the next step are in
`.memory/handoff.md`. This ledger, `decision-history.md`, `docs/records/` and the
roadmap stay the public record. Dated records keep their original wording, so older
mentions of the removed files are left as written; their last tracked copies are at
`f5c5e22` and the commit before this decision.


### D57 · Full UI suite runs on change, not nightly
**Status: ACTIVE — owner decided on 2026-10-31.**  Superseded in part (triggers) by D62; superseded in part (retry) by D63.

`ui-tests.yml` no longer runs on a schedule. It runs when app code (app, Engine/Drills
sources, `project.yml`) reaches `main`, on pull requests that edit the workflow, and by
hand on the release commit before a TestFlight tag. A failed test is retried once in a
fresh runner process; a pass on retry is reported as a flaky warning. Why: the ten
failed nights from 2026-10-18 to 2026-10-30 were simulator launch failures and timing
flakes except one contrast regression that failed every night, and `46ede3b` failed,
passed and failed on three unchanged nights. A test that fails on both attempts still
fails the run. The `ci.yml` focused UI gate on every push and PR is unchanged.

### D58 · Simulated Gambling answered Frequent; launch after the Korean rating
**Status: AMENDED on 2026-11-12 (owner): the entered answer is None, see the last paragraph.
Decided 2026-10-31 (owner delegated the call). Resolves D41.**

The age-rating questionnaire answers Simulated Gambling = **Frequent**: the free table and
the graded table depict betting on almost every screen, so Infrequent would understate it.
That gives the global 18+ tier and Korea 19+, which needs a Korean Rating Classification
Number (RCN). The GRAC application of 2026-10-13 already asks for 청소년이용불가, so the
store answer and the Korean rating agree. The RCN is entered in App Store Connect
(Age Rating → Add RCN, "Not permitted for use by juveniles") when GRAC issues it.
All territories, Korea included, launch together after the RCN arrives: there is no
submission date yet (D23), and one submission avoids a second metadata and territory pass.
Launching other territories first stays possible if a date ever needs it. Educational
purpose, play chips and the absence of real money do not lower the answer.

**Amended on 2026-11-12, written down here on 2026-12-31.** The entered answer is **None**, after a
clarification from App Review, with an age override to 18+ worldwide and 19+ in Korea. 1.0 and 1.1
were approved that way, and their review notes describe the virtual-chip table. The store keeps the
adult rating this decision wanted, now through the overrides. Do not enter Frequent from the text
above: [`submission.md`](submission.md) has the answers as entered.

### D59 · Korean rating issued; notice and table for App Store Korea only
**Status: ACTIVE — owner decided on 2026-11-05/06. Builds on D58.**

GRAC rated Glass Table 청소년이용불가 with the content descriptor 사행성 on 2026-11-05
(RCN `CC-NM-261105-006`). GRAC's display rules ask for the rating and descriptor marks
at the top right of the launch screen (at least 15% of the screen, at least 3 seconds),
the 19+ warning (recommended at least half the screen width) and an in-app table with
title, trade name, rating, number, date and producer registration. The app shows them
with the official GRAC marks on a white launch screen for three seconds on cold launch
and in Settings → 등급 정보, in the app's language.

There is one binary for every territory, so the notice is gated at run time: shown when
StoreKit's storefront is Korea (`Storefront.current.countryCode == "KOR"`, cached for the
next launch), and before StoreKit has answered once, when the device region is Korea. Other
storefronts see neither the notice nor the Settings row; the owner did not want US users
confused by a Korean rule. Trade name and producer registration show "-": the owner is an
individual without either, and GRAC was not asked whether that is acceptable (the owner
chose not to call). The owner files GRAC's content-change report for the reviewed build
change themselves.

### D60 · CI skips documentation-only changes and runs its checks in parallel
**Status: ACTIVE — owner decided on 2026-11-06.** Superseded in part (how documentation-only changes skip) by D61.

`ci.yml` took 40–48 minutes on every pull request, documentation-only ones included
(#76, #77), because one job ran every check in sequence and the focused UI flows alone
took about 25 minutes. It now skips pushes and pull requests that only change `docs/**`,
Markdown files or issue templates: those cannot change the app, and `main` has no required
checks, so a skipped run does not hold a merge. The remaining checks run as three parallel
jobs (`unit`, `focused-ui`, `release`); the repository is public, so the extra macOS
runners cost nothing. What each job checks is unchanged. The full UI suite (`ui-tests.yml`)
and its triggers (D57) are unchanged.

### D61 · Required CI jobs always run; documentation-only changes skip inside the job
**Status: ACTIVE — owner decided on 2026-11-12.**

`unit`, `focused-ui` and `release` became required checks on `main` after D60, so a
workflow skipped by a path filter left them missing and blocked documentation-only pull
requests. A stand-in workflow that reported the same names (`ci-docs.yml`) worked but
duplicated each check. `ci.yml` now has no path filter: every push to `main` and every
pull request runs the three jobs, and a `changes` step in each job skips the build and
tests when only `docs/**`, Markdown files or issue templates changed.
What each job checks when code changes is unchanged.

### D62 · Full UI suite nightly, not on every merge; required before TestFlight
**Status: ACTIVE — owner decided on 2026-11-12.** Supersedes D57's trigger rule (UI suite on
every app-code merge, no schedule); D57's one-retry rule is unchanged.

The full UI suite (`ui-tests.yml`, four shards, about 80–95 min each) ran after every merge
that touched app code. `focused-ui` in `ci.yml` stays the required pull-request check. The
full suite now runs nightly on `main` (18:00 UTC), by hand, and on pull requests that edit
its workflow. `release.yml` refuses a tag whose commit has no passing full-suite run, so a
build reaches TestFlight only after the whole suite passed on it.

### D63 · The UI suite retries only tests with an open flaky-test issue
**Status: ACTIVE — owner decided on 2026-11-13.** Supersedes D57's retry rule (any failed
test retried once).

D57 retried any failed test once, and a pass on retry only left a warning. Two new flakes
passed that way unnoticed (#90, #92). Now `.github/flaky-tests.txt` lists the tests that
may be retried, one `Class/testMethod #issue` per line. A failed test not on the list fails
its shard on the first attempt. Before any macOS runner starts, `ui-tests.yml` checks the
list (`tools/ci_flaky_allowlist.py`): every listed test must exist and every listed issue
must be open with the `flaky-test` label, or the run fails. A fixed flake leaves the list
when its issue is closed.

**Exception since 2026-12-30, accepted by the owner on 2026-12-31.** A failed test also gets its
one retry if the test machine failed during it (`tools/ci_machine_faults.py`). A whole new run
takes about 107 minutes. Two such faults are known:

- **A lost tap.** The simulator's own log shows that it lost the end of a tap: the app got a
  canceled touch and rightly did nothing. In the last two complete runs before the exception,
  three of the ten shards failed by one lost tap each.
- **A missed start** (since 2026-12-31). Xcode gave up on starting the app, or never heard that
  it had started, and that is the test's first error. It hit two of the 86 shards of the last 17
  runs. An app made to crash, quit or hang at its start failed with other errors (tried with
  Xcode 27.3 on iOS 26.5), so a fault of the app's own start still fails the shard.

The run names the test and the fault in a warning. The sign proves the fault, not that the test
failed because of it, so the test still has to pass its second run. A test without such a sign
is not excused, and an unreadable log excuses no tap. To take the exception back, remove the
call from `ui-tests.yml`.

### D64 · Learn leads with a swipe deck of the current unit
**Status: ACTIVE — owner approved mockups E3 and E4 on 2026-11-29.** Amends D51 and D52:
their marked row stays, but it is no longer Learn's filled action.

Learn opens on one guided path (Drills `LearnPath`): Unit A, Unit B, the ten core table
units, then the two completion units. The milestone hand and the electives stay optional
rows under 더 해보기.

- The deck shows the current unit's lessons as large cards and opens on the current
  lesson: the first unfinished lesson on the path. Finished lessons sit to the left and
  replay (that lesson's fresh questions, then the unit's where available). When no
  immediate review is available, the card opens saved results. Locked lessons peek
  in from the right and do not open. The current card's
  Start or Continue is Learn's only filled action.
- Lessons after the current one, and units after the current unit, are locked. Before
  this, any unit could be opened. A unit already started out of order keeps its saved
  lesson open (진행 중) in the course sheet, so no saved progress becomes unreachable.
  Finishing an out-of-order unit returns to Learn when its next unit is locked.
- Under the deck, the unit is a fanned hand of mini cards (✓ done, gold current, beige
  locked, ★ for the real checkpoints B13, C9 and D6). Tapping it opens 내 과정, every unit
  as a row of mini cards; done and current lessons open there.
- VoiceOver reads the deck as one adjustable element. Its value gives the lesson's
  position, title, state and question count; double-tap opens it.
- 레슨 복습 moved from Learn to the Progress tab. The review itself is unchanged.
- The older practice tracks stay under 기존 연습, with their marked row unfilled.

### D65 · The free table's dock fits its face and grows upward
**Status: ACTIVE — owner decided on 2026-11-29.** Supersedes the "Height" rule in
`docs/specs/2026-10-01-free-table-direction-a.md` §3 (dock height set once from its tallest
face).

Reserving the tallest face's height left an empty band between "Your turn" and Fold/Call/Raise
while resting. The dock now takes the height of the face it shows, and the result face stays
the height it was. When the Hint or the Raise picker opens, the dock grows upward and the table
above it shrinks or scrolls. The dock's bottom edge stays put, and opening the Hint leaves
Fold/Call/Raise where they were, so nothing moves under the learner's thumb. The change animates with `GT.Motion.change` and is
instant with Reduce Motion.

### D66 · Match lesson length to the skill and revisit misses in the same lesson
**Status: ACTIVE for the pilot (owner direction, 2026-11-26).**

Choose the number of lessons and scheduled questions that the skill needs. Ten is
not a target. After the scheduled questions, return to the missed questions in
their original order. The one-pair Showdown lesson (B2) is the pilot. It uses the
existing worked example, two guided comparisons and eight independent comparisons
with balanced wins for each side. Other lesson lengths stay as they are.

B2 retains its existing once-per-miss limit for the pilot. The first independent
answers still determine the score and pass, with hinted answers excluded from
independent credit. The retry answers are separate. The saved session, next-day
review and Unit B completion rules stay as they are. Show scheduled progress and
remaining retries separately so the scheduled progress bar stays full during retries.

### D67 · Keep the player oriented between lessons, the table and review

**Status: ACTIVE · owner approved on 2026-11-30.**

- Replacement setup opens with the current game's settings. Back keeps the
  existing game. Starting a replacement confirms loss of an unfinished hand,
  then saves the new table and closes the old game in one transaction.
- At the table, label the player's previous action separately from the current
  price. Hand History names estimates calculated with revealed cards. At
  accessibility sizes, Why opens a scrollable explanation with the public
  decision cards and a return action.
- Opening comparisons keep the shared board and the same two hands on screen
  after a tap, with the decisive cards highlighted. Scored course questions
  keep the existing select, check and next flow.
- Learn keeps the course map link above the deck and gives due or paused
  review a shortcut to the same review hub used by Progress. A completed card
  names its actual destination, including when it opens unit review.
- After a qualifying showdown, the result offers the pending quest alongside
  Next hand. Review explains that it reveals the answer before consuming the
  pending question. Hand review leads with one decision and keeps the full
  chronological coach behind View all decisions.

### D68 · Learn holds Progress and leads with one next step; Settings groups by task

**Status: ACTIVE · owner approved on 2026-12-02.**

- Navigation has three tabs: Learn, Play and Settings. Progress opens from
  Learn. Its detailed history moves to an Activity page under Progress.
- Learn and Progress read one `LearnNextStep`. Unfinished work comes first,
  then due next-day fresh questions, then the one-pair follow-up, then the
  current lesson. Open-ended reviews (older skill review, missed topics and
  results waiting) sit beside the lesson and never block it.
- Progress is a flat ledger. Each count shows its denominator. Below 5
  answers it reads "so far"; with none it reads "Not yet", never "0 of 0".
  Lesson first answers, review first answers, answers to the same question
  again, and answers with help are counted separately. A checked card-pick
  correction counts as an answer to the same question again. Answers with help
  are shown only where saved data already records them (the one-pair
  lesson). Chips are never counted.
- Schema 20 keeps graded review answers (newest 400) after a review closes,
  so review evidence counts only "since this update". Pilot skill rows
  cover hand rankings, call price and position. Schema 21 keeps submitted one-pair
  follow-ups and counts from a replaced pair set. Lesson results opens the saved
  scores, including the current lesson when its results are on screen.
- Settings is a grouped list. Export, import and reset move together to
  one Backup and restore page, with reset last and set apart.
- Pilot Play bridge: a saved game's replay offers an optional course question
  on call price (decision steps with a price) and on the best five
  (showdowns). It is offered only after that lesson has been studied, and
  never while a different review is unfinished. Closing it returns to the
  same frame. Schema 20 saves the return point, so Play can offer
  "Return to the replay" after a relaunch. An unfinished question keeps that
  frame as its only replay entry, even after the learner closes the replay. Quick
  Game keeps that archive while the question is unfinished. If an older save
  lacks the frame, Play can reopen the question directly.

### D69 · Center learning on one decision and one fresh attempt

**Status: DEFERRED · owner, 2026-12-03.** Direction approved at Gate 1.
See D70 for the selected layouts and D71 for motion.

- Approve the Stage 1 screen audit. Give Learn one current lesson and retain an
  optional exercise from a completed replay. Return to the exact saved hand
  and step. Consolidate duplicate entrances to course browsing, pair practice,
  and guide explanations. Keep results, reviews, and recovery reachable.
- Use one primary action and two or three visible groups at Large on landing
  screens, with at least 20 points between groups. Use occupied height as a
  review signal. Check AX5 reachability with actual scrolling and taps.
- First lesson priority is strengthening call-price transfer. Show a worked
  decision, then change the price on a fresh deal and ask for the new threshold.
  Preserve exact grading and a reveal tied to the committed spot. Approve the
  lesson spec before building it.

### D70 · Show the next action and keep its evidence nearby

**Status: ACTIVE · 2026-12-09.** Learn now shows one next-step card, at most two short
review items, and three named entrances (전체 과정 · 기록 · 선택 공부); Progress became one
기록 screen with 진행 · 기술 · 답변 segments. (Owner delegated layout choices 2026-12-04.)

- Learn uses one lesson card. Course and Progress are available from the
  landing. Put optional study behind one named entrance.
- Progress groups course position with the next action. Show saved evidence
  as it accumulates. Keep first answers, corrections, and fresh reviews distinct.
- Replay keeps the original decision and explanation together. Place the
  related question after the explanation and restore the same replay step.
- Backup uses a full-width import confirmation, with the consequence and file
  name ahead of explicit Cancel and Replace actions. Adapt reset and file-error
  layouts with the same reading order. Preserve the current file operation and
  recovery behavior.

### D71 · Use native motion to explain changes and ship without a mascot

**Status: DEFERRED · owner, 2026-12-04.** The owner delegated the character and
motion choices.

- Keep card and chip movement where it explains a change in table state. Use a
  220 ms native transition for travel. Keep progress and reveal changes brief
  and within the current screen, using a 200 ms fade or change of emphasis.
  Retain the existing 220 ms press spring and 340 ms layout spring only where
  their role is clear. Reduce Motion uses a fade or an immediate update.
- Retire decorative movement from the Learn deck when the single card replaces
  it. Keep grading and haptics anchored to learning events and the existing
  sound and haptic preferences. Save, recovery, and Settings remain quiet.
- Considered a glass chip (warm, attentive, restrained), a table light (calm,
  observant, steady), and a suit creature (curious, playful, patient). SwiftUI
  shapes or Canvas could build each offline. Their idle, nudge, correction, and
  celebration states add work in every locale and accessibility mode. A chip
  risks drawing attention to winnings, the table light overlaps existing
  callouts, and the creature risks shifting the tone toward a game reward.
  Use typography, evidence highlights, and native feedback first.

### D72 · Compare two rivers on one board in hand replay

**Status: ACTIVE · owner approved the one-board prototype on 2026-12-08.**

Offer the optional comparison after a completed showdown between the learner and
one opponent when an undealt river changes the result. Keep the players and the
first four board cards fixed. Show the selected river, the winner or split, and
each player's actual best five. Keep the original game result, payouts, grading,
and replay position independent of the comparison. The alternate selection is
temporary and never enters saved progress.

# 2026-12-09 · Design research decisions

The owner reviewed the 2026-12-09 design research report
(`docs/records/2026-12-09-design-research-report.md`) and picked one option per item.
Items not listed here were approved as recommended: F01–F09, F11–F14, F17-B, F18–F20,
and F22–F27.

### D73 · Lesson completion says what the learner can now do

**Status: ACTIVE · owner, 2026-12-09 (report S1, option B).**

Completion moments move from energy 1 to energy 2. A passed lesson names the new ability
("이제 할 수 있어요 · …") and shows the skill's stage moving up when it did. The same
sentence appears on the lesson card before starting ("끝나면: …", F05). There is still no
confetti, mascot, streak pressure or praise beyond the evidence. Haptics stay on the
existing answer feedback and its setting. Every other screen stays at energy 1.

### D74 · Percentages are whole numbers and shares add to 100

**Status: ACTIVE · owner, 2026-12-09 (report F10, owner's variant).**

Answers and displays show whole-number percentages (67%, not 67.1% or "100개 중 67개").
Grading uses unrounded values. Three guards apply:
- Shares of one whole (bucket bars, splits) use largest-remainder rounding, so they always
  add to exactly 100.
- Answer options that would round to the same number keep one decimal.
- A non-zero share below 0.5 shows as "<1%", never 0%.

Frequencies such as "5번 중 2번" stay inside explanations, where they already work.
Chip and big-blind amounts are not percentages and keep their own formatting.

### D75 · Quick game deals at once against a random, unlabelled table

**Status: ACTIVE · owner, 2026-12-09 (report F15 and F16, owner's variant).**

The Play tab shows a table and one primary "빠른 게임 시작" action. It deals immediately:
four players, with the three opponents drawn at random from the computer styles. Their
styles are hidden. A seat shows its name and a "?" chip, and tapping it reveals that
seat's style for the rest of the game, like a hint. Every style is shown when the game ends.
"테이블 직접 만들기" keeps the existing setup for player count, length and chosen
opponents. The setup screen loses its repeated descriptions.
"새 게임" on the finished game (and the end-of-game new-game button) opens setup prefilled
with the game just played: player count, length and the same opponent styles, hidden ones
included because they were revealed at the end. Quick start stays available after the
game ends. A replacement setup for a game still in progress carries over only visible
styles. "테이블 직접 만들기" keeps the defaults.

### D76 · Card faces stay red and black

**Status: ABANDONED · owner, 2026-12-09 (report F21).**

The owner keeps the traditional two-colour faces. A coloured card border was considered
and is not planned, because on a small card the border becomes the largest coloured area.

### D77 · Mastery unlocks felts; one card back for everyone

**Status: ACTIVE · owner, 2026-12-09 (report E2), decided 2026-12-10.** D86 puts the felt
under every set of cards, and D85 adds a cream margin to the card back.

Five felts: 기본 초록 (from the start), 미드나이트 (finish unit 1), 슬레이트 (5 skills at
능숙 or better), 옥스블러드 (10 skills at 능숙 or better), 플럼 (finish all core course
lessons). Conditions are visible from the start; opening is never random, sold or tied to
chips. Unlock status is computed from saved progress, so no new progress key and no schema
change. The chosen felt is a device preference (`@AppStorage`), like appearance, so
importing or resetting progress does not change it; a chosen felt that is locked again
falls back to 기본 초록. The felt colours only the table surface (the free and Play tables
and table diagrams that draw the felt), never the app background or panels. Selection is
in Settings, "테이블 꾸미기".

There is one card back for everyone, the double border (이중 테두리), drawn wherever a card
is face down. It follows the chosen felt's dark shade. There are no back choices and no
back unlocks. Card faces never change (DESIGN.md: cards are a learning object).

A lesson-complete screen shows one line, "새 펠트가 열렸어요 · 설정에서 바꿀 수 있어요", when
a felt opened that session: no popup, no animation. Table text #FFF7E5 and the accent
#FFEDBA keep at least 4.5:1 on every felt's darkest and lightest shade; a unit test
computes it from the hex values.

### D78 · A daily hand, the same for everyone

**Status: ACTIVE · owner, 2026-12-09 (report E1).**

One decision a day, seeded from the date, offline. The record of solved days is a new
persisted key, `dailyHandDays` (schema 23; schema 22 was taken by hidden table styles), the
last 60 days only. There is no streak pressure and no penalty for a missed day: no streak,
no count of missed days, no XP. The seed is FNV-1a 64 over the day's `yyyy-MM-dd` text
mixed through `SplitMix64`, so every device deals the same hand. The answer does not feed
grading, mastery or spaced review (FSRS); only the solved day is kept.
Learn offers it only after a lesson has asked a call-or-fold question, so a new learner
meets one clear first step.

### D79 · Offer a place to stop

**Status: ACTIVE · owner, 2026-12-09 (report E4).**

The long table shows a light card between hands every 20 hands: "여기서 쉬어 가도
좋아요" with what was done this session and one-tap "계속하기". It never interrupts a
hand. In a quick game the end-of-game summary plays this role. D85 gives the card the
result panel's shape, with "계속하기" where "다음 핸드" was.

### D80 · No XP league and no chance rewards

**Status: ABANDONED · owner, 2026-12-09 (report E3 and E5).**

A bot league felt fake without real players, so it is not planned. D27 stays as it is.
The red examples (random boxes, near-miss presentation, chip top-ups) are not built.

### D81 · Table practice may enlarge the learner's own cards

**Status: ACTIVE · owner, 2026-12-09 (report F13, option A).** D85 draws the shared cards
at the same size.

DESIGN.md says card ownership is not a reason to enlarge a hand. On the practice table
the learner's cards share a small seat with the opponents' and the middle of the felt is
empty, so a beginner cannot see where the board will go or what just happened. Below AX3
the table shows five dashed empty board slots, a one-line last action near the pot
("방금: 토마스 콜 2칩") and the learner's two cards about 1.4 times larger (60 instead of 43).
Lessons, review and every card comparison keep identical footprints. From AX3 the layout
is unchanged. Card faces still do not scale with Dynamic Type.

### D82 · Read progress and game terms before acting

**Status: ACTIVE · owner, 2026-12-17.**

Learn labels the completed lesson count separately from the current lesson number.
The card shows the learning outcome directly and retains D73's introduction in the
spoken description. At accessibility sizes, Start or Continue follows the goal.
Quick game puts the terms and action above the preview at those sizes. A saved
game still leads. Each skill in Records names its stage, including an unstarted
skill, and outlines the empty segments. Scoring and review rules stay the same.

D81 remains in force. The compact player seat is a debug preview only. Use
`tools/uisweep.sh --screen play-hand --screen play-hand-compact` to compare it
with the regular seat at AX3 and larger before deciding on adoption.

### D83 · Two runners share the focused UI flows

**Status: ACTIVE · owner, 2026-12-26.** Merged as PR #136 on the owner's instruction.
Amends D60: four macOS jobs run side by side instead of three.

`focused-ui` set the length of every pull request's CI: 33–44 minutes in the six runs
measured, of which 27–36 were its 26 tests. Two runners now take half of those tests each,
split by the times in full UI run 50117616267 (737 s per half). The same 26 tests run, and
a local `scripts/check.sh` still runs them all.

`focused-ui` stays the required check, so branch protection does not change. It is now a
small job that passes only when both halves passed. It uses `always()` because GitHub
counts a skipped job as a success: without it, a failed half would not block a merge.

# 2026-12-28 · Version 1.2

### D84 · A finished showdown can be dealt out again

**Status: ACTIVE · 2026-12-28, built with the owner's approval to improve the app; awaiting
the owner's test on TestFlight.** Builds the *Run It 1000 Times* mode that
`product-brief.md` planned against outcome bias.

After a showdown, "보드 다시 깔아 보기" deals the missing shared cards again while every revealed
hand stays where it is. The learner picks the street to start from; the page opens on the
last street where they chose with cards still to come.

- **From the turn** all 44 possible rivers are counted, and **from the flop** all 990 turn
  and river pairs. Both are exact. **From preflop** five cards can come more than a million
  ways, so the page deals 1,000 of them and says so. The same hand always gives the same
  deals. More players leave fewer unseen cards, so the exact totals get smaller.
- It works for two to four hands that contest the same chips. With uneven side pots the
  learner can lose one pot and win another, so no single result is true and the link is
  not offered. The same goes for a side pot whose other players folded: it is the learner's
  whatever the cards say. A folded hand was never shown and counts as unseen cards, the same rule the
  hand record's equity uses.
- Every deal is one small card on the felt: filled for a win, half filled for a tie, only
  an outline for a loss. The fill carries the result, so nothing depends on colour. The
  hand that was really played is gold and sits in the middle of its group, because a place
  at the edge would read as a near miss.
- It reports counts, not a grade. The page says that it counts from the hands shown at the
  end, with no folds, which the learner could not see when choosing.
- Nothing is saved, and no progress, review or milestone reads it. While a quest still asks
  the learner to name a hand, the link stays hidden because the page would answer it.
- D72's river comparison stays. It explains one other river card by card; this page counts
  all of them.

Motion: the marks land in the order dealt and gather by result in 0.76 s, once per street.
With Reduce Motion they appear gathered.

### D85 · A finished hand is told on the table

**Status: ACTIVE · 2026-12-28, awaiting the owner's test.** Amends D77, D79 and D81; keeps
F17-B (small result, review link, no grading) except for one sentence, named below.

The result panel listed every seat's hand under the table, and on common phones it covered
the learner's own cards at the moment they mattered most. Below the accessibility sizes:

- Each seat names its own hand beside its cards, or says it folded. A fold now stays on the
  seat to the end of the hand; the next street used to put the style back. The panel's header
  says how the hand ended, "K 원 페어로 이겼어요", with the learner's chips beside it. The
  list, its inner scroller and the second row of buttons are gone, so the whole table stays
  above the panel.
- When the winner and the closest rival hold hands of the same name, the seats alone cannot
  say why one won, so the header names what settled it: "Q 키커로 이겼어요", "두 번째 페어
  7로 이겼어요", "플러시의 K로 이겼어요" (all five cards make a flush, so it has no kicker).
  Reworded on 2026-12-29 (D89, "Wording").
  A computer's higher pair over a lower one names the pair, because both seats read "원
  페어". Between different kinds of hand the header names only the computer that won. A
  headline too long for its line gives way to the plain result. When the seats read the same
  it takes a second line instead, because nothing else on the table says why.
- A pot split because nobody could improve on the board says so: "공용 카드로 팟을 나눴어요".
- When several players are paid (2% of 20,904 simulated hands), a line without a name claims
  only the learner's part: "메인 팟을 가져갔어요", "사이드 팟을 나눴어요". When the learner took
  none of the pots, it names the winners: "토마스와 마이클이 팟을 나눴어요".
- A hand that ended in folds says who folded: "모두 폴드해서 토마스가 이겼어요". It used to say
  "폴드로 이겼어요", which reads as if the winner had folded, and a fold never wins.
- The cards lit at the table are the five the hand review counts. A hole card that only
  repeats a shared card's rank stays unlit, so a pot split by the board lights the board.
- The panel is as tall as the learner's turn from the first decision to a plain result, so
  the table holds still. "결과로 넘기기" stands where the Hint button was after a fold. A
  warning, the hint, a raise or a result with more to say still makes it taller.
- F17-B's line "이긴 결과와 좋은 결정은 달라요" is no longer on every result. It added a row
  to a panel that covers the cards, and it was the same sentence after every hand. The hand
  review still says it, beside the choices it is about. **Putting it back costs one line in
  `resultBody` and the equal height.**
- The pot breakdown appears only when it explains something: more than one pot, a split, or
  chips that came back after an uneven all-in. A bet that came back because everyone folded
  does not count: at a four-player table 68% to 80% of hands ended that way for a learner who
  folds weak hands (1,800 simulated hands each). The hand review lists the breakdown always.
- After the chips leave for the winner, the pot's label keeps the size of the pot that was
  won. It used to count down to "메인 팟 · 0칩, 전체 0칩". Main and side pots are named only
  while a hand with a side pot is being paid.
- The shared cards are drawn at 60 points like the learner's own two (D81 enlarged only the
  learner's). A learner compares those seven cards, so they read at one size.
- An iPhone SE has about 400 points for the table, less than it needs. Those seven cards are
  50 points there. When the panel grows, the table first drops the last-action line, which
  the seats mostly repeat, and then scrolls, opening on the shared cards, the pot and the
  learner's own cards. A finished hand asks for the same room as the turn before it, so the
  table does not change layout, and the cards do not move, at the result.
- A seat that lost its last chips shows 0 until it is refilled, at every text size. "올인" is
  an action, and the hand is over.
- A call or raise states its price in the button's line, "콜 2칩". The pot and price are no
  longer repeated above the buttons; VoiceOver still reads both there.
- The one card back (D77) gains the cream margin of a real deck, so face-down cards read as
  cards on every felt.

At accessibility sizes the panel covers most of the table, so the list and stacked buttons
stay. D82's compact seat is still a preview.

### D86 · Card questions and hand reviews lie on the learner's felt

**Status: ACTIVE · 2026-12-28, awaiting the owner's test.** Extends D77, which kept the
felt colours to the practice table.

Card questions, the hand review, the river comparison and the first lesson drew their own
pale panel or none. Cream cards on a cream page had weak edges in Light, and the felt a
learner earned was visible only at the practice table. They now share one surface with the
table: the chosen felt, its rail and one stitched line. Card regions keep their size and
spacing. Charts, text panels and the app background stay off the felt. The Hold'em basics
lesson and the concept walkthroughs followed in D89. D77's contrast test covers the new
places because they use the same label colours.

On an iPhone SE a call-or-fold or outs question puts both hands in one row above the shared
cards. Stacked in three rows, the learner's cards or the price sat under the answer panel.

### D87 · A release needs CI, and a failed run leaves its evidence

**Status: ACTIVE · 2026-12-28, from the CI check the owner asked for with 1.2.** Extends
D60, D62 and D83. No required check was removed or renamed. Four dark layout tests of the full
suite now run only when screenshots are kept (`BilingualConsistencyB20Tests`).

- `release.yml` asks for a CI run that tested the tagged commit as well as the full UI suite,
  and for a green engine gate. Until now a tag could be uploaded with red unit tests, because
  the UI suite does not run them. A passing CI run is not enough: a documentation push passes
  with every gate skipped (run 52011522900), so the check looks for gates that ran. When
  GitHub does not answer, the release stops.
- Each release step gets only the signing secrets it uses. Every action is pinned by commit;
  Dependabot still proposes updates once a month.
- Every gate step stops about 15 minutes before its job would, the logs go up before the
  result bundle, and a test that hangs is stopped after 15 minutes and named in the log (20 in
  the full suite). A job killed at its own limit uploads nothing. That is why three hung
  release jobs were never explained: two on 2026-12-17, and one on 2026-12-28 with five minutes
  between the two limits.
- The Release smoke test moved from the `release` job to the end of `unit`, onto the simulator
  that the unit tests have just used. `release` keeps the device build and the bundle check on
  the `xcode-27` runner and starts no simulator. On that runner 29 of 39 release jobs had
  passed since 2026-12-01, against 61 of 64 on `macos-26` up to 2026-12-04. None of the ten
  failures was traced to the app; two left no log, and their commit passed on the third
  attempt. The start described in the next points then made it worse there: 0 of 4 passed,
  while all six `macos-26` jobs of the last two runs did. The price is that CI no longer opens
  the app on iOS 27. A run on an iOS 27 simulator before a tag (`docs/ci-cd.md`) and the
  TestFlight build on a phone cover that.
- The gate no longer runs the launch measurement. It has no limit, so a slow launch never
  failed it. In run 52408638210 the smoke test had passed, and the simulator then hung while
  closing the app for the measurement. The full UI suite still runs it.
- In CI, no gate test starts on a simulator before it has opened an app. Two runs on
  2026-12-28 failed on the first launch after a start: in 52368449071 Xcode gave up on it after
  a minute, in 52374299954 the simulator lost it, and the same app then opened four times in a
  row.
- One that is not ready after twelve minutes is started again, once. In run 52358692834 it
  never answered: the release check spent 37 minutes and ran no test. This is not a retry of a
  failed test (D63); at that point none has started.
- The simulator starts after the build, not beside it. Side by side was tried on the same day
  (run 52390274996) and dropped: the build took five and a half minutes instead of about
  three, and 13 of the 65 tool tests failed, ten of them on their time limit.
- The full suite starts its simulator before the build since 2026-12-30. In run 52699093153 the
  simulator was still busy with its own start and lost the end of one tap in the first test.
- One job of the full suite (`ios-18`) runs the focused flows on an iPhone 16 with iOS 18.6
  since 2026-12-30. Every run had been on iOS 26, so none could show that a row just above the
  tab bar took no tap on iOS 17. `macos-15` is the only image that has an older system and an
  Xcode that builds the app. iOS 17 is a local step before a tag (`docs/ci-cd.md`).
- `focused-ui` gains one *Run it again* flow, the main path of 1.2.
- The nightly suite and the weekly engine gate no longer start on the full hour, when GitHub
  runs schedules latest. The suite had been 5.5 hours late in the median.
- The shard table is printed by `tools/ui_shard_minutes.py` instead of being added up by hand.

Left for the owner: skipping CI on `main` for a tree that already passed as a pull request,
and the nightly run for commits that change only CI. Both save runner time and weaken a check.

### D88 · The local check runs the package tests optimized

**Status: ACTIVE · 2026-12-28, the owner asked for one stop hook and a faster one.**
Extends D87. Nothing is checked less: the same 975 package tests and 73 tool tests run.

- `scripts/check.sh --fast` runs whenever an agent stops, so it is the check that runs most.
  Most of its time went into package tests that play out thousands of deals in a debug build.
  Locally they now run in an optimized build that keeps `assert` and `DEBUG` on: 18 seconds
  instead of 129. The build has its own folder, `GlassTableDrills/.build/optimized`.
- CI keeps the debug build. Every CI build starts from nothing, and an optimized one from
  nothing took two to three times as long here (45 to 66 seconds instead of 23), so little
  would be saved. Both kinds of build stay tested.
- The tool tests run one process for each file, four at a time, after the Swift tests and not
  beside them. Some of them measure fractions of a second and have failed on a busy machine.
- In CI the Release smoke step got five more minutes: its build took up to 14 of the 35 it
  had, which left too little room for a second simulator start.

### D89 · Easier to start, to share, and to read in either language

**Status: ACTIVE · 2026-12-29, the owner asked for a more mainstream app and for Korean and
English screens that match; awaiting the owner's test.** Extends D55, D78, D79 and D86,
renames D84's page and amends the engagement record of 2026-09-26.

**Starting.** The first-run guide ends with two ways on: follow one hand, or play a quick
game first. Someone who came to play no longer has to find the Play tab. Learn still offers
the hand they skipped.

**Sharing.** Finishing a unit of the path shows a picture of the path: 14 cards, ace to ace,
turned over as units are finished. The daily hand can be sent to a friend as a question. The
picture never shows the answer, chips won, a score or accuracy.

- A share now carries the plain App Store address. The 2026-09-26 record allowed no link at
  all, to keep out tracking. This one has no parameter and names no person, so the reason
  for that rule is kept.
- It is a picture, not a puzzle file. The format for Lab puzzles stays open
  (`open-questions.md` #16).

**Asking for a rating.** Before this, only the older skill lessons could reach the request,
so almost nobody was ever asked. A finished unit, or a second quick game played to its end,
now makes it due, and the next quiet home screen asks. It never comes at launch, or over a
lesson, a hand or a result, and at most once for each app version. The due moment is not
saved. Settings has a link to write a review and one to share the app. iOS does not show
the request in TestFlight builds.

**Looking back.** The rest card after 20 hands (D79) opens the hands of that visit that are
worth another look. The hand history and a quick game's review use the same rows,
review first and actions after it. "Worth another look" repeats the chart and price checks
the hand review already makes; nothing new is graded.

**Cards.** The first lessons, the concept walkthroughs, the course lessons, the skill-practice
questions and the hint's "Why?" page lay their cards on the learner's felt too. Notes, charts
and the small cards inside a row of text stay on paper. A player's two cards are drawn and named
higher card first (`highCardFirst`), so a question, its example and its result agree. Lessons and
saved games keep the dealt order, because saved picks count card positions.

**Wording.** `glossary.md` lists one wording for each idea. The larger changes:

- The English app shows no Korean. The Korean app keeps the English name beside a term,
  because players say it at a table.
- 몫 replaces 지분 for a share of the pot, 본전 replaces 손익분기, and 패 (cards) is kept
  apart from 핸드 (a deal). D84's page is "보드 다시 깔아 보기".
- Right and wrong answers are named the same way everywhere.
- A seat has the table ring's name with its code beside it, "첫 자리 (UTG)" to "딜러 (BTN)".
  "앞자리", "중간 자리" and "뒷자리" named the same seats a second way.
- The result header of D85 names the winner's own card and not the term: "내 Q가 더 높아서
  이겼어요", "토마스가 더 높은 10 페어로 이겼어요". The card that settles two hands of the same
  name is always one the winner holds, and this reads without knowing the word 키커.
- The study guide and 56 glossary entries were rewritten. The guide still described the
  course as it was before the path.

**Words follow the printed numbers.** A verdict in a worked example or a reason is chosen from
the numbers beside it, after rounding. When a call breaks exactly even, a call and a fold are
both graded as right (before, the fold was wrong), also in a session that an earlier version
left open. When a bet or a check moves pairs and strong hands in opposite directions, the reason
gives both numbers instead of "stronger" or "weaker".
`WorkedExampleTruthTests` checks this over many deals.

**Two languages, one layout.** Switching the language must not move anything (DESIGN.md).
Every lesson text was read again in both languages and fitted to the same number of lines.
The line-parity tests measure over 8,100 lesson, name and skill-practice texts, with the
panel under a course question, in the app's own font on a 375pt and a 402pt iPhone, so a
later edit that breaks a pair fails the package tests. Measuring texts alone was not
enough: reading the place of every element on each screen in both languages found 61
screens where a heading, a label beside a value or a settings row still moved.
`tools/line-parity` compares captured screens the same way.

### D90 · An English store name that says "Learn Poker"; Games as the first category on hold

**Status: the name is ACTIVE (owner, 2026-12-31) and reaches the store with 1.2. In 1.2 Education
stays the first category (owner, 2026-12-31), and Games first is ON HOLD.** Amends the owner's naming
decision of 2026-10-16 (`open-questions.md` #12), for English only.

The numbers are from Apple's public charts and its search API on 2026-12-28.

**English name: "Glass Table: Learn Poker"**, with the subtitle "Texas Hold'em, step by step".
The app was not found in the United States for any of eight plain searches such as "learn
poker", and Apple compares what people type with the name, the subtitle, the keywords and the
category. The Korean name stays "Glass Table", which is also the name in GRAC's file, and so
does the name on the Home Screen.

**Category: in 1.2 Education stays first, with Games and Card second.** On 2026-12-31 the owner first
approved Games first, and chose Education for 1.2 after hearing why that change should wait. The case
for Games first: in all 30 charts read, apps appear only in their primary category. No poker app is
in the Education top 100 in any of ten countries. Korea's Card chart has 14, among them teaching
apps with 10 to 34 ratings.

- **Why it waits:** that case left something out. Every approved version had Education first, and
  a game as the first category can make App Review look at the rating answers again (D58). That
  would hold up all of 1.2, not only the category.
- **What waiting costs:** no place in the Card chart until the order changes. A small later version
  can carry that change by itself.
- **Not taken:** Casino as a second subcategory. Korea's Casino chart lists only 38 apps, so it is
  the easiest list to enter, but it puts a study app beside slot machines.

**Keywords do not depend on the order.** Apple's page on App Store search (read on 2026-12-31) says
that both categories are indexed, and asks not to repeat a word of the name, the subtitle or a
category. So "card" and "game" left the English list and "카드게임" the Korean one. "chart" and
"ranges" (차트, 레인지) took their place, and "holdem" stays as the spelling without the apostrophe.
