# Retired delivery specs and one-off tools

- **Date:** 2026-12-28 · **Kind:** spec notes
- **Originals:** `docs/specs/<name>.md`, `tools/performance-audit/` and
  `tools/CapacityProbe/`, all in git: `git show 0689b94:<path>`
- **Asked by / for:** owner, 2026-12-28, "clean up the entire glass table folder and repository"

## What it was

Eleven design and delivery notes whose work shipped long ago and that nothing outside
`docs/specs/` links to, and two measuring tools that ran once. What they decided lives in
`docs/decisions.md`, `DESIGN.md`, `docs/glossary.md` and the code.

## Findings and decisions

| Spec | What it settled |
| --- | --- |
| `2026-07-22-m1-app-spine-outs-drill-design` | First vertical slice: the outs drill, seeded questions, `GlassTableDrills` as the package without UI, local progress as JSON |
| `2026-07-22-m1-four-drills-design` | Pot odds, MDF, call or fold and blockers on one shared `DrillSession` |
| `2026-07-23-m1-polish-design` | Korean copy pass against the glossary, the glossary screen, a statistics screen, the first app icon |
| `2026-09-14-production-readiness` | Imports limited to 5 MiB with numeric bounds after two crashes from crafted files. Measurements below |
| `2026-09-18-chessmate-benchmark`, `2026-09-18-benchmark-delivery` | A small real decision before any introduction, and plain outcomes in course names. The store names it drafted were replaced by "Glass Table" on 2026-10-16 |
| `2026-09-19-device-feedback` | iPhone 12 mini: separate regions for the opponents', the shared and the learner's cards, one card size everywhere, hint in the navigation bar |
| `2026-09-19-traditional-card-faces` | Familiar card faces with large corner marks and court artwork |
| `2026-10-06-native-refinement-and-encouragement` | Completion first, no public split between helped and solo work, dots for practice days |
| `2026-10-07-device-feedback-native` | 28 comments from an iPhone 13 mini: winning hands before counting, tap choices for beginners, aligned label and value rows in results |
| `2026-10-11-brand-opening-b22` | The welcome on table green, five guide comparisons without a stopping point, `comparisonVersion` 2 |

- `tools/performance-audit` generated and graded 1,000 questions of each of 18 concepts in a
  Mac release build on 2026-09-14. Range advantage took 27 ms in the median and 119 ms at
  most, everything else under 2 ms. Saving a 500-answer file took 1.2 ms.
- `tools/CapacityProbe` read and wrote synthetic histories on an iPhone 13 mini on
  2026-09-23: 36,000 rows decoded in 0.26 s, 210,000 rows in 1.5 s with a 714 MB peak.

## Outcome

Deleted from the tree on 2026-12-28. The four notes on the current course
(`2026-11-27-holdem-*`, `2026-12-04-call-price-transfer`) stay in `docs/specs/`.

## Still open

Nothing.
