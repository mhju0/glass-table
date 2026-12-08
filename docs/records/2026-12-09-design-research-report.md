# Design research report (UI/UX, art, learning, engagement)

- **Date:** 2026-12-09 · **Kind:** research
- **Originals:** local only, not in git: `~/Workspace/Artifacts/glass-table/design-explore-20261209/`
  (`report/report.html` with its build scripts, `research/` source digests and screen
  audits, `sweeps/` screenshots). Built from `feat/design-polish` 43e456f on branch
  `feat/design-explore`.
- **Asked by / for:** owner, as a decision report before the next design-polish batch.

## What it was

The owner asked for textbook-level research (100+ works) on app design, UI/UX, graphic
design and app art, applied to Glass Table. They wanted what the app does well, what it
lacks, and options from small fixes to dramatic changes. The goal is an easy, engaging
poker-learning app for every adult age that "just works".

Owner answers before work:
- Audience: every adult age, from beginners to older learners.
- Strong habit loops with no dark patterns. Show aggressive options and explore where
  "addictive" turns gambling-shaped.
- "After" images are HTML mockups over real screenshots.
- Report only, no app changes this session. The report is in Korean.

Method:
- 118 sources, each with its read depth recorded. 100 were read in substance (full,
  chapter, excerpt or reputable summary). 18 were only a contents page or a search
  snippet; those are listed but cited for nothing.
- `tools/uisweep.sh` ran on an iOS 27.2 iPhone 17 simulator: 616 captures, all four
  runs exit 0. KO/dark covered all 212 screens at Large and AX5. KO/light, EN/light and
  EN/dark covered 32 key screens. About 290 KO/dark frames and 35 light or English
  frames were opened.
- Two sub-agent screen audits, with every high-severity claim re-checked by eye.

## Findings and decisions

The report has 33 items (F01–F27, S1, E1–E5). Each shows the current screen and one to
three options for the owner to pick.

- **Direction (S1):** completion energy has three options: calm (A), warm achievement
  (B, recommended) and game-like with XP and league (C, which needs D27 reversed).
- **High severity:**
  - F02: first-lesson answer panels don't look tappable.
  - F04: Learn has 8+ entrances; this item builds D70.
  - F14: the Play hint is five paragraphs long.
  - F18: records are split across three differently named screens.
- **Engagement ladder:** 21 mechanics rated green, amber or red. Five signals make an
  app gambling-shaped:
  - chance rewards;
  - near-miss or loss-as-win presentation;
  - loss chasing;
  - money-like currency;
  - no stopping cues.
- **Recommended engagement items:**
  - E1: a seed-of-the-day puzzle (green, new persisted key).
  - E4: an end-of-game stopping cue.
  - E2: mastery-unlocked felts.
  - E3: XP plus a bot league is amber and needs D27 reversed.
  - E5: red examples, which must not be built.
- **Downgraded to medium after checking code:**
  - F22: the system TabView insets the scroll end, so the issue is AX5 text staying
    legible behind the translucent bar.
  - F23: a Play hint says fold beside 51% equity against 1/4 needed. This is by design,
    since table advice follows the chart, but the card never says so. The fix reuses
    the 2026-09 learner-trust pattern of labelling numbers 참고.
- **Premise corrections:**
  - F16: quick game already has defaults but still passes through setup.
  - F10: range options are a share of hands, not win frequency.
  - F17: option A would grade the free table, which changes the CONTEXT.md rule.
  - F04: D70 is DEFERRED, not violated.

No decisions taken yet; the owner picks options in the report.

## Outcome

No app code changed and nothing was built. The only commits are this record and its corrections.

## Still open

- The owner picks options; approved choices become D73+ and are built in batches.
- Screens not opened in the audit: most `drill-*`, `teach-*` and `step2/3-*` frames,
  and about 157 light or English frames.
- Contrast and tap targets were judged by eye, not measured.
- Native prototype screenshots for the top 3–5 picks were offered but not built.
